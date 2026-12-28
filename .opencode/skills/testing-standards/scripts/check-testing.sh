#!/bin/sh
# Pengecekan statis file tes read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-testing.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

IGNORE_DIRS = {"node_modules", "dist", "build", "coverage"}
SECRET = re.compile(
    r"(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}"
    r"|xox[baprs]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----"
    r"|(?:api[_-]?key|secret|token|password|passwd)\s*[:=]\s*['\"][^'\"]{8,}['\"])",
    re.I,
)
FAKE_CLOCK = re.compile(r"useFakeTimers|setSystemTime|fakeTimers|freeze_time|freezegun|sinon|fakeClock|clock\.Now|TestClock", re.I)


def is_test_file(name):
    lower = name.lower()
    return (
        ".test." in lower
        or ".spec." in lower
        or lower.endswith("_test.go")
        or (lower.startswith("test_") and lower.endswith(".py"))
    )


def mask_code(text):
    """Mask komentar & literal string dengan spasi (jumlah baris tetap selaras)."""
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
        if ch == "#" and (i == 0 or text[i - 1] == "\n"):
            while i < n and text[i] != "\n":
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
            if is_test_file(os.path.basename(p)):
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in IGNORE_DIRS]
                for f in sorted(files):
                    if is_test_file(f):
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def has_reason(lines, line):
    """Periksa apakah baris skip memiliki komentar alasan pada baris itu atau 2 baris sebelumnya."""
    for idx in range(max(0, line - 3), min(len(lines), line)):
        text = lines[idx]
        m = re.search(r"(?://|#|/\*)\s*(.+?)(?:\*/)?$", text)
        if m and len(m.group(1).strip()) >= 4:
            return True
    return False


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

    # ERROR: pengunci suite & tidur nyata
    for m in re.finditer(
        r"\b(?:it|test|describe|suite|context)\.only\s*\(|\b(?:fdescribe|fit|fcontext|fsuite)\s*\(",
        code,
    ):
        add(errors, line_of(code, m.start()), ".only/fit/fdescribe tertinggal (mengunci suite tes)")

    for m in re.finditer(r"\btime\.Sleep\s*\(", code):
        add(errors, line_of(code, m.start()), "time.Sleep() di tes (pakai fake clock / tunggu kondisi)")

    for m in re.finditer(r"\bsetTimeout\s*\(([^;\n]*)", code):
        args = m.group(1)
        dm = re.search(r",\s*(\d[\d_]*)\s*\)", args)
        if dm:
            delay = int(dm.group(1).replace("_", ""))
            if delay >= 100:
                add(errors, line_of(code, m.start()), "setTimeout dengan jeda %d ms untuk sinkronisasi (pakai fake timer/tunggu kondisi)" % delay)
                continue
        add(warnings, line_of(code, m.start()), "setTimeout di file tes (pastikan bukan penantian sinkronisasi)")

    for m in re.finditer(r"\bcatch\s*(?:\([^)]*\))?\s*\{\s*\}", code):
        add(errors, line_of(code, m.start()), "catch kosong menelan error (tes kehilangan sinyal kegagalan)")

    for m in SECRET.finditer(original):
        add(errors, line_of(original, m.start()), "kemungkinan kredensial/rahasia di tes/fixture (pakai dummy; rotasi dulu bila bocor)")

    # WARN: skip tanpa alasan, nondeterminisme, debug log
    for m in re.finditer(r"\.(?:skip|todo)\s*\(|\b(?:xit|xtest)\s*\(|\bt\.Skip(?:f|Now)?\s*\(", code):
        line = line_of(code, m.start())
        if not has_reason(lines, line):
            add(warnings, line, "skip tanpa komentar alasan (tambahkan alasan & tiket)")

    for m in re.finditer(r"\bMath\.random\s*\(", code):
        add(warnings, line_of(code, m.start()), "Math.random() di tes (buat deterministik dengan injeksi/stub RNG)")

    if re.search(r"\bDate\.now\s*\(", code) and not FAKE_CLOCK.search(original):
        for m in re.finditer(r"\bDate\.now\s*\(", code):
            add(warnings, line_of(code, m.start()), "Date.now() langsung tanpa fake clock (bisa flaky)")

    for m in re.finditer(r"\bconsole\.(?:log|debug)\s*\(", code):
        add(warnings, line_of(code, m.start()), "console.log/debug di tes (pakai assertion, bukan log)")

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
        print("Pemakaian: sh check-testing.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file tes yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
