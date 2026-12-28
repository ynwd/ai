#!/bin/sh
# Pengecekan statis Go read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-golang.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

SECRET = re.compile(
    r"(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}"
    r"|xox[baprs]-[A-Za-z0-9-]{10,}"
    r"|(api[_-]?key|secret|token|password|passwd)\s*[:=]\s*[\"'`][^\"'`]{8,}[\"'`])",
    re.I,
)


def mask_code(text):
    """Mask komentar & literal string Go dengan spasi (posisi & baris tetap selaras)."""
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
        if ch == "`":
            out[i] = " "
            i += 1
            while i < n and text[i] != "`":
                if text[i] != "\n":
                    out[i] = " "
                i += 1
            if i < n:
                out[i] = " "
                i += 1
            continue
        if ch in ('"', "'"):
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
            if p.endswith(".go"):
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in {"vendor", "node_modules"}]
                for f in sorted(files):
                    if f.endswith(".go"):
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        original = fh.read()
    code = mask_code(original)
    errors, warnings, seen = [], [], set()
    is_main = os.path.basename(path) == "main.go"
    is_test = path.endswith("_test.go")

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    for m in SECRET.finditer(original):
        add(errors, line_of(original, m.start()), "kemungkinan kredensial/rahasia tertanam di kode")

    for pat, desc in (
        (r"\bdb\.(?:Query|QueryRow|Exec|QueryContext|QueryRowContext|ExecContext)\s*\([^;)]*(?:\+|fmt\.Sprintf)", "query SQL dengan konkatenasi (wajib parameterized)"),
        (r"(?:\"SELECT|\"INSERT|\"UPDATE|\"DELETE)[^;]*\+", "string SQL dibangun dengan konkatenasi (wajib parameterized)"),
        (r"\bexec\.Command(?:Context)?\s*\([^;)]*\"\s*,\s*\"(?:-c|/C)\"", "exec.Command dengan shell -c (risiko command injection)"),
    ):
        for m in re.finditer(pat, original, re.I):
            add(errors, line_of(original, m.start()), desc)

    for m in re.finditer(r"\bpanic\s*\(", code):
        if not is_main and not is_test:
            add(warnings, line_of(code, m.start()), "panic di luar main/test (kembalikan error bila memungkinkan)")

    for m in re.finditer(r"\bfmt\.Errorf\s*\([^)]*%v[^)]*,\s*err\b", original):
        add(warnings, line_of(original, m.start()), "bungkus error dengan %w agar errors.Is/As bekerja")

    for pat, desc in (
        (r"\bfmt\.Print(?:ln|f)?\s*\(", "fmt.Print* (pakai log/slog di layanan)"),
        (r"\bioutil\.", "paket ioutil usang (pakai os/io)"),
        (r"\bos\.Getenv\s*\(", "akses os.Getenv langsung (validasi env sekali saat startup)"),
        (r"\bcontext\.(?:Background|TODO)\s*\(", "context.Background/TODO (pastikan tidak mengganti ctx request)"),
        (r"\"math/rand\"|import\s+\"math/rand\"", "math/rand (pakai crypto/rand untuk rahasia, math/rand/v2 untuk non-rahasia)"),
        (r"\bdefer\s+[^;\n]*\.Close\s*\(\s*\)", "defer Close (pastikan tidak di dalam loop tanpa batas)"),
    ):
        for m in re.finditer(pat, code):
            add(warnings, line_of(code, m.start()), desc)

    if re.search(r"\bhttp\.(?:Get|Post|Head)\s*\(", code) and not re.search(r"http\.Client|Timeout", code):
        add(warnings, 1, "http.Get/Post memakai DefaultClient tanpa timeout")
    if re.search(r"&http\.Server\s*\{|\bhttp\.ListenAndServe\s*\(", code) and "ReadHeaderTimeout" not in code:
        add(warnings, 1, "http.Server tanpa ReadHeaderTimeout (risiko Slowloris)")
    if re.search(r"\bio\.ReadAll\s*\(\s*[\w.]+\.Body\s*\)", code) and "MaxBytesReader" not in code:
        add(warnings, 1, "io.ReadAll(r.Body) tanpa http.MaxBytesReader")
    if is_test and re.search(r"\btime\.Sleep\s*\(", code):
        add(warnings, 1, "time.Sleep di tes (pertimbangkan testing/synctest)")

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
        print("Pemakaian: sh check-golang.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file .go yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
