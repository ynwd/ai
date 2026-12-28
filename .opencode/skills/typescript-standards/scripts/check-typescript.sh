#!/bin/sh
# Pengecekan statis TypeScript read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-typescript.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".ts", ".tsx", ".mts", ".cts"}
ANY_TYPE = re.compile(
    r"(:\s*any\b|\bas\s+any\b|<\s*any\s*>|Array\s*<\s*any\s*>|Record\s*<\s*[^,>]+,\s*any\s*>|(?:=|extends)\s*any\b)",
)


def mask_code(text):
    """Mask komentar & literal string dengan spasi agar posisi/baris tetap selaras."""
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
        add(errors, line_of(original, m.start()), "@ts-%s dilarang (perbaiki tipe atau pakai @ts-expect-error beralasan)" % m.group(1))

    for m in ANY_TYPE.finditer(code):
        line = line_of(code, m.start())
        if not justified(lines, line):
            add(errors, line, "penggunaan 'any' tanpa isolasi/alasan (pakai unknown + narrowing/validator)")

    for m in re.finditer(r"\bthrow\s+['\"`]", original):
        add(errors, line_of(original, m.start()), "melempar literal string (lempar instance of Error)")

    for m in re.finditer(r"@ts-expect-error[^\n]*", original):
        line = line_of(original, m.start())
        directive = m.group(0)
        reason = directive.split("--", 1)[-1].strip() if "--" in directive else ""
        nxt = lines[line].strip() if line < len(lines) else ""
        if len(reason) < 10 and not (nxt.startswith("//") and len(nxt) > 12):
            add(warnings, line, "@ts-expect-error tanpa alasan (tambahkan '-- alasan')")

    for m in re.finditer(r"(?<![=!])[A-Za-z0-9_$\)\]]!\s*(?:\.|\[|\()", code):
        add(warnings, line_of(code, m.start()), "non-null assertion '!' (pakai narrowing/validasi)")

    for m in re.finditer(r"\bas\s+(?!const\b|unknown\b)([A-Z][A-Za-z0-9_.<>\[\]| ]*)", code):
        add(warnings, line_of(code, m.start()), "type assertion 'as %s' — pastikan ada validasi runtime" % m.group(1).strip())

    for pat, desc in (
        (r"\benum\s+[A-Za-z_$]", "enum (pertimbangkan union literal / as const)"),
        (r"\bnamespace\s+[A-Za-z_$]", "namespace di modul ESM (pakai import/export)"),
        (r"\binterface\s+I[A-Z]", "prefiks 'I' pada nama interface"),
        (r"\bconsole\.(?:log|debug)\s*\(", "console.log/debug tertinggal"),
    ):
        for m in re.finditer(pat, code):
            add(warnings, line_of(code, m.start()), desc)

    for m in re.finditer(r"\bJSON\.parse\s*\(", code):
        line = line_of(code, m.start())
        ctx = "\n".join(lines[max(0, line - 3):min(len(lines), line + 3)])
        if not re.search(r"schema|zod|valibot|validat|satisfies", ctx, re.I):
            add(warnings, line, "JSON.parse tanpa validasi skema (tipe TS tidak berlaku saat runtime)")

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
        print("Pemakaian: sh check-typescript.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file TypeScript yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
