#!/bin/sh
# Pengecekan statis JavaScript read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-javascript.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".js", ".mjs", ".cjs", ".jsx", ".ts", ".tsx"}
SECRET = re.compile(
    r"(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}"
    r"|xox[baprs]-[A-Za-z0-9-]{10,}"
    r"|(api[_-]?key|secret|token|password|passwd)\s*[:=]\s*['\"][^'\"]{8,}['\"])",
    re.I,
)


def mask_code(text):
    """Mask komentar & literal string (mempertahankan posisi & jumlah baris)."""
    out = list(text)
    n = len(text)
    i = 0
    state = "code"
    brace_stack = []
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if state == "code":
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
            if ch in ("'", '"'):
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
            if ch == "`":
                out[i] = " "
                i += 1
                while i < n:
                    c = text[i]
                    if c == "\\" and i + 1 < n:
                        out[i] = out[i + 1] = " "
                        i += 2
                        continue
                    if c == "`":
                        out[i] = " "
                        i += 1
                        break
                    if c == "$" and i + 1 < n and text[i + 1] == "{":
                        out[i] = out[i + 1] = " "
                        i += 2
                        brace_stack.append(1)
                        while i < n and brace_stack:
                            ec = text[i]
                            if ec == "{":
                                brace_stack[-1] += 1
                            elif ec == "}":
                                brace_stack[-1] -= 1
                                if brace_stack[-1] == 0:
                                    brace_stack.pop()
                                    out[i] = " "
                                    i += 1
                                    break
                            if ec not in ("'", '"'):
                                pass
                            i += 1
                        continue
                    if c != "\n":
                        out[i] = " "
                    i += 1
                continue
        i += 1
    return "".join(out)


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
    errors, warnings = [], []
    seen = set()

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    for m in re.finditer(r"\bvar\s+[A-Za-z_$]", code):
        add(errors, line_of(code, m.start()), "deklarasi 'var' (pakai const/let)")

    for m in re.finditer(r"(?<![=!<>])(==|!=)(?!=)", code):
        line = line_of(code, m.start())
        if re.match(r"(?:==|!=)\s*null\b", code[m.start():]):
            add(warnings, line, "'%s null' — pertimbangkan perbandingan eksplisit" % m.group(1))
        else:
            expected = "===" if m.group(1) == "==" else "!=="
            add(errors, line, "operator '%s' (pakai '%s')" % (m.group(1), expected))

    for pat, desc in (
        (r"\beval\s*\(", "eval() berbahaya (butuh unsafe-eval & injeksi kode)"),
        (r"\bnew\s+Function\s*\(", "new Function() setara eval()"),
        (r"\bdebugger\b", "pernyataan debugger tertinggal"),
        (r"\bdocument\.write\s*\(", "document.write() usang & memblokir parse"),
        (r"\b__proto__\b|\.constructor\s*\[?\s*['\"]?prototype", "akses proto/prototype (risiko prototype pollution)"),
        (r"\bfinally\s*\{[^{}]*\b(?:return|throw)\b", "return/throw di finally menimpa exception"),
    ):
        for m in re.finditer(pat, code):
            add(errors, line_of(code, m.start()), desc)

    for m in SECRET.finditer(original):
        add(errors, line_of(original, m.start()), "kemungkinan kredensial/rahasia tertanam di kode")

    for m in re.finditer(r"\bset(?:Timeout|Interval)\s*\(\s*['\"]", original):
        add(errors, line_of(original, m.start()), "setTimeout/setInterval dengan string callback (setara eval)")

    for pat, desc in (
        (r"\bconsole\.(?:log|debug)\s*\(", "console.log/debug tertinggal"),
        (r"\b(?:innerHTML|outerHTML|insertAdjacentHTML)\b", "sink HTML — pastikan sanitasi / pakai textContent"),
        (r"\bMath\.random\s*\(", "Math.random() tidak aman untuk token/ID sensitif"),
        (r"\b(?:alert|confirm|prompt)\s*\(", "dialog native mengganggu UX & aksesibilitas"),
        (r"\bcatch\s*\([^)]*\)\s*\{\s*\}", "catch kosong menelan error"),
    ):
        for m in re.finditer(pat, code):
            add(warnings, line_of(code, m.start()), desc)

    if re.search(r"\baddEventListener\s*\(", code):
        if not re.search(r"\b(?:removeEventListener|AbortController|signal)\b", code):
            warnings.append("addEventListener tanpa jalur pembersihan (removeEventListener/AbortController)")
    if re.search(r"\bsetInterval\s*\(", code) and not re.search(r"\bclearInterval\b", code):
        warnings.append("setInterval tanpa clearInterval")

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
        print("Pemakaian: sh check-javascript.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file JavaScript/TypeScript yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
