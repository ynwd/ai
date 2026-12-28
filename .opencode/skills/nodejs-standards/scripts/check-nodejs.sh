#!/bin/sh
# Pengecekan statis Node.js read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-nodejs.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".js", ".mjs", ".cjs", ".ts", ".mts"}
SECRET = re.compile(
    r"(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}"
    r"|xox[baprs]-[A-Za-z0-9-]{10,}"
    r"|(api[_-]?key|secret|token|password|passwd)\s*[:=]\s*['\"][^'\"]{8,}['\"])",
    re.I,
)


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
    errors, warnings, seen = [], [], set()

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    for pat, desc in (
        (r"\beval\s*\(", "eval() dilarang"),
        (r"\bnew\s+Function\s*\(", "new Function() dilarang"),
        (r"\bnew\s+Buffer\s*\(", "new Buffer() usang (pakai Buffer.from/alloc)"),
        (r"\bdebugger\b", "debugger tertinggal"),
        (r"\.(?:send|json|end)\s*(?:\(\s*(?:err|error)\.stack|\(\s*\{[^}]*(?:err|error)\.stack)", "membocorkan error.stack ke respons HTTP"),
    ):
        for m in re.finditer(pat, code):
            add(errors, line_of(code, m.start()), desc)

    for m in re.finditer(r"\b(?:child_process\.)?(?:exec|execSync)\s*\([^;)]*(?:\$\{|\+)", original):
        add(errors, line_of(original, m.start()), "exec/execSync dengan input dinamis (command injection; pakai execFile/spawn array)")

    for m in SECRET.finditer(original):
        add(errors, line_of(original, m.start()), "kemungkinan kredensial/rahasia tertanam di kode")

    for m in re.finditer(r"\bthrow\s+['\"`]", original):
        add(errors, line_of(original, m.start()), "melempar literal string (lempar instance of Error)")

    for pat, desc in (
        (r"\b(?:readFileSync|writeFileSync|appendFileSync|readdirSync|statSync|existsSync|rmSync|mkdirSync)\s*\(", "I/O sinkron (hindari di jalur request; pakai node:fs/promises)"),
        (r"\bconsole\.(?:log|debug)\s*\(", "console.log/debug (pakai logger terstruktur)"),
        (r"\bcatch\s*\([^)]*\)\s*\{\s*\}", "catch kosong menelan error"),
        (r"\bprocess\.exit\s*\(", "process.exit() (pastikan hanya di entrypoint/graceful shutdown)"),
        (r"\bshell\s*:\s*true\b", "shell: true meningkatkan risiko command injection"),
        (r"\b(?:exec|execSync)\s*\(", "exec/execSync (utamakan execFile/spawn dengan array argumen)"),
        (r"path\.join\s*\([^)]*(?:req\.|params|query|body|userInput)", "path.join dengan input pengguna (cegah path traversal dengan resolve + prefix)"),
        (r"\bcors\s*\([^)]*origin\s*:\s*['\"]\*['\"]", "CORS wildcard (batasi origin allowlist)"),
        (r"\b\.substr\s*\(", ".substr() usang (pakai .slice())"),
        (r"\bprocess\.env\.[A-Z][A-Z0-9_]*\b", "akses process.env langsung (validasi env sekali saat startup)"),
    ):
        for m in re.finditer(pat, code):
            add(warnings, line_of(code, m.start()), desc)

    if re.search(r"^\s*import\s", code, re.M) and re.search(r"\brequire\s*\(", code):
        add(warnings, 1, "require() bercampur dengan ESM import")

    if re.search(r"\bfetch\s*\(", code) and not re.search(r"AbortSignal|AbortController|\bsignal\b|timeout", code, re.I):
        warnings.append("fetch tanpa timeout/AbortSignal terlihat di file ini")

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
        print("Pemakaian: sh check-nodejs.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file Node.js/JS/TS yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
