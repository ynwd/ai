#!/bin/sh
# Pengecekan statis desain API read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-api-design.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".yaml", ".yml", ".proto", ".ts", ".go"}
SKIP_DIRS = {".git", "node_modules", "dist", "build", "coverage"}
VERSION_PATH = re.compile(r"^/(?:api/)?v\d+(?:/|$)", re.I)


def mask_comments(text):
    """Mask komentar // dan /* */ dengan spasi (posisi & baris tetap selaras)."""
    out = list(text)
    n, i = len(text), 0
    while i < n:
        ch, nxt = text[i], text[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt in ("/", "*"):
            j = i
            if nxt == "/":
                while j < n and text[j] != "\n":
                    out[j] = " "
                    j += 1
            else:
                while j < n and not (text[j] == "*" and j + 1 < n and text[j + 1] == "/"):
                    if text[j] != "\n":
                        out[j] = " "
                    j += 1
                if j < n:
                    out[j] = " "
                    if j + 1 < n:
                        out[j + 1] = " "
                    j += 2
            i = j
            continue
        i += 1
    return "".join(out)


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


def yaml_rows(text):
    rows = []
    for lineno, line in enumerate(text.splitlines(), 1):
        expanded = line.expandtabs(2)
        stripped = expanded.strip()
        if not stripped or stripped.startswith("#"):
            continue
        rows.append((lineno, len(expanded) - len(expanded.lstrip(" ")), stripped))
    return rows


def check_openapi(path, original):
    errors, warnings, seen = [], [], set()

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    rows = yaml_rows(original)
    header_versioning = bool(re.search(r"name\s*:\s*['\"]?x-api-version['\"]?", original, re.I))

    # servers dengan http:// (non-TLS)
    servers_indent = None
    for lineno, indent, text in rows:
        if servers_indent is not None and indent <= servers_indent:
            servers_indent = None
        if re.match(r"^servers\s*:", text, re.I):
            servers_indent = indent
            if "http://" in text:
                add(errors, lineno, "servers memakai http:// (wajib https://)")
            continue
        if servers_indent is not None and indent > servers_indent:
            if re.search(r"^(?:-\s*)?url\s*:\s*['\"]?http://", text, re.I):
                add(errors, lineno, "servers memakai http:// (wajib https://)")

    # get:/delete: dengan requestBody:
    operation = None
    for lineno, indent, text in rows:
        if operation is not None and indent <= operation[0]:
            operation = None
        m = re.match(r"^(get|delete)\s*:(.*)$", text, re.I)
        if m:
            operation = (indent, m.group(1).lower(), lineno)
            continue
        if operation is not None and indent > operation[0] and re.match(r"^requestBody\s*:", text, re.I):
            add(errors, lineno, "operasi %s tidak boleh memiliki requestBody" % operation[1])

    # Respons 2xx/default tanpa description:
    responses_indent = None
    for idx, (lineno, indent, text) in enumerate(rows):
        if responses_indent is not None and indent <= responses_indent:
            responses_indent = None
        m_resp = re.match(r"^responses\s*:(.*)$", text, re.I)
        if m_resp:
            if re.search(r"\bdescription\s*:", m_resp.group(1), re.I):
                responses_indent = None
            else:
                responses_indent = indent
            continue
        if responses_indent is None or indent <= responses_indent:
            continue
        m_status = re.match(r"^['\"]?(\d{3}|2XX|default)['\"]?\s*:(.*)$", text, re.I)
        if not m_status:
            continue
        rest = m_status.group(2)
        if re.search(r"\bdescription\s*:", rest, re.I):
            continue
        found = False
        for _, later_indent, later_text in rows[idx + 1:]:
            if later_indent <= indent:
                break
            if re.match(r"^description\s*:", later_text, re.I):
                found = True
                break
        if not found:
            add(errors, lineno, "respons %s tanpa description" % m_status.group(1))

    # Path pada blok paths: tanpa prefiks versi (/v1/ dll.)
    if not header_versioning:
        paths_indent = None
        for lineno, indent, text in rows:
            if paths_indent is not None and indent <= paths_indent:
                paths_indent = None
            if re.match(r"^paths\s*:", text, re.I):
                paths_indent = indent
                continue
            if paths_indent is not None and indent > paths_indent:
                m_path = re.match(r"^(/[^\s:'\"]*)\s*:", text)
                if m_path and not VERSION_PATH.match(m_path.group(1)):
                    add(errors, lineno, "path %s tanpa prefiks versi (/v1/ dll.)" % m_path.group(1))

    # Peringatan struktur kontrak
    has_version = bool(re.search(r"(?m)^\s*version\s*:", original, re.I)) or bool(
        re.search(r"info\s*:\s*\{[^}]*version\s*:", original, re.I)
    )
    operation_keys = any(re.match(r"^(?:get|post|put|patch|delete|options|head)\s*:", t, re.I) for _, _, t in rows)
    has_op_id = bool(re.search(r"(?m)^\s*operationId\s*:", original, re.I))
    has_security = bool(re.search(r"(?m)^\s*security\s*:", original, re.I)) or bool(
        re.search(r"(?m)^\s*securitySchemes\s*:", original, re.I)
    )
    has_servers = any(re.match(r"^servers\s*:", t, re.I) for _, _, t in rows)

    if not has_version:
        add(warnings, 1, "tidak ada info.version pada spesifikasi")
    if operation_keys and not has_op_id:
        add(warnings, 1, "tidak ada operationId pada operasi")
    if not has_security:
        add(warnings, 1, "tidak ada security / securitySchemes pada kontrak")
    if not has_servers:
        add(warnings, 1, "tidak ada servers pada kontrak")

    return errors, warnings


def check_proto(path, original):
    errors, warnings, seen = [], [], set()
    code = mask_comments(original)

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    if not re.search(r'(?m)^\s*syntax\s*=\s*["\']proto3["\']\s*;', code):
        add(errors, 1, 'file .proto tanpa syntax = "proto3"')
    if not re.search(r"(?m)^\s*package\s+[A-Za-z_][\w.]*\s*;", code):
        add(errors, 1, "file .proto tanpa deklarasi package")
    return errors, warnings


def check_code(path, original):
    errors, warnings, seen = [], [], set()
    code = mask_comments(original)

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    for lineno, line in enumerate(code.splitlines(), 1):
        if re.search(r"\b(?:err|error)\.stack\b", line, re.I) and (
            re.search(r"\.(?:json|send|write|writeString|JSON|Send|Write)\s*\(", line)
            or re.search(r"\b(?:res|response|w|c|ctx)\.(?:json|send|write|status)|http\.Error|\bstack\s*:", line)
        ):
            add(errors, lineno, "mengembalikan err.stack pada respons HTTP (bocorkan detail internal)")

    route_pat = (
        r"\b(?:app|router|r|mux|e|server|api)\.(?:get|post|put|patch|delete|HandleFunc|Handle|GET|POST|PUT|PATCH|DELETE)"
        r"\s*\(\s*[\"'`](/[^\"'`]*)[\"'`]"
        r"|@(?:Get|Post|Put|Patch|Delete)\s*\(\s*[\"'`](/[^\"'`]*)[\"'`]"
    )
    for m in re.finditer(route_pat, code):
        route = m.group(1) or m.group(2)
        if not VERSION_PATH.match(route):
            add(warnings, code.count("\n", 0, m.start()) + 1, "route %s tanpa prefiks versi (/v1/ dll.)" % route)

    return errors, warnings


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        original = fh.read()
    ext = os.path.splitext(path)[1].lower()

    if ext in (".yaml", ".yml"):
        # Abaikan file YAML non-OpenAPI (CI, docker-compose, konfigurasi lain).
        if not re.search(r"(?m)^\s*(?:openapi|swagger)\s*:", original, re.I):
            errors, warnings = [], []
        else:
            errors, warnings = check_openapi(path, original)
    elif ext == ".proto":
        errors, warnings = check_proto(path, original)
    else:
        errors, warnings = check_code(path, original)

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
        print("Pemakaian: sh check-api-design.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file OpenAPI/proto/TS/Go yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
