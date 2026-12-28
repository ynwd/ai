#!/bin/sh
# Pengecekan statis CSS read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-css.sh path/ke/style.css [file2.css ...]
set -eu
exec python3 - "$@" <<'PY'
import re
import sys

LAYOUT_PROPS = re.compile(
    r"(transition|animation)\s*:[^;]*\b(width|height|top|left|right|bottom|margin|padding)\b",
    re.I,
)
PHYSICAL = re.compile(r"(?:^|[;{])\s*(margin-(?:left|right)|padding-(?:left|right))\s*:", re.I)
RULE = re.compile(r"([^{};]+)\{([^{}]*)\}", re.S)


def strip_comments(text):
    # Pertahankan jumlah baris agar nomor baris tetap akurat
    return re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)


def reduced_motion_lines(lines):
    # Tentukan per baris apakah berada di dalam blok @media (prefers-reduced-motion)
    stack, buf, result = [], "", []
    for line in lines:
        active = False
        for ch in line:
            if ch == "{":
                stack.append(buf.strip())
                buf = ""
            elif ch == "}":
                if stack:
                    stack.pop()
                buf = ""
            else:
                buf += ch
            if any("prefers-reduced-motion" in ctx for ctx in stack):
                active = True
        result.append(active)
    return result


def block_selector(lines, idx):
    # Cari selector terdekat sebelum baris idx
    depth = 0
    for i in range(idx, -1, -1):
        line = lines[i]
        depth += line.count("}") - line.count("{")
        if "{" in line and depth <= 0:
            before = line.rsplit("{", 1)[0]
            return before.strip()
    return ""


def check(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        raw = fh.read()
    text = strip_comments(raw)
    lines = text.splitlines()
    errors, warnings = [], []

    if text.count("{") != text.count("}"):
        errors.append("Kurung tidak seimbang: %d '{' vs %d '}'" % (text.count("{"), text.count("}")))

    if re.search(r"@import\b", text, re.I):
        errors.append("@import memblokir render; gunakan <link rel=\"stylesheet\"> di HTML")

    for pat in (r"expression\s*\(", r"javascript\s*:", r"url\(\s*['\"]?\s*data:text/html"):
        if re.search(pat, text, re.I):
            errors.append("Konstruksi berisiko terdeteksi: %s" % pat)

    has_focus_visible = bool(re.search(r":focus-visible\b", text))
    has_reduced_motion = bool(re.search(r"prefers-reduced-motion", text))
    has_dvh = bool(re.search(r"100(dvh|svh|lvh)\b", text))
    has_anim = bool(re.search(r"\b(animation|transition)\s*:", text, re.I))
    has_interactive = bool(re.search(r"\b(a|button|input|select|textarea|summary)\b[^{]*\{", text))

    physical_hits = []
    deep_hits = []
    reduced = reduced_motion_lines(lines)

    for i, line in enumerate(lines, 1):
        if "!important" in line and not reduced[i - 1]:
            errors.append("baris %d: !important di luar guard prefers-reduced-motion" % i)
        if re.search(r"outline\s*:\s*(none|0)\b", line, re.I):
            msg = "baris %d: outline dihapus" % i
            if has_focus_visible:
                warnings.append(msg + " (pastikan :focus-visible menggantikannya)")
            else:
                errors.append(msg + " tanpa :focus-visible pengganti")
        if re.search(r"\b(html|body)\b[^{]*\{[^}]*font-size\s*:\s*\d+px", line, re.I):
            errors.append("baris %d: font-size px pada html/body mengabaikan preferensi pengguna" % i)
        if re.search(r"\b(html|body)\b[^{]*\{[^}]*overflow\s*:\s*hidden", line, re.I):
            errors.append("baris %d: overflow: hidden pada html/body merusak scroll" % i)
        if "100vh" in line and not has_dvh:
            warnings.append("baris %d: 100vh tanpa fallback dvh/svh (toolbar mobile)" % i)
        if LAYOUT_PROPS.search(line):
            warnings.append("baris %d: transisi/animasi properti layout (prefer transform/opacity)" % i)
        m = re.search(r"z-index\s*:\s*(\d+)", line, re.I)
        if m and int(m.group(1)) > 100:
            warnings.append("baris %d: z-index %s tanpa token skala" % (i, m.group(1)))
        pm = PHYSICAL.search(line)
        if pm:
            physical_hits.append((i, pm.group(1)))

    for m in RULE.finditer(text):
        selector = m.group(1).strip().splitlines()[-1].strip()
        if selector.startswith("@"):
            continue
        parts = [p for p in re.split(r"\s*[>+~]\s*|\s+", selector) if p]
        if len(parts) > 4:
            deep_hits.append(text.count("\n", 0, m.end(1)) + 1)

    if physical_hits:
        first = ", ".join("baris %d (%s)" % h for h in physical_hits[:3])
        warnings.append("Properti fisik (%s) — pertimbangkan logical properties: %s" % (first, "margin-inline/padding-inline"))
    if deep_hits:
        warnings.append("Selector dengan kedalaman > 4 level pada baris: %s" % ", ".join(map(str, deep_hits[:5])))
    if has_anim and not has_reduced_motion:
        warnings.append("Ada animasi/transisi tanpa guard @media (prefers-reduced-motion: reduce)")
    if has_interactive and not has_focus_visible and not any("outline dihapus" in e for e in errors):
        warnings.append("Tidak ada gaya :focus-visible untuk elemen interaktif")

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
        print("Pemakaian: sh check-css.sh <file.css> [...]", file=sys.stderr)
        return 2
    status = 0
    for path in args:
        status |= check(path)
    return status


sys.exit(main())
PY
