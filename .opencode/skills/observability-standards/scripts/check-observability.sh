#!/bin/sh
# Pengecekan statis observabilitas read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-observability.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

CODE_EXTS = {".ts", ".tsx", ".js", ".mjs", ".go"}
CONFIG_EXTS = {".yaml", ".yml", ".json"}
SKIP_DIRS = {"node_modules", "dist", "build", "coverage"}
SENSITIVE = re.compile(
    r"(?<![A-Za-z0-9_])(?:password|passwd|token|authorization|secret|api[_-]?key)(?![A-Za-z0-9_])",
    re.I,
)
HIGH_CARDINALITY = re.compile(
    r"^(?:user[_-]?id|email|request[_-]?id|session[_-]?id|trace[_-]?id|ip[_-]?address|client[_-]?ip)$",
    re.I,
)


def collect_files(paths):
    out = []
    for p in paths:
        if os.path.isfile(p):
            if os.path.splitext(p)[1].lower() in CODE_EXTS | CONFIG_EXTS:
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in SKIP_DIRS]
                for f in sorted(files):
                    if os.path.splitext(f)[1].lower() in CODE_EXTS | CONFIG_EXTS:
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def is_test(path):
    return bool(
        re.search(r"(?:^|[/.])(?:tests?|__tests__|specs?|__mocks__)(?:[/.]|$)", path, re.I)
        or re.search(r"\.(?:test|spec)\.", path)
        or path.endswith("_test.go")
    )


def mask_code(text):
    """Mask komentar & literal string dengan spasi (baris tetap selaras)."""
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


def balanced(text, start, limit=4000):
    """Ambil isi dari kurung/tanda kurung pembuka di posisi start."""
    pairs = {"(": ")", "[": "]", "{": "}"}
    close = pairs.get(text[start])
    if not close:
        return ""
    depth, i, n, q = 0, start, min(len(text), start + limit), ""
    while i < n:
        ch = text[i]
        if q:
            if ch == "\\":
                i += 2
                continue
            if ch == q:
                q = ""
        elif ch in ("'", '"', "`"):
            q = ch
        elif ch == text[start]:
            depth += 1
        elif ch == close:
            depth -= 1
            if depth == 0:
                return text[start + 1:i]
        i += 1
    return text[start + 1:n]


def add(bucket, seen, line, msg):
    key = (line, msg)
    if key not in seen:
        seen.add(key)
        bucket.append("baris %d: %s" % (line, msg))


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        original = fh.read()
    ext = os.path.splitext(path)[1].lower()
    is_code = ext in CODE_EXTS
    is_config = ext in CONFIG_EXTS
    test = is_test(path)
    code = mask_code(original) if is_code else ""
    errors, warnings, seen_err, seen_warn = [], [], set(), set()

    if is_code and not test:
        for m in re.finditer(r"\bconsole\.(?:log|debug)\s*\(", code):
            add(errors, seen_err, line_of(code, m.start()),
                "console.log/debug (pakai logger terstruktur & redaction)")

        # Field sensitif pada pemanggilan logger.*/log.*
        for m in re.finditer(r"\b(?:logger|log)\.[A-Za-z_]\w*\s*\(", original):
            pos = m.end() - 1
            arg = balanced(original, pos, 3000)
            line = line_of(original, m.start())
            if re.search(
                r"(?i)(?<![A-Za-z0-9_])(?:password|passwd|token|authorization|secret|api[_-]?key)(?![A-Za-z0-9_])\s*:\s*\S",
                arg,
            ) or re.search(
                r"(?i)\{\s*(?:[A-Za-z0-9_]+\s*,\s*)*(?:password|passwd|token|authorization|secret|api[_-]?key)\s*[,}]",
                arg,
            ) or re.search(
                r"(?i)[\"'](?:password|passwd|token|authorization|secret|api[_-]?key)[\"']\s*[:=]\s*[\"'\w$]",
                arg,
            ):
                add(errors, seen_err, line,
                    "field log sensitif (password/token/authorization/secret/apiKey) tanpa redaction")

        # Label metrik berkardinalitas tinggi
        for m in re.finditer(r"(?i)\b(?:labelNames|labels)\b\s*:?\s*(?:\[\]string\s*)?([\[{])", original):
            seg = balanced(original, m.start(1), 4000)
            for hit in re.finditer(r"[\"']([^\"']+)[\"']", seg):
                if HIGH_CARDINALITY.match(hit.group(1)):
                    add(errors, seen_err, line_of(original, m.start()),
                        "label metrik berkardinalitas tinggi '%s' (pakai dimensi rendah: method/status/route)"
                        % hit.group(1))

        # Nama metrik counter/histogram tanpa suffix yang disepakati
        for m in re.finditer(r"(?i)\b(?:new\s+|New)?(?:Counter|Histogram|Summary)(?:Vec)?\s*\(", original):
            arg = balanced(original, m.end() - 1, 2000)
            nm = re.search(r"(?i)\bname\s*:\s*[\"']([^\"']+)[\"']", arg)
            if nm and not re.search(r"_(?:total|seconds|bucket)$", nm.group(1)):
                add(warnings, seen_warn, line_of(original, m.start()),
                    "nama metrik '%s' tanpa _total/_seconds/_bucket" % nm.group(1))

        for m in re.finditer(r"\bconsole\.(?:info|warn)\s*\(", code):
            add(warnings, seen_warn, line_of(code, m.start()),
                "console.info/warn (pakai logger terstruktur)")
        for m in re.finditer(r"\bMath\.random\s*\(", code):
            add(warnings, seen_warn, line_of(code, m.start()),
                "Math.random() untuk ID trace/span (pakai OTel/crypto.randomUUID())")

    if is_config and not test:
        if re.search(r"(?i)\blevel\s*:\s*['\"]?debug['\"]?(?:\s|$)", original):
            add(errors, seen_err, 1, "level: debug pada konfigurasi (matikan debug di produksi)")
        if ext in {".yaml", ".yml"}:
            for m in re.finditer(r"(?im)^(\s*)slo\s*:\s*(.*)$", original):
                indent = len(m.group(1))
                inline = m.group(2)
                if re.search(r"(?i)target|objective", inline):
                    continue
                rest = original[m.end():]
                found = False
                for line in rest.splitlines():
                    if line.strip() and len(line) - len(line.lstrip()) <= indent:
                        break
                    if re.search(r"(?i)\b(?:target|objective)\b", line):
                        found = True
                        break
                if not found:
                    add(errors, seen_err, line_of(original, m.start()),
                        "slo: tanpa target/objective yang terukur")
            if re.search(r"(?im)^\s*kind\s*:\s*(?:Deployment|StatefulSet|DaemonSet)\b", original) \
                    or re.search(r"(?im)^\s*services\s*:", original):
                if not re.search(r"(?i)readinessProbe|livenessProbe|startupProbe|healthcheck", original):
                    add(warnings, seen_warn, 1,
                        "manifest deploy tanpa health/readiness/liveness probe")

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
        print("Pemakaian: sh check-observability.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file kode/konfigurasi yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
