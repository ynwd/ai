#!/bin/sh
# Pengecekan statis HTML read-only (butuh python3). Tidak mengubah file apa pun.
# Pemakaian: sh check-html.sh [--fragment] path/ke/file.html [file2.html ...]
set -eu
exec python3 - "$@" <<'PY'
import re
import sys
from collections import Counter
from html.parser import HTMLParser

VOID = {
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
    "meta", "param", "source", "track", "wbr",
}
DEPRECATED = {
    "acronym", "applet", "basefont", "big", "blink", "center", "dir",
    "font", "frame", "frameset", "marquee", "strike", "tt",
}
LABELABLE = {"input", "select", "textarea", "meter", "progress", "output"}
NON_LABEL_INPUT_TYPES = {"hidden", "button", "submit", "reset", "image"}
INTERACTIVE_NAMED = {"a", "button"}


class Checker(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.errors = []
        self.warnings = []
        self.ids = Counter()
        self.label_fors = set()
        self.aria_refs = set()
        self.controls = []
        self.headings = []
        self.name_stack = []
        self.stack = []
        self.label_depth = 0
        self.doctype = False
        self.html_lang = False
        self.charset = False
        self.viewport = False
        self.title_text = ""
        self.in_title = False
        self.h1_count = 0
        self.last_heading = 0

    def err(self, msg):
        self.errors.append(msg)

    def warn(self, msg):
        self.warnings.append(msg)

    def handle_decl(self, decl):
        if decl.lower().startswith("doctype html"):
            self.doctype = True
        else:
            self.warn("DOCTYPE selain 'html' terdeteksi: %s" % decl.strip())

    def handle_starttag(self, tag, attrs):
        self._start(tag, attrs, False)

    def handle_startendtag(self, tag, attrs):
        self._start(tag, attrs, True)

    def _start(self, tag, attrs, self_closing):
        a = dict(attrs)
        pos = self.getpos()

        if tag in DEPRECATED:
            self.err("baris %d: elemen usang <%s>" % (pos[0], tag))

        if "id" in a and a["id"]:
            self.ids[a["id"]] += 1

        for attr in a:
            if attr.lower().startswith("on"):
                self.err("baris %d: atribut event inline '%s' pada <%s>" % (pos[0], attr, tag))
        if "tabindex" in a:
            try:
                if int(a["tabindex"]) > 0:
                    self.warn("baris %d: tabindex positif pada <%s> mengganggu urutan fokus" % (pos[0], tag))
            except ValueError:
                self.warn("baris %d: nilai tabindex tidak valid: %s" % (pos[0], a["tabindex"]))
        if "autofocus" in a:
            self.warn("baris %d: autofocus pada <%s> (umumnya mengganggu pembaca layar)" % (pos[0], tag))

        if tag == "html":
            self.html_lang = bool(a.get("lang"))
        elif tag == "meta":
            if a.get("charset", "").lower() == "utf-8":
                self.charset = True
            if "http-equiv" in a and a["http-equiv"].lower() == "refresh":
                self.err("baris %d: <meta http-equiv=\"refresh\"> dilarang (ganggu aksesibilitas)" % pos[0])
            if a.get("name", "").lower() == "viewport":
                self.viewport = True
                content = a.get("content", "").lower()
                if "user-scalable=no" in content or "maximum-scale=1" in content:
                    self.err("baris %d: viewport memblokir zoom pengguna" % pos[0])
        elif tag == "title":
            self.in_title = True
        elif tag == "label" and a.get("for"):
            self.label_fors.add(a["for"])
        elif tag in {"h1", "h2", "h3", "h4", "h5", "h6"}:
            level = int(tag[1])
            self.headings.append(level)
            if level == 1:
                self.h1_count += 1
            if self.last_heading and level > self.last_heading + 1:
                self.warn("baris %d: heading melompati level h%d -> h%d" % (pos[0], self.last_heading, level))
            self.last_heading = level
        elif tag == "img":
            if "alt" not in a:
                self.err("baris %d: <img> tanpa atribut alt" % pos[0])
            if "width" not in a or "height" not in a:
                self.warn("baris %d: <img> tanpa width/height (risiko layout shift)" % pos[0])
            if not a.get("src"):
                self.warn("baris %d: <img> tanpa src" % pos[0])
        elif tag == "iframe" and not a.get("title"):
            self.err("baris %d: <iframe> tanpa atribut title" % pos[0])
        elif tag == "script" and a.get("src") and not ("defer" in a or "async" in a):
            self.warn("baris %d: <script src> tanpa defer/async memblokir parsing" % pos[0])
        elif tag == "a":
            if "href" not in a:
                self.err("baris %d: <a> tanpa href (bukan tautan, tidak fokus keyboard)" % pos[0])
            else:
                href = a["href"].strip().lower()
                if href.startswith("javascript:"):
                    self.err("baris %d: href=\"javascript:\" tidak aman" % pos[0])
                elif href in {"#", ""}:
                    self.warn("baris %d: href placeholder '%s'" % (pos[0], a["href"]))
            if a.get("target", "").lower() == "_blank":
                rel = a.get("rel", "").lower().split()
                if "noopener" not in rel:
                    self.err("baris %d: target=\"_blank\" tanpa rel=\"noopener\"" % pos[0])
                if "noreferrer" not in rel:
                    self.warn("baris %d: target=\"_blank\" tanpa noreferrer" % pos[0])
        elif tag in LABELABLE:
            is_hidden_input = tag == "input" and a.get("type", "text").lower() in NON_LABEL_INPUT_TYPES
            if not is_hidden_input:
                self.controls.append({
                    "tag": tag, "line": pos[0], "id": a.get("id", ""),
                    "own_name": bool(a.get("aria-label") or a.get("aria-labelledby")),
                    "wrapped": self.label_depth > 0,
                })

        for ref in (a.get("aria-labelledby") or "").split():
            self.aria_refs.add(ref)
        for ref in (a.get("aria-describedby") or "").split():
            self.aria_refs.add(ref)

        if tag in INTERACTIVE_NAMED:
            self.name_stack.append({
                "tag": tag, "line": pos[0], "named": bool(a.get("aria-label") or a.get("aria-labelledby") or a.get("title")),
                "text": "",
            })

        if tag == "label":
            self.label_depth += 1
        if not self_closing and tag not in VOID:
            self.stack.append(tag)

    def handle_data(self, data):
        if self.in_title:
            self.title_text += data
        text = data.strip()
        if not text:
            return
        for entry in self.name_stack:
            entry["text"] += " " + text

    def handle_endtag(self, tag):
        if tag == "title":
            self.in_title = False
        if tag == "label":
            self.label_depth = max(0, self.label_depth - 1)
        if tag in INTERACTIVE_NAMED:
            for i in range(len(self.name_stack) - 1, -1, -1):
                if self.name_stack[i]["tag"] == tag:
                    entry = self.name_stack.pop(i)
                    if not entry["named"] and not entry["text"].strip():
                        self.err("baris %d: <%s> tanpa nama accessible (teks/aria-label)" % (entry["line"], tag))
                    break
        if tag in self.stack:
            while self.stack:
                if self.stack.pop() == tag:
                    break


def check(path, force_fragment):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        source = fh.read()
    c = Checker()
    c.feed(source)
    c.close()

    fragment = force_fragment or (not c.doctype and "<html" not in source.lower())
    if not fragment:
        if not c.doctype:
            c.err("hilang <!DOCTYPE html>")
        if not c.html_lang:
            c.err("<html> tanpa atribut lang")
        if not c.charset:
            c.err("hilang <meta charset=\"utf-8\">")
        if not c.viewport:
            c.err("hilang <meta name=\"viewport\">")
        if not c.title_text.strip():
            c.err("hilang atau kosong <title>")
        if c.h1_count == 0:
            c.err("tidak ada <h1> pada halaman")
        elif c.h1_count > 1:
            c.warn("ada %d elemen <h1>; disarankan tepat satu" % c.h1_count)

    for ident, count in c.ids.items():
        if count > 1:
            c.err("id duplikat: '%s' (%d kali)" % (ident, count))
    for ref in c.aria_refs:
        if ref not in c.ids:
            c.err("referensi aria-labelledby/aria-describedby ke id yang tidak ada: '%s'" % ref)
    for ctrl in c.controls:
        labeled = (
            ctrl["wrapped"]
            or ctrl["own_name"]
            or (ctrl["id"] and ctrl["id"] in c.label_fors)
            or (ctrl["id"] and ctrl["id"] in c.aria_refs)
        )
        if not labeled:
            c.err("baris %d: <%s> tanpa label yang terasosiasi" % (ctrl["line"], ctrl["tag"]))

    mode = "fragmen" if fragment else "dokumen penuh"
    print("== %s (%s) ==" % (path, mode))
    for w in c.warnings:
        print("WARN: %s" % w)
    for e in c.errors:
        print("ERROR: %s" % e)
    if not c.errors and not c.warnings:
        print("OK: tidak ada temuan.")
    print("Ringkasan: %d error, %d warning" % (len(c.errors), len(c.warnings)))
    return 1 if c.errors else 0


def main():
    args = sys.argv[1:]
    if not args:
        print("Pemakaian: sh check-html.sh [--fragment] <file.html> [...]", file=sys.stderr)
        return 2
    force_fragment = False
    if args[0] == "--fragment":
        force_fragment = True
        args = args[1:]
    if not args:
        print("Pemakaian: sh check-html.sh [--fragment] <file.html> [...]", file=sys.stderr)
        return 2
    status = 0
    for path in args:
        status |= check(path, force_fragment)
    return status


sys.exit(main())
PY
