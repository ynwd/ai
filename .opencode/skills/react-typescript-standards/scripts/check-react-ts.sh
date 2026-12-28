#!/bin/sh
# Pengecekan statis khusus jebakan React x TypeScript (read-only, butuh python3).
# Tidak menggantikan check-react.sh / check-typescript.sh — gunakan bersama keduanya.
# Pemakaian: sh check-react-ts.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".ts", ".tsx", ".mts", ".cts"}
ANY_TYPE = re.compile(r"(:\s*any\b|\bas\s+any\b|<\s*any\s*>|Array\s*<\s*any\s*>)")


def mask_code(text):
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
                i += 2 if text[i] == "\\" else 1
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
                i += 2 if body[i] == "\\" else 1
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
    if body[start:].strip():
        args.append(body[start:].strip())
    return args


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def justified(lines, line):
    ctx = "\n".join(lines[max(0, line - 3):min(len(lines), line + 1)])
    return bool(re.search(r"(@ts-expect-error|eslint-disable[^\n]*(?:no-explicit-any|no-unsafe))", ctx))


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

    for m in re.finditer(r"@ts-(ignore|nocheck)\b", original):
        add(errors, line_of(original, m.start()), "@ts-%s dilarang" % m.group(1))

    for m in ANY_TYPE.finditer(code):
        line = line_of(code, m.start())
        if not justified(lines, line):
            add(errors, line, "'any' pada kode React/TS (pakai unknown + narrowing/validator)")

    for pat, desc in (
        (r"createContext\s*(?:<[^>]+>)?\s*\(\s*(?:\{\s*\}|null)\s+as\b", "createContext dengan nilai awal 'as' palsu (pakai createContext<T | null>(null) + guard)"),
        (r"\bas\s+[A-Z]\w*Props\b", "type assertion 'as ...Props' (perbaiki kontrak props)"),
        (r"\.get\([^)]*\)\s+as\s+string\b", "FormData.get() di-cast ke string (validasi dengan skema)"),
        (r"\buseState\s*\(\s*null\s*\)", "useState(null) tanpa generic (pakai useState<T | null>(null))"),
    ):
        for m in re.finditer(pat, code):
            add(errors, line_of(code, m.start()), desc)

    for m in re.finditer(r"\buseActionState\s*\(", code):
        if len(call_args(code, m.end() - 1)) < 2:
            add(errors, line_of(code, m.start()), "useActionState memerlukan initial state dan action")

    for pat, desc in (
        (r"\b(?:React\.)?FC\s*<", "React.FC (pakai fungsi bertipe Props eksplisit)"),
        (r"\buseRef\s*\(\s*null\s*\)", "useRef(null) tanpa parameter tipe (pakai useRef<HTMLElement>(null))"),
        (r"\bcreateContext\s*\(\s*\{\s*\}\s*\)", "createContext({}) tanpa union null (ris nilai di luar Provider)"),
        (r"\bJSX\.Element\b", "JSX.Element usang di @types/react 19 (pakai React.JSX.Element / ReactNode)"),
    ):
        for m in re.finditer(pat, code):
            add(warnings, line_of(code, m.start()), desc)

    for m in re.finditer(r"@ts-expect-error[^\n]*", original):
        line = line_of(original, m.start())
        directive = m.group(0)
        reason = directive.split("--", 1)[-1].strip() if "--" in directive else ""
        nxt = lines[line].strip() if line < len(lines) else ""
        if len(reason) < 10 and not (nxt.startswith("//") and len(nxt) > 12):
            add(warnings, line, "@ts-expect-error tanpa alasan")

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
        print("Pemakaian: sh check-react-ts.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file TypeScript/TSX yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
