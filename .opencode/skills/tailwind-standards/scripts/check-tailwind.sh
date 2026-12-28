#!/bin/sh
# Pengecekan statis Tailwind read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-tailwind.sh <file/dir> [...]
set -eu
exec python3 - "$@" <<'PY'
import os
import re
import sys

EXTS = {".html", ".htm", ".js", ".jsx", ".mjs", ".ts", ".tsx", ".vue", ".svelte", ".css"}
CLASS_BLOCK = re.compile(r"\b(?:class|className)\s*=\s*\{?\s*(?:\"([^\"]*)\"|'([^']*)'|`([^`]*)`)", re.S)
DYNAMIC_UTILITY = re.compile(
    r"""['"`][^'"`\n]{0,120}\b(?:bg|text|border|p|px|py|pt|pb|ps|pe|m|mx|my|mt|mb|"""
    r"""w|h|size|gap|grid-cols|rounded|ring|outline|shadow|flex|basis|top|left|inset|z|fill|stroke)"""
    r"""-[A-Za-z0-9_.\[\]/:,-]*\$\{""",
)
ARBITRARY_COLOR = re.compile(r"\b(?:bg|text|border|ring|from|to|via)-\[#[0-9a-fA-F]{3,8}\]")
ARBITRARY_PX = re.compile(r"\b(?:p|px|py|m|mt|mb|gap|w|h|text)-\[\d+(?:\.\d+)?px\]")
IMPORTANT_MOD = re.compile(r"(?:^|\s)![\w-]+(?::[\w-]+)*(?:\[[^\]]+\])?")
FOCUS_RING = re.compile(r"(?:focus-visible|focus):(?:ring|outline)")
ANIM = re.compile(r"\b(?:animate-|transition(?:-|\b))")
DUPLICATE_GROUP = re.compile(r"\b(p|px|py|m|mx|my|w|h)-\S+")


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def apply_context_flags(text):
    """Tandai tiap posisi @apply apakah berada di @utility / @layer components."""
    # Pindai karakter demi karakter untuk menjaga urutan brace & prelude
    stack, buf, flags = [], "", {}
    for idx, ch in enumerate(text):
        if ch == "{":
            stack.append(buf.strip())
            buf = ""
        elif ch == "}":
            if stack:
                stack.pop()
            buf = ""
        else:
            buf += ch
        if ch == "@" and text.startswith("@apply", idx):
            allowed = any(
                ctx.startswith("@utility") or re.match(r"@layer\s+[^{]*\bcomponents\b", ctx)
                for ctx in stack
            )
            flags[idx] = allowed
    return flags


def collect_files(paths):
    out = []
    for p in paths:
        if os.path.isfile(p):
            if os.path.splitext(p)[1].lower() in EXTS:
                out.append(p)
        elif os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if not d.startswith(".") and d not in {"node_modules", "dist", "build"}]
                for f in sorted(files):
                    if os.path.splitext(f)[1].lower() in EXTS:
                        out.append(os.path.join(root, f))
    return sorted(set(out))


def check(path, all_text):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        text = fh.read()
    errors, warnings = [], []
    is_css = path.lower().endswith(".css")

    for m in DYNAMIC_UTILITY.finditer(text):
        errors.append("baris %d: nama kelas dibangun dinamis (%s) — compiler tidak mendeteksinya" % (
            line_of(text, m.start()), m.group(0)[:60].replace("\n", " ")))

    if is_css:
        for idx, allowed in apply_context_flags(text).items():
            if not allowed:
                errors.append("baris %d: @apply di luar @utility / @layer components" % line_of(text, idx))

    for m in CLASS_BLOCK.finditer(text):
        cls = next(g for g in m.groups() if g is not None)
        line = line_of(text, m.start())
        if re.search(r"\boutline-(?:none|0)\b", cls) and not FOCUS_RING.search(cls):
            errors.append("baris %d: outline-none/outline-0 tanpa focus-visible:* pengganti" % line)
        if IMPORTANT_MOD.search(cls):
            warnings.append("baris %d: modifier !important pada utility" % line)
        if ARBITRARY_COLOR.search(cls) or ARBITRARY_PX.search(cls):
            warnings.append("baris %d: arbitrary value berulang — pertimbangkan token @theme" % line)
        if re.search(r"\btransition-all\b", cls):
            warnings.append("baris %d: transition-all (pilih properti spesifik)" % line)
        if "hover:" in cls and "focus-visible:" not in cls and "focus:" not in cls:
            warnings.append("baris %d: hover: tanpa state fokus" % line)
        # Konflik hanya bila kelas dasar (tanpa prefix varian) identik atau
        # dua nilai berbeda dari grup yang sama tanpa varian
        base_tokens, plain_groups = {}, {}
        for tok in cls.split():
            if "${" in tok:
                continue
            base = re.sub(r"^(?:[a-z-]+:)+", "", tok)
            base_tokens[base] = base_tokens.get(base, 0) + 1
            if ":" not in tok and "!" not in tok:
                gm = DUPLICATE_GROUP.match(base)
                if gm:
                    plain_groups.setdefault(gm.group(1), set()).add(base)
        dup = [k for k, v in base_tokens.items() if v > 1]
        dup += [", ".join(sorted(v)) for v in plain_groups.values() if len(v) > 1]
        if dup:
            warnings.append("baris %d: utility konflik/duplikat dalam satu elemen: %s" % (line, "; ".join(dup)))
        if "${" in cls:
            warnings.append("baris %d: kelas mengandung interpolasi; pastikan semua nama kelas literal" % line)

    if ANIM.search(text) and "motion-reduce:" not in text and "prefers-reduced-motion" not in all_text:
        warnings.append("Ada animasi/transisi tanpa motion-reduce: atau guard prefers-reduced-motion")
    if "dark:" in text and "@custom-variant dark" not in all_text and "darkMode" not in all_text:
        warnings.append("Menggunakan dark: tanpa konfigurasi dark variant (@custom-variant dark / darkMode)")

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
        print("Pemakaian: sh check-tailwind.sh <file/dir> [...]", file=sys.stderr)
        return 2
    files = collect_files(args)
    if not files:
        print("Tidak ada file dengan ekstensi yang didukung.", file=sys.stderr)
        return 2
    all_text = "\n".join(open(p, "r", encoding="utf-8", errors="replace").read() for p in files)
    status = 0
    for p in files:
        status |= check(p, all_text)
    return status


sys.exit(main())
PY
