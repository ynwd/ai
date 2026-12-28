#!/bin/sh
# Pengecekan statis praktik database read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-database.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".sql", ".ts", ".js", ".go"}
SKIP_DIRS = {".git", "node_modules", "dist", "build", "coverage"}
SQL_WORD = re.compile(
    r"\b(?:SELECT|INSERT|UPDATE|DELETE|DROP|ALTER|CREATE|TRUNCATE|FROM|WHERE|SET|PRAGMA)\b",
    re.I,
)


def scan(text, is_sql):
    """Hasilkan (nocmt, masked) sepanjang text: komentar dihapus; masked juga menghapus isi string."""
    nocmt, masked = list(text), list(text)
    n, i = len(text), 0
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        prev = text[i - 1] if i > 0 else ""
        nxt2 = text[i + 2] if i + 2 < n else ""
        is_dash_comment = ch == "-" and nxt == "-" and (
            is_sql or not prev.strip() or not nxt2.strip()
        )
        if is_dash_comment or (ch == "/" and nxt == "/"):
            j = i
            while j < n and text[j] != "\n":
                nocmt[j] = masked[j] = " "
                j += 1
            i = j
            continue
        if ch == "/" and nxt == "*":
            j = i
            while j < n and not (text[j] == "*" and j + 1 < n and text[j + 1] == "/"):
                if text[j] != "\n":
                    nocmt[j] = masked[j] = " "
                j += 1
            if j < n:
                nocmt[j] = masked[j] = " "
                if j + 1 < n:
                    nocmt[j + 1] = masked[j + 1] = " "
            i = j + 2
            continue
        if ch in ("'", '"', "`"):
            q, start, j = ch, i, i + 1
            while j < n:
                if text[j] == "\\" and j + 1 < n:
                    if text[j + 1] != "\n":
                        masked[j] = masked[j + 1] = " "
                    j += 2
                    continue
                if text[j] == q:
                    break
                if text[j] != "\n":
                    masked[j] = " "
                j += 1
            masked[start] = " "
            if j < n:
                masked[j] = " "
            i = j + 1
            continue
        i += 1
    return "".join(nocmt), "".join(masked)


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def statements(text):
    start = 0
    for m in re.finditer(r";", text):
        yield start, text[start:m.start()]
        start = m.end()
        if start < len(text) and text[start] == "\n":
            start += 1
    if start < len(text):
        yield start, text[start:]


def collect_files(paths):
    out = []
    for p in paths:
        if os.path.isfile(p):
            if os.path.splitext(p)[1].lower() in EXTS:
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in SKIP_DIRS]
                for f in sorted(files):
                    if os.path.splitext(f)[1].lower() in EXTS:
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        original = fh.read()
    is_sql = os.path.splitext(path)[1].lower() == ".sql"
    nocmt, masked = scan(original, is_sql)
    # Pada .sql, teks pernyataan berasal dari nocmt (string SQL dipertahankan, komentar dihapus).
    # Pada bahasa pemrograman, dari masked (menghindari false positive pada string dokumentasi).
    target = nocmt if is_sql else masked
    errors, warnings, seen = [], [], set()

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    safe_lines = [
        i for i, line in enumerate(original.splitlines(), 1)
        if re.search(r"(?:--|//|#)\s*(?:reversible|safe)\b", line, re.I)
    ]
    has_timeout = bool(re.search(r"\b(?:lock_timeout|statement_timeout)\b", nocmt, re.I))
    has_lock_review = any(
        re.search(r"(?i)\b(?:lock|timeout|evaluasi|concurrently)\b", line)
        for line in original.splitlines()
    )

    # Aturan ERROR berbasis pernyataan
    for offset, stmt in statements(target):
        line_start = line_of(original, offset)

        for m in re.finditer(r"\bSELECT\s+(?:DISTINCT\s+)?\*", stmt, re.I):
            add(errors, line_of(original, offset + m.start()), "SELECT * dilarang (sebutkan kolom eksplisit; COUNT(*) diperbolehkan)")

        for m in re.finditer(r"\bDELETE\s+FROM\s+[\w.\"`\[\]]+([^;]*)", stmt, re.I):
            if not re.search(r"\bWHERE\b", m.group(1), re.I):
                add(errors, line_of(original, offset + m.start()), "DELETE FROM tanpa WHERE (berisiko menghapus seluruh tabel)")

        for m in re.finditer(r"\bUPDATE\s+[\w.\"`\[\]]+\s+SET\b([^;]*)", stmt, re.I):
            if not re.search(r"\bWHERE\b", m.group(1), re.I):
                add(errors, line_of(original, offset + m.start()), "UPDATE ... SET tanpa WHERE (berisiko mengubah seluruh tabel)")

        for m in re.finditer(r"\b(?:DROP\s+(?:TABLE|DATABASE|SCHEMA)|TRUNCATE(?:\s+TABLE)?)\b", stmt, re.I):
            ln = line_of(original, offset + m.start())
            if not any(ln - 5 <= sl <= ln + 1 for sl in safe_lines):
                add(errors, ln, "migrasi destruktif tanpa penanda -- safe / -- reversible (wajib backup & evaluasi)")

        for m in re.finditer(r"\bPRAGMA\s+foreign_keys\s*=\s*(?:OFF|0)\b", stmt, re.I):
            add(errors, line_of(original, offset + m.start()), "PRAGMA foreign_keys = OFF melemahkan integritas referensial")

        # Aturan WARN berbasis pernyataan
        if is_sql:
            for m in re.finditer(r"\bCREATE\s+(?:UNIQUE\s+)?INDEX\b([^;]*)", stmt, re.I):
                if not re.search(r"\bCONCURRENTLY\b", m.group(1), re.I):
                    add(warnings, line_of(original, offset + m.start()), "CREATE INDEX tanpa CONCURRENTLY (mengunci tabel di produksi)")

        for m in re.finditer(r"\bALTER\s+TABLE\b", stmt, re.I):
            ln = line_of(original, offset + m.start())
            if not (has_timeout or has_lock_review or any(ln - 3 <= sl <= ln + 1 for sl in safe_lines)):
                add(warnings, ln, "ALTER TABLE tanpa evaluasi lock (pertimbangkan lock_timeout / CONCURRENTLY / expand-contract)")

        if re.search(r"\bSELECT\b", stmt, re.I) and re.search(r"\bFROM\b", stmt, re.I):
            if not re.search(r"\b(?:LIMIT|FETCH\s+(?:FIRST|NEXT)|TOP)\b", stmt, re.I) and not re.search(
                r"\b(?:COUNT|SUM|AVG|MIN|MAX)\s*\(", stmt, re.I
            ):
                add(warnings, line_start, "query SELECT tanpa LIMIT (batasi hasil atau pakai pagination keyset)")

    # SQL injection melalui konkatenasi / template / format pada string query (komentar sudah dihapus)
    for lineno, line in enumerate(nocmt.splitlines(), 1):
        if not SQL_WORD.search(line):
            continue
        spans = list(re.finditer(r"(['\"`])((?:\\.|(?!\1)[^\n])*)\1", line))
        for s in spans:
            if not SQL_WORD.search(s.group(2)):
                continue
            before, after = line[:s.start()].rstrip(), line[s.end():].lstrip()
            if after.startswith("+") or before.endswith("+"):
                add(errors, lineno, "concatenasi string query SQL (SQL injection; pakai parameterized query)")
                break
            if (
                "${" in s.group(2)
                or "%s" in s.group(2)
                or re.search(r"\b(?:format|Sprintf|printf)\s*\(", before + " " + after)
                or re.search(r"%\s*s\b", after)
            ):
                add(errors, lineno, "format/placeholder manual pada string query SQL (SQL injection; pakai parameterized query)")
                break

    for m in re.finditer(r"`([^`]*)`", nocmt):
        if SQL_WORD.search(m.group(1)) and "${" in m.group(1):
            add(errors, line_of(nocmt, m.start()), "template literal SQL dengan interpolasi ${} (SQL injection; pakai parameterized query)")

    # Panggilan query tanpa parameter (hanya satu argumen literal)
    for m in re.finditer(
        r"\b(?:sqlite3|db|pool|conn|tx)\.(?:query|Query|QueryRow|QueryContext|QueryRowContext|exec|Exec|ExecContext)\s*\(\s*([\"'`])([^\"'`\n]*)\1\s*\)",
        nocmt,
        re.I,
    ):
        sql = m.group(2)
        if SQL_WORD.search(sql) and not re.search(r"(?:\$\d+|:\w+|@\w+|\?)", sql):
            add(warnings, line_of(nocmt, m.start()), "sqlite3/db.query tanpa parameter (pakai placeholder/parameterized query)")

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
        print("Pemakaian: sh check-database.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file SQL/JS/TS/Go yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
