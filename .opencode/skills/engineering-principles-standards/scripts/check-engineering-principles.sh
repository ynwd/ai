#!/bin/sh
# Pengecekan statis prinsip software engineering read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-engineering-principles.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import json
import os
import re
import sys

IGNORE_DIRS = {"node_modules", "dist", "build", "coverage", ".git", ".opencode"}
CODE_EXTS = {".js", ".mjs", ".cjs", ".jsx", ".ts", ".tsx", ".mts", ".cts", ".go", ".py"}
TS_EXTS = {".ts", ".tsx", ".mts", ".cts"}
STDLIB_MICRO_DEPS = {
    "left-pad", "is-odd", "is-even", "is-number", "array-flatten",
    "clone", "deep-equal", "moment",
}
COMMON_LITERALS = {
    "use strict", "use client", "use server", "application/json",
    "text/plain", "text/html", "utf-8", "GET", "POST", "PUT", "DELETE",
    "error", "success", "pending", "true", "false", "http://", "https://",
}


def scan(text, keep_strings=False):
    """Mask komentar (dan string bila keep_strings=False) dengan spasi; jumlah baris tetap."""
    out = list(text)
    n, i = len(text), 0
    while i < n:
        ch, nxt = text[i], text[i + 1] if i + 1 < n else ""
        if ch in ("'", '"', "`"):
            q = ch
            if not keep_strings:
                out[i] = " "
            i += 1
            while i < n and text[i] != q:
                if text[i] == "\\" and i + 1 < n:
                    if not keep_strings:
                        out[i] = out[i + 1] = " "
                    i += 2
                    continue
                if not keep_strings and text[i] != "\n":
                    out[i] = " "
                i += 1
            if i < n:
                if not keep_strings:
                    out[i] = " "
                i += 1
            continue
        if ch == "/" and nxt == "/":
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
        if ch == "#" and (i == 0 or text[i - 1] == "\n"):
            while i < n and text[i] != "\n":
                out[i] = " "
                i += 1
            continue
        i += 1
    return "".join(out)


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def split_top(raw):
    parts, buf, depth = [], [], 0
    pairs = {")": "(", "]": "[", "}": "{", ">": "<"}
    for ch in raw:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth = max(0, depth - 1)
        elif ch == ">" and depth and buf and buf[-1] == "<":
            depth -= 1
        elif ch == "<":
            depth += 1
        if ch == "," and depth == 0:
            parts.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
    parts.append("".join(buf))
    return parts


def arg_names(raw):
    out = []
    for part in split_top(raw):
        p = re.split(r"\s*=\s*", part.strip(), 1)[0].strip()
        if not p:
            continue
        m = re.match(r"^(\.{3})?([A-Za-z_$][\w$]*)", p)
        out.append((m.group(1) or "") + m.group(2) if m else p)
    return out


def collect_files(paths):
    out = []
    for p in paths:
        if os.path.isfile(p):
            if os.path.splitext(p)[1].lower() in CODE_EXTS or os.path.basename(p) == "package.json":
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in IGNORE_DIRS]
                for f in sorted(files):
                    ext = os.path.splitext(f)[1].lower()
                    if ext in CODE_EXTS or f == "package.json":
                        out.append(os.path.join(root, f))
    return sorted(set(out))


JS_FUNC = re.compile(
    r"\b(?:export\s+)?(?:default\s+)?(?:async\s+)?function\s*([A-Za-z_$][\w$]*)\s*\(([^()]*)\)\s*"
    r"(?::[^{;=]+)?\{\s*return\s+([A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)*)\s*\(([^()]*)\)\s*;?\s*\}"
)
JS_ARROW = re.compile(
    r"\b(?:export\s+)?const\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s+)?\(([^()]*)\)\s*"
    r"(?::[^=]+)?=>\s*([A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)*)\s*\(([^()]*)\)\s*;?"
)
PY_FUNC = re.compile(
    r"^[ \t]*def\s+([A-Za-z_]\w*)\s*\(([^()]*)\)\s*(?:->[^:]+)?:\s*\n[ \t]+"
    r"return\s+([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)\s*\(([^()]*)\)\s*$",
    re.M,
)
GO_FUNC = re.compile(
    r"\bfunc\s+([A-Za-z_]\w*)\s*\(([^()]*)\)\s*[^{\n]*\{\s*return\s+"
    r"([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)\s*\(([^()]*)\)\s*\}"
)
SIG = re.compile(
    r"\b(?:function\s+([A-Za-z_$][\w$]*)\s*\(|func\s+([A-Za-z_]\w*)\s*\(|def\s+([A-Za-z_]\w*)\s*\()"
)
BOOLEAN_FLAG = re.compile(
    r"(?:is|enable|use|allow|with|skip)[A-Z]?\w*\s*(?::\s*(?:bool|boolean))?(?:\s*=\s*(?:true|false))?"
)
LITERAL = re.compile(r"""(['"])([^'"\\\n]{6,})\1""")
TRIVIAL_LINE = re.compile(
    r"^(?:[{}()[\];,.:]+|return\s*;?|break|continue|pass|else:|try:|finally:|"
    r"(?:import|from|package|export\s+type)\b.*)$"
)


def check_pass_through(code):
    hits = []
    for regex in (JS_FUNC, JS_ARROW, PY_FUNC, GO_FUNC):
        for m in regex.finditer(code):
            name, params, target, args = m.group(1), m.group(2), m.group(3), m.group(4)
            if target == name or arg_names(params) != arg_names(args):
                continue
            hits.append((line_of(code, m.start()), name, target))
    return hits


def meaningful_rows(code):
    rows = []
    for idx, raw in enumerate(code.splitlines(), 1):
        s = re.sub(r"\s+", " ", raw.strip())
        if len(s) < 12 or TRIVIAL_LINE.match(s):
            continue
        rows.append((idx, s))
    return rows


def find_duplicates(rows, size):
    seen, out = {}, []
    i = 0
    while i <= len(rows) - size:
        key = tuple(line for _, line in rows[i:i + size])
        prev = seen.get(key)
        if prev is not None and i - prev[0] >= size:
            out.append((rows[i][0], prev[1], size))
            i += size
        else:
            if prev is None:
                seen[key] = (i, rows[i][0])
            i += 1
    return out


def check_function_length(code, ext):
    hits = []
    lines = code.splitlines()
    for m in SIG.finditer(code):
        start = line_of(code, m.start()) - 1
        if start >= len(lines):
            continue
        if ext == ".py":
            indent = len(lines[start]) - len(lines[start].lstrip())
            end = start + 1
            while end < len(lines):
                cur = lines[end]
                if cur.strip() and (len(cur) - len(cur.lstrip())) <= indent:
                    break
                end += 1
            length = end - start
        else:
            brace_start = code.find("{", m.end())
            if brace_start < 0:
                continue
            depth, j = 0, brace_start
            while j < len(code):
                if code[j] == "{":
                    depth += 1
                elif code[j] == "}":
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            length = line_of(code, j) - start
        if length > 60:
            hits.append((start + 1, length))
    return hits


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        original = fh.read()
    ext = os.path.splitext(path)[1].lower()
    code = scan(original)
    with_strings = scan(original, keep_strings=True)
    errors, warnings, seen = [], [], set()

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key in seen:
            return
        seen.add(key)
        bucket.append((line, msg))

    # ERROR: jalan pintas & kode mati (YAGNI / fail-fast)
    for m in re.finditer(r"@ts-ignore|@ts-nocheck", code):
        add(errors, line_of(code, m.start()), "penekanan tipe (@ts-ignore/@ts-nocheck) dilarang")
    if ext in TS_EXTS:
        for m in re.finditer(r":\s*any\b|\bas\s+any\b|<any>|any\[\]", code):
            add(errors, line_of(code, m.start()), "tipe any dilarang (pakai unknown + narrowing/validator)")
    for m in re.finditer(r"\bcatch\s*(?:\([^)]*\))?\s*\{\s*\}", code):
        add(errors, line_of(code, m.start()), "catch kosong menelan error (fail-fast: tangani atau propagasikan)")
    for m in re.finditer(r"^\s*except\b[^:]*:\s*(?:pass|\.\.\.)\s*$", code, re.M):
        add(errors, line_of(code, m.start()), "except: pass menelan error (fail-fast)")
    for m in re.finditer(r"\b(?:if|while)\s*\(\s*(?:false|0)\s*\)|\b(?:if|while)\s+False\s*:", code):
        add(errors, line_of(code, m.start()), "cabang/kode mati (YAGNI: hapus)")

    # ERROR: lapisan/helper pass-through (reuse dulu, KISS)
    for line, name, target in check_pass_through(code):
        add(errors, line, "helper '%s' hanya pass-through ke '%s' tanpa nilai tambah (pakai yang sudah ada)" % (name, target))

    # ERROR/WARN: duplikasi blok (DRY)
    rows = meaningful_rows(code)
    dup_errors = find_duplicates(rows, 6)
    for line, first, size in dup_errors[:5]:
        add(errors, line, "duplikasi %d baris identik dengan baris %d (DRY/SSOT: ekstrak satu sumber)" % (size, first))
    err_ranges = [(line - size, line) for line, _, size in dup_errors]
    for line, first, size in find_duplicates(rows, 4)[:5]:
        if any(a <= line <= b for a, b in err_ranges):
            continue
        add(warnings, line, "duplikasi %d baris dengan baris %d (pertimbangkan Rule of Three)" % (size, first))

    # WARN: literal bisnis berulang (SSOT)
    counts = {}
    for m in LITERAL.finditer(with_strings):
        val = m.group(2).strip()
        if len(val) < 6 or val in COMMON_LITERALS or val.startswith(("http://", "https://")):
            continue
        counts.setdefault(val, []).append(line_of(with_strings, m.start()))
    for val, lines in sorted(counts.items(), key=lambda kv: -len(kv[1]))[:3]:
        if len(lines) >= 4:
            add(warnings, lines[0], "literal %r berulang %d kali (SSOT: angkat ke konstanta/token)" % (val[:40], len(lines)))

    # WARN: TODO/FIXME spekulatif tanpa tiket (YAGNI)
    for m in re.finditer(r"\b(?:TODO|FIXME|XXX)\b", original):
        line = original.splitlines()[line_of(original, m.start()) - 1]
        if re.search(r"(?:#[0-9]+|[A-Z][A-Z0-9]*-[0-9]+)", line):
            continue
        add(warnings, line_of(original, m.start()), "TODO/FIXME tanpa alasan & tiket (YAGNI: hapus atau catat keputusan)")

    # WARN: kompleksitas & jumlah parameter (KISS / ISP)
    for m in SIG.finditer(code):
        line = line_of(code, m.start())
        open_paren = code.find("(", m.end() - 1)
        depth, j = 0, open_paren
        while j < len(code):
            if code[j] == "(":
                depth += 1
            elif code[j] == ")":
                depth -= 1
                if depth == 0:
                    break
            j += 1
        params = arg_names(code[open_paren + 1:j])
        if len(params) > 5:
            add(warnings, line, "KISS: %d parameter (pertimbangkan struktur data yang jelas)" % len(params))
        flags = sum(1 for p in split_top(code[open_paren + 1:j]) if BOOLEAN_FLAG.fullmatch(p.strip()))
        if flags >= 3:
            add(warnings, line, "YAGNI: %d flag boolean di satu tanda tangan (kemungkinan > 1 tanggung jawab)" % flags)

    for line, length in check_function_length(code, ext):
        add(warnings, line, "KISS: fungsi ~%d baris (pertimbangkan memecah tanggung jawab)" % length)

    depth = 0
    for idx, raw in enumerate(code.splitlines(), 1):
        if ext == ".py":
            indent = len(raw) - len(raw.lstrip())
            if indent and raw.strip() and indent // 4 > 4:
                add(warnings, idx, "KISS: indentasi/bersarang > 4 level (pakai early return)")
                break
        else:
            depth += raw.count("{") - raw.count("}")
            if depth > 4:
                add(warnings, idx, "KISS: bersarang blok > 4 level (pakai early return)")
                break

    # WARN: state global tersembunyi
    for m in re.finditer(r"\b(?:globalThis|global|window)\.[A-Za-z_$][\w$]*\s*=", code):
        add(warnings, line_of(code, m.start()), "state global ditulis langsung (eksplisitkan lewat parameter/injeksi)")
    for m in re.finditer(r"^\s*global\s+[A-Za-z_]\w*\s*=", code, re.M):
        add(warnings, line_of(code, m.start()), "state global ditulis langsung (eksplisitkan lewat parameter/injeksi)")

    # WARN: dependensi mikro yang bisa diganti stdlib
    if os.path.basename(path) == "package.json":
        try:
            data = json.loads(original)
            deps = set(data.get("dependencies", {})) | set(data.get("devDependencies", {}))
            for dep in sorted(deps & STDLIB_MICRO_DEPS):
                add(warnings, 1, "stdlib-first: evaluasi API bawaan sebelum dependensi '%s'" % dep)
        except ValueError:
            add(warnings, 1, "package.json tidak valid")

    print("== %s ==" % path)
    for line, msg in sorted(warnings):
        print("WARN: baris %d: %s" % (line, msg))
    for line, msg in sorted(errors):
        print("ERROR: baris %d: %s" % (line, msg))
    if not errors and not warnings:
        print("OK: tidak ada temuan.")
    print("Ringkasan: %d error, %d warning" % (len(errors), len(warnings)))
    return 1 if errors else 0


def main():
    args = sys.argv[1:]
    if not args:
        print("Pemakaian: sh check-engineering-principles.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file kode yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
