#!/bin/sh
# Pengecekan statis AppSec read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-appsec.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".ts", ".tsx", ".js", ".jsx", ".go", ".py", ".yaml", ".yml", ".json", ".sql", ".sh"}
IGNORE_DIRS = {"node_modules", "dist", "build", "coverage"}
SECRET = re.compile(
    r"(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}"
    r"|xox[baprs]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----"
    r"|(?:api[_-]?key|secret|token|password|passwd)\s*[:=]\s*['\"][^'\"]{8,}['\"])",
    re.I,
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


def is_fixture_harness(path):
    # Source fixture sengaja memuat contoh rentan untuk uji regresi checker.
    return os.path.basename(path) == "test-checkers.sh"


def collect_files(paths):
    out = []
    for p in paths:
        if os.path.isfile(p):
            if os.path.splitext(p)[1].lower() in EXTS and not is_fixture_harness(p):
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in IGNORE_DIRS]
                for f in sorted(files):
                    if os.path.splitext(f)[1].lower() in EXTS and not is_fixture_harness(f):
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

    # ERROR: sink berbahaya & evaluasi dinamis
    for m in re.finditer(r"\.innerHTML\s*=|dangerouslySetInnerHTML|\binsertAdjacentHTML\s*\(", code):
        add(errors, line_of(code, m.start()), "sink HTML tanpa sanitasi (pakai textContent/DOMPurify)")
    for m in re.finditer(r"\beval\s*\(|\bnew\s+Function\s*\(", code):
        add(errors, line_of(code, m.start()), "eval()/new Function() dilarang (eksekusi kode dinamis)")

    # ERROR: kriptografi usang & sertifikat tidak diverifikasi
    for m in re.finditer(r"\bcreateHash\s*\(\s*['\"`](?:md5|sha1)['\"`]", original, re.I):
        add(errors, line_of(original, m.start()), "hash usang MD5/SHA1 (pakai SHA-256/HMAC/Argon2id)")
    for m in re.finditer(
        r"\bcrypto\.createCipher\w*\s*\(|\bdes\.New(?:Triple)?Cipher\s*\("
        r"|\b(?:DES|3DES|RC4)(?:-[A-Z0-9]+)?\b|\bAES-\d+-(?:ECB|CBC)\b",
        code,
    ):
        add(errors, line_of(code, m.start()), "algoritma/usaha enkripsi usang (pakai AES-GCM)")
    for m in re.finditer(r"\bInsecureSkipVerify\s*:\s*true\b", code):
        add(errors, line_of(code, m.start()), "InsecureSkipVerify: true menonaktifkan verifikasi TLS")
    for m in re.finditer(r"\bverify\s*=\s*False\b", code):
        line = line_of(code, m.start())
        ctx = "\n".join(lines[max(0, line - 2):min(len(lines), line + 1)])
        if re.search(r"\brequests\b", ctx):
            add(errors, line, "requests dengan verify=False menonaktifkan verifikasi TLS")

    # ERROR: injeksi perintah & SQL
    for m in re.finditer(r"\b(?:child_process\.)?(?:exec|execSync)\s*\([^;)]*(?:\$\{|\+|%s)", original):
        add(errors, line_of(original, m.start()), "exec/execSync dengan input dinamis (pakai execFile/spawn array)")
    for m in re.finditer(
        r"['\"`]\s*(?:SELECT|INSERT|UPDATE|DELETE)\b[^'\"`\n]*['\"`]\s*\+"
        r"|\+\s*['\"`]\s*(?:SELECT|INSERT|UPDATE|DELETE)\b",
        original,
        re.I,
    ):
        add(errors, line_of(original, m.start()), "konkatenasi SQL (pakai query berparameter)")

    # ERROR: kredensial literal / kunci privat
    for m in SECRET.finditer(original):
        add(errors, line_of(original, m.start()), "kemungkinan kredensial/rahasia tertanam (rotasi dulu bila terekspos)")

    # ERROR: CORS wildcard + credentials (bisa terpisah beberapa baris)
    cors_credentials_error_lines = set()
    for m in re.finditer(r"\bcors\s*\(", code):
        line = line_of(code, m.start())
        window = original[m.start():m.start() + 400]
        if re.search(r"origin\s*:\s*['\"`]\*['\"`]", window) and re.search(r"credentials\s*:\s*true\b", window):
            cors_credentials_error_lines.add(line)
            add(errors, line, "CORS wildcard bersama credentials: true (pakai allowlist origin)")
    ah_window = re.search(
        r"Access-Control-Allow-Origin['\"`]?\s*[,:]\s*['\"`]\*['\"`][^\n]*Access-Control-Allow-Credentials['\"`]?\s*[,:]\s*['\"`]?true",
        original,
        re.I,
    )
    if ah_window:
        add(errors, line_of(original, ah_window.start()), "CORS wildcard bersama credentials: true")

    # WARN: logging field sensitif
    for m in re.finditer(
        r"\bconsole\.(?:log|debug|info)\s*\([^;\n]*(?:password|passwd|token|secret|api[_-]?key|authorization|cookie|ssn|card|email)",
        original,
        re.I,
    ):
        add(warnings, line_of(original, m.start()), "console.log dengan field sensitif (redaksi & pakai logger aman)")

    # WARN: Math.random() untuk token/ID keamanan
    for m in re.finditer(r"\bMath\.random\s*\(", code):
        line = line_of(code, m.start())
        ctx = "\n".join(lines[max(0, line - 2):min(len(lines), line + 1)])
        if re.search(r"(?:token|secret|nonce|session|otp|api[_-]?key|uuid|csrf|key|id)\b", ctx, re.I):
            add(warnings, line, "Math.random() untuk token/ID keamanan (pakai crypto.randomBytes/randomUUID)")

    # WARN: HTTP plaintext untuk endpoint internal/produksi
    for m in re.finditer(r"http://[^\s'\"`<>)]+", original):
        line = line_of(original, m.start())
        raw_line = lines[line - 1]
        if re.search(r"localhost|127\.0\.0\.1|example\.(?:com|org)|w3\.org|xmlns|schema|#", raw_line, re.I):
            continue
        add(warnings, line, "http:// plaintext (pakai https:// / TLS 1.2+ untuk endpoint internal/produksi)")

    # WARN: CORS wildcard tanpa credentials
    for m in re.finditer(r"origin\s*:\s*['\"`]\*['\"`]|Access-Control-Allow-Origin['\"`]?\s*[,:]\s*['\"`]\*['\"`]", original, re.I):
        line = line_of(original, m.start())
        if line not in cors_credentials_error_lines:
            add(warnings, line, "CORS wildcard (batasi dengan allowlist origin)")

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
        print("Pemakaian: sh check-appsec.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file yang didukung untuk pemeriksaan AppSec.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
