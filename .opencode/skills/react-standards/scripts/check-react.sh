#!/bin/sh
# Pengecekan statis React read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-react.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".js", ".jsx", ".mjs", ".ts", ".tsx"}
HOOKS_NEED_DEPS = ("useEffect", "useLayoutEffect", "useMemo", "useCallback")


def mask_code(text):
    """Mask komentar & string literal dengan spasi (posisi & baris tetap selaras)."""
    out = list(text)
    n, i = len(text), 0
    while i < n:
        ch, nxt = text[i], text[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            out[i] = out[i + 1] = " "
            i += 2
            while i < n and text[i] != "\n":
                out[i] = " "
                i += 1
            continue
        if ch == "/" and nxt == "*":
            out[i] = out[i + 1] = " "
            i += 2
            while i < n and not (text[i] == "*" and i + 1 < n and text[i + 1] == "/"):
                if text[i] != "\n":
                    out[i] = " "
                i += 1
            if i + 1 < n:
                out[i] = out[i + 1] = " "
                i += 2
            continue
        if ch in ("'", '"', "`"):
            q = ch
            out[i] = " "
            i += 1
            while i < n and text[i] != q:
                if text[i] == "\\" and i + 1 < n:
                    out[i] = out[i + 1] = " "
                    i += 2
                    continue
                if text[i] != "\n":
                    out[i] = " "
                i += 1
            if i < n:
                out[i] = " "
                i += 1
            continue
        i += 1
    return "".join(out)


def matching(text, pos, opening="(", closing=")"):
    depth, i, n = 0, pos, len(text)
    while i < n:
        ch = text[i]
        if ch in ("'", '"', "`"):
            q = ch
            i += 1
            while i < n and text[i] != q:
                if text[i] == "\\":
                    i += 2
                else:
                    i += 1
            i += 1
            continue
        if ch == opening:
            depth += 1
        elif ch == closing:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def call_args(text, open_pos):
    close = matching(text, open_pos)
    if close < 0:
        return []
    body, depth, args, start = text[open_pos + 1:close], 0, [], 0
    i = 0
    while i < len(body):
        ch = body[i]
        if ch in ("'", '"', "`"):
            q = ch
            i += 1
            while i < len(body) and body[i] != q:
                if body[i] == "\\":
                    i += 2
                else:
                    i += 1
            i += 1
            continue
        if ch in "({[":
            depth += 1
        elif ch in ")}]":
            depth -= 1
        elif ch == "," and depth == 0:
            args.append(body[start:i].strip())
            start = i + 1
        i += 1
    tail = body[start:].strip()
    if tail:
        args.append(tail)
    return args


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def collect_files(paths):
    out = []
    for p in paths:
        if os.path.isfile(p):
            if os.path.splitext(p)[1].lower() in EXTS:
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in {"node_modules", "dist", "build", "coverage"}]
                for f in sorted(files):
                    if os.path.splitext(f)[1].lower() in EXTS:
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        original = fh.read()
    code = mask_code(original)
    lines = original.splitlines()
    errors, warnings, seen = [], [], set()

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    for m in re.finditer(r"\b(" + "|".join(HOOKS_NEED_DEPS) + r")\s*\(", code):
        args = call_args(code, m.end() - 1)
        if len(args) < 2:
            add(errors, line_of(code, m.start()), "%s tanpa array dependensi" % m.group(1))
    for m in re.finditer(r"\buseEffect\s*\(\s*async\b", code):
        add(errors, line_of(code, m.start()), "useEffect dengan callback async (cleanup tidak berjalan)")

    for m in re.finditer(r"\.map\s*\(", code):
        close = matching(code, m.end() - 1)
        if close > 0:
            segment = code[m.end():close]
            if re.search(r"<[A-Za-z][A-Za-z0-9.]*", segment) and not re.search(r"\bkey\s*=", segment):
                add(errors, line_of(code, m.start()), ".map() menghasilkan JSX tanpa prop key")

    for m in re.finditer(r"key\s*=\s*\{\s*(Math\.random|Date\.now)\s*\(", code):
        add(errors, line_of(code, m.start()), "key tidak stabil (%s) memaksa remount" % m.group(1))

    danger = re.compile(r"dangerouslySetInnerHTML|ref\.current\.innerHTML|insertAdjacentHTML", re.I)
    for m in danger.finditer(code):
        line = line_of(code, m.start())
        ctx = "\n".join(lines[max(0, line - 3):min(len(lines), line + 2)])
        if re.search(r"dompurify|sanitiz|allowlist", ctx, re.I):
            add(warnings, line, "sink HTML: pastikan sanitasi tetap dijaga saat perubahan")
        else:
            add(errors, line, "sink HTML tanpa sanitasi (pakai textContent / DOMPurify)")

    for m in re.finditer(r"key\s*=\s*\{\s*(index|idx|i)\s*\}", code):
        add(warnings, line_of(code, m.start()), "key memakai index (tidak stabil bila daftar berubah)")

    for pat, desc in (
        (r"\bconsole\.(?:log|debug)\s*\(", "console.log/debug tertinggal"),
        (r"\bdebugger\b", "debugger tertinggal"),
        (r":\s*any\b|\bas\s+any\b", "tipe 'any' melemahkan keamanan tipe"),
        (r"<(?:div|span)\b[^>]*\bonClick\s*=", "onClick pada elemen non-interaktif (pakai <button>)"),
        (r"\bhref\s*=\s*['\"]#['\"]", "href placeholder '#'"),
    ):
        for m in re.finditer(pat, code):
            add(warnings, line_of(code, m.start()), desc)

    norm = path.replace("\\", "/")
    if ("/app/" in norm or norm.startswith("app/")) and re.search(r"\buse(?:State|Effect|Ref|Memo|Callback|Reducer)\b", code):
        if "'use client'" not in original and '"use client"' not in original:
            warnings.append("Menggunakan Hook di bawah app/ tanpa direktif 'use client' (periksa batas Server/Client Component)")

    print("== %s ==" % path)
    for w in warnings:
        print("WARN: %s" % w)
    for e in errors:
        print("ERROR: %s" % e)
    if not errors and not warnings:
        print("OK: tidak ada temuan.")
    print("Ringkasan: %d error, %d warning" % (len(errors), len(warnings)))
    return 1 if errors else 0


def main():
    args = sys.argv[1:]
    if not args:
        print("Pemakaian: sh check-react.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file React/JS yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
