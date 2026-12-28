#!/bin/sh
# Pengecekan statis DevOps (Dockerfile & CI/CD YAML) read-only (butuh python3).
# Tidak mengubah file apa pun. Pemakaian: sh check-devops.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

YAML_EXTS = {".yml", ".yaml"}
SKIP_DIRS = {"node_modules", "dist", "build", "coverage"}


def is_container_file(name):
    return (
        name == "Dockerfile"
        or name.startswith("Dockerfile.")
        or name.lower().endswith(".dockerfile")
    )


def collect_files(paths):
    out = []
    for p in paths:
        if os.path.isfile(p):
            name = os.path.basename(p)
            if is_container_file(name) or os.path.splitext(name)[1].lower() in YAML_EXTS:
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in SKIP_DIRS]
                for f in sorted(files):
                    if is_container_file(f) or os.path.splitext(f)[1].lower() in YAML_EXTS:
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def has_dockerignore(path):
    d = os.path.dirname(os.path.abspath(path))
    while True:
        if os.path.isfile(os.path.join(d, ".dockerignore")):
            return True
        parent = os.path.dirname(d)
        if parent == d:
            return False
        d = parent


def add(bucket, seen, line, msg):
    key = (line, msg)
    if key not in seen:
        seen.add(key)
        bucket.append("baris %d: %s" % (line, msg))


def check_dockerfile(path, text, errors, warnings, seen_err, seen_warn):
    # FROM wajib pinned (tag spesifik atau digest), kecuali scratch
    for m in re.finditer(r"(?im)^\s*FROM\s+((?:--[^\s]+\s+)*)([^\s]+)", text):
        image = m.group(2)
        if image.lower() == "scratch":
            continue
        line = line_of(text, m.start())
        if re.search(r":latest(?:\s|$)", m.group(0), re.I):
            add(errors, seen_err, line, "FROM ...:latest (pin versi minor atau @sha256:<digest>)")
        elif not ("@sha256:" in image or re.search(r":[\w][\w.\-]*$", image)):
            add(errors, seen_err, line, "FROM tanpa tag/digest (pin versi atau @sha256:<digest>)")

    for pat, desc in (
        (r"(?im)^\s*USER\s+(?:root|0)(?:\s*:\s*\d+)?(?:\s|$)", "USER root/0 (jalankan proses sebagai pengguna non-root)"),
        (r"(?i)\bchmod\s+(?:-[\w]+\s+)*777\b", "chmod 777 (beri izin minimum, bukan world-writable)"),
        (r"(?i)\b(?:curl|wget)\b[^\n|]*\|\s*(?:sudo\s+)?(?:ba)?sh\b", "curl/wget | sh (unduh & verifikasi sebelum eksekusi)"),
        (r"--privileged\b", "--privileged di Dockerfile (langgar least privilege)"),
        (r"(?im)^\s*ADD\s+https?://", "ADD dari URL (pakai COPY dari artifact terverifikasi + checksum)"),
    ):
        for m in re.finditer(pat, text):
            add(errors, seen_err, line_of(text, m.start()), desc)

    # ARG/ENV dengan nama sensitif dan nilai literal
    for m in re.finditer(r"(?im)^\s*(?:ARG|ENV)\s+(.+)$", text):
        rest = m.group(1)
        for pm in re.finditer(
            r"(?:^|\s)([A-Za-z_][A-Za-z0-9_]*)\s*(?:=|\s)\s*(?:\"([^\"]*)\"|'([^']*)'|(\S*))",
            rest,
        ):
            name = pm.group(1)
            val = next((g for g in pm.groups()[1:] if g is not None), "")
            if not val:
                continue
            if re.search(r"PASSWORD|SECRET|TOKEN|API[_-]?KEY", name, re.I):
                if not re.search(r"\$|\{\{|vault:", val, re.I):
                    add(errors, seen_err, line_of(text, m.start()),
                        "ARG/ENV %s dengan nilai literal (pakai build secret / secret manager)" % name)

    # WARN: user non-root, healthcheck, apt cleanup, .dockerignore
    if not re.search(r"(?im)^\s*USER\s+(?!root\b|0(?:\s|:|$))\S+", text):
        add(warnings, seen_warn, 1, "tidak ada USER non-root di Dockerfile")
    if not re.search(r"(?im)^\s*HEALTHCHECK\b", text):
        add(warnings, seen_warn, 1, "tidak ada HEALTHCHECK di Dockerfile")
    for m in re.finditer(r"(?im)^\s*RUN\b.*$", text):
        line = m.group(0)
        if re.search(r"\bapt(?:-get)?\s+install\b", line):
            missing = []
            if "--no-install-recommends" not in line:
                missing.append("--no-install-recommends")
            if "rm -rf /var/lib/apt/lists" not in line:
                missing.append("cleanup /var/lib/apt/lists")
            if missing:
                add(warnings, seen_warn, line_of(text, m.start()),
                    "apt install tanpa " + " dan ".join(missing))
    for m in re.finditer(r"(?im)^\s*COPY\s+\.\s+\.(?:\s|$)", text):
        if not has_dockerignore(path):
            add(warnings, seen_warn, line_of(text, m.start()),
                "COPY . . tanpa .dockerignore (risiko membocorkan .git/.env ke build context)")


def check_yaml(text, errors, warnings, seen_err, seen_warn):
    has_prt = bool(re.search(r"(?im)^\s*pull_request_target\s*:", text))
    if has_prt:
        for m in re.finditer(r"actions/checkout@\S+", text):
            window = text[m.start():m.start() + 600]
            safe = (
                re.search(r"(?m)^\s*ref\s*:", window)
                or re.search(r"\bif\s*:", window)
                or re.search(r"github\.event\.pull_request\.(?:base|head\.sha)", window)
            )
            if not safe:
                add(errors, seen_err, line_of(text, m.start()),
                    "pull_request_target dengan actions/checkout tanpa ref/guard aman")

    for pat, desc in (
        (r"(?i)--privileged\s*:\s*true\b|\bprivileged\s*:\s*true\b", "privileged: true (langgar least privilege)"),
        (r"(?i)\b(?:curl|wget)\b[^\n|]*\|\s*(?:sudo\s+)?(?:ba)?sh\b", "curl/wget | sh (unduh & verifikasi sebelum eksekusi)"),
    ):
        for m in re.finditer(pat, text):
            add(errors, seen_err, line_of(text, m.start()), desc)

    for m in re.finditer(r"(?im)^\s*(?:password|passwd|token|secret|api[_-]?key)\s*:\s*(.+?)\s*$", text):
        val = m.group(1).strip().strip("\"'")
        if len(val) >= 8 and not re.search(r"\$\{|\$|!|secrets\.|vault:|/run/secrets", val):
            add(errors, seen_err, line_of(text, m.start()),
                "nilai literal pada field rahasia (pakai ${{ secrets.* }} / secret manager)")

    for m in re.finditer(r"(?im)^\s*(?:-\s*)?uses\s*:\s*[^@\s#]+@v\d+", text):
        add(warnings, seen_warn, line_of(text, m.start()),
            "action @v* belum di-pin ke SHA commit")
    for m in re.finditer(r"(?im)^\s*runs-on\s*:\s*['\"]?[^\n]*latest", text):
        add(warnings, seen_warn, line_of(text, m.start()),
            "runs-on latest (pin versi runner, mis. ubuntu-24.04)")


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        text = fh.read()
    errors, warnings, seen_err, seen_warn = [], [], set(), set()
    name = os.path.basename(path)
    if is_container_file(name):
        check_dockerfile(path, text, errors, warnings, seen_err, seen_warn)
    if os.path.splitext(name)[1].lower() in YAML_EXTS:
        check_yaml(text, errors, warnings, seen_err, seen_warn)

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
        print("Pemakaian: sh check-devops.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file Dockerfile/CI YAML yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
