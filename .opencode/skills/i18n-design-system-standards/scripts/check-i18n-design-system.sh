#!/bin/sh
# Pengecekan statis i18n & design system read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-i18n-design-system.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".tsx", ".jsx", ".ts", ".js", ".css", ".html", ".json"}
JSX_EXTS = {".tsx", ".jsx"}
COMPONENT_EXTS = {".tsx", ".jsx", ".ts", ".js"}
IGNORE_DIRS = {"node_modules", "dist", "build", "coverage"}
OUTLINE_RE = re.compile(r"outline\s*:\s*['\"]?(?:none|0)['\"]?(?=\s|;|,|}|$)", re.I)
FONTSIZE_RE = re.compile(r"\b(?:html|body)\b[^{}]*\{[^{}]*?\bfont-size\s*:\s*\d+(?:\.\d+)?px\b", re.I | re.S)
JSX_TEXT_RE = re.compile(r">\s*([^<>{}\n]*)\s*<\/?[A-Za-z]")
UI_ATTR_RE = re.compile(r"\b(?:placeholder|aria-label|title)\s*=\s*['\"]([^'\"]+)['\"]", re.I)
TAG_RE = re.compile(r"<(div|span)\b[^>]*>", re.I | re.S)
IMG_RE = re.compile(r"<img\b[^>]*>", re.I | re.S)
HEX_RE = re.compile(r"#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b")
TOKEN_RE = re.compile(r"--[\w-]*(?:color|bg|surface|foreground|fg|space|spacing|gap|padding|margin)[\w-]*\s*:", re.I)


def blank_comments(text):
    """Hapus komentar dengan spasi agar nomor baris tetap selaras; string dipertahankan."""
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
        if ch == "#" and (i == 0 or text[i - 1] == "\n"):
            while i < n and text[i] != "\n":
                out[i] = " "
                i += 1
            continue
        i += 1
    return "".join(out)


def mask_code(text):
    """Mask komentar & literal string dengan spasi (nomor baris tetap selaras)."""
    out = blank_comments(text)
    n, i = len(out), 0
    chars = list(out)
    while i < n:
        ch = chars[i]
        if ch in ("'", '"', "`"):
            q = ch
            chars[i] = " "
            i += 1
            while i < n and chars[i] != q:
                if chars[i] == "\\" and i + 1 < n:
                    chars[i] = chars[i + 1] = " "
                    i += 2
                    continue
                if chars[i] != "\n":
                    chars[i] = " "
                i += 1
            if i < n:
                chars[i] = " "
            i += 1
            continue
        i += 1
    return "".join(chars)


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
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in IGNORE_DIRS]
                for f in sorted(files):
                    if os.path.splitext(f)[1].lower() in EXTS:
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def is_human_text(value):
    """Bedakan teks UI dari kunci terjemahan atau ekspresi non-UI."""
    val = value.strip()
    if len(val) < 2 or not re.search(r"[A-Za-zÀ-ÿ]{2,}", val):
        return False
    if re.fullmatch(r"[\w.\-:]+", val) and ("_" in val or "." in val or val.lower().startswith("i18n")):
        return False  # kunci katalog / properti non-UI
    if "{" in val or "}" in val or "=" in val or "/" in val:
        return False
    if re.fullmatch(r"(?:true|false|null|undefined|none|block|flex|grid|auto)", val, re.I):
        return False
    return len(re.findall(r"[A-Za-zÀ-ÿ]", val)) >= 2


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        original = fh.read()
    stripped = blank_comments(original)
    code = mask_code(original)
    ext = os.path.splitext(path)[1].lower()
    errors, warnings, seen = [], [], set()

    def add(bucket, line, msg):
        key = ("error" if bucket is errors else "warning", line, msg)
        if key not in seen:
            seen.add(key)
            bucket.append("baris %d: %s" % (line, msg))

    has_focus_visible = bool(re.search(r":focus-visible\b|focus-visible\s*:", stripped))

    # ERROR: outline dihapus tanpa :focus-visible pengganti
    for m in OUTLINE_RE.finditer(stripped):
        line = line_of(stripped, m.start())
        msg = "outline dihapus tanpa :focus-visible pengganti (indikator fokus wajib terlihat)"
        if has_focus_visible:
            add(warnings, line, "outline dihapus (pastikan :focus-visible menggantikannya)")
        else:
            add(errors, line, msg)

    # ERROR: font-size px pada html/body
    for m in FONTSIZE_RE.finditer(stripped):
        offset = m.group(0).lower().find("font-size")
        line = line_of(stripped, m.start() + offset)
        add(errors, line, "font-size px pada html/body (pakai rem agar preferensi ukuran font pengguna berlaku)")

    if ext in JSX_EXTS:
        # ERROR: teks UI literal di JSX (tidak melalui t()/intl.formatMessage)
        for m in JSX_TEXT_RE.finditer(code):
            val = m.group(1).strip()
            if is_human_text(val):
                add(errors, line_of(code, m.start()), 'teks UI literal "%s" (ekstrak ke katalog: t("...")/intl.formatMessage)' % val[:40])

        # ERROR: atribut UI literal
        for m in UI_ATTR_RE.finditer(stripped):
            val = m.group(1).strip()
            if is_human_text(val):
                add(errors, line_of(stripped, m.start()), 'atribut UI literal "%s" (pakai t("...")/intl.formatMessage)' % val[:40])

        # ERROR: onClick pada div/span tanpa peran & aksesibilitas keyboard
        for m in TAG_RE.finditer(code):
            tag = m.group(0)
            if not re.search(r"\bonClick\s*=", tag):
                continue
            line = line_of(code, m.start())
            has_role = bool(re.search(r"\brole\s*=", tag, re.I))
            has_tabindex = bool(re.search(r"\btabindex\s*=", tag, re.I))
            has_name = bool(re.search(r"\baria-(?:label|labelledby)\s*=", tag, re.I))
            if not has_role or not has_tabindex or not has_name:
                add(errors, line, "onClick pada <%s> tanpa role/tabIndex/aria-label (pakai <button> atau lengkapi a11y)" % m.group(1).lower())

    # WARN: warna hex hardcoded di komponen (bukan token)
    if ext in COMPONENT_EXTS:
        for m in HEX_RE.finditer(stripped):
            line = line_of(stripped, m.start())
            ctx = stripped.splitlines()[line - 1]
            if re.search(r"var\(--|--[a-z-]+\s*:", ctx):
                continue
            add(warnings, line, "warna hex hardcoded di komponen (pakai design token / var(--...))")

    # WARN: !important berulang
    imp_lines = [line_of(stripped, m.start()) for m in re.finditer(r"!important\b", stripped, re.I)]
    if len(imp_lines) > 1:
        for line in sorted(set(imp_lines)):
            add(warnings, line, "!important berulang (%d kali di file ini; perbaiki melalui @layer/token)" % len(imp_lines))

    # WARN: <img> tanpa alt
    for m in IMG_RE.finditer(stripped):
        if not re.search(r"\balt\s*=", m.group(0), re.I):
            add(warnings, line_of(stripped, m.start()), "<img> tanpa alt (beri alt diterjemahkan atau alt=\"\" untuk dekoratif)")

    # WARN: :root tanpa token warna/spacing
    for m in re.finditer(r":root\b[^{]*\{([^{}]*)\}", stripped, re.I | re.S):
        if not TOKEN_RE.search(m.group(1)):
            add(warnings, line_of(stripped, m.start()), ":root tanpa token warna/spacing (definisikan var(--color-*)/var(--space-*))")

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
        print("Pemakaian: sh check-i18n-design-system.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file UI/konfigurasi yang ditemukan.", file=sys.stderr)
        return 2
    status = 0
    for p in files:
        status |= check(p)
    return status


sys.exit(main())
PY
