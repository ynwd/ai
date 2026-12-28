---
name: html-standards
description: Standar penulisan HTML5 yang semantik, aksesibel, aman, dan performant — struktur dokumen, heading, formulir, media, ARIA, serta pengecekan statis. Gunakan saat membuat atau mereview file .html, template, komponen markup, atau memperbaiki validitas dan aksesibilitas HTML.
---

# HTML Standards & Best Practices

Standar berbasis WHATWG HTML Living Standard dan WCAG 2.2 AA. Berlaku untuk halaman penuh maupun fragmen markup (template/komponen).

## Prinsip Inti

1. **Semantik sebelum visual.** Pilih elemen berdasarkan *makna*, bukan tampilan. Gunakan `<header>`, `<nav>`, `<main>`, `<section>`, `<article>`, `<aside>`, `<footer>`, `<button>`, `<a>` sebelum memakai `<div>`/`<span>`.
2. **Aksesibilitas adalah bawaan, bukan tambahan.** Setiap interaksi bisa dijangkau keyboard, setiap elemen punya nama yang dapat dibaca pembaca layar, dan kontras/ukuran target memenuhi WCAG 2.2 AA.
3. **Gunakan elemen native lebih dulu.** `<button>`, `<dialog>`, `<details>`, `<input type="date">`, `<select>` sudah membawa perilaku keyboard dan ARIA yang benar; jangan membangun ulang dengan `div` + ARIA kecuali benar-benar diperlukan.
4. **Progressive enhancement.** Konten dan fungsi inti tetap bekerja tanpa JavaScript/CSS; JS hanya menambah pengalaman.
5. **Aman secara default.** Escape/validasi input sebelum dimasukkan ke DOM, hindari inline event handler, dan sertakan atribut keamanan pada tautan eksternal serta iframe.
6. **Ringan & cepat.** Markup rapi, gambar berukuran tepat dengan dimensi eksplisit, skrip tidak memblokir render.

## Workflow Standar

### 1. Inspeksi dulu
Baca file/template yang ada, kerangka CSS/JS yang dipakai, dan konvensi proyek. Jangan menimpa markup atau atribut yang sudah ada tanpa memahami tujuannya.

### 2. Tentukan jenis markup
- **Halaman penuh**: wajib `<!DOCTYPE html>`, `<html lang="...">`, `<meta charset="utf-8">`, `<meta name="viewport">`, `<title>`, tepat satu `<main>`, dan satu `<h1>`.
- **Fragmen/template**: fokus pada elemen semantik, label, alt, ID unik, dan atribut keamanan; tidak perlu doctype/head.

### 3. Susun struktur & semantik
- Satu `<h1>` yang menjelaskan halaman; urutkan heading berurutan (`h1` → `h2` → `h3`) tanpa melompati level.
- Satu `<main>` per halaman; landmark unik (`<nav aria-label="...">` bila ada lebih dari satu).
- Daftar pakai `<ul>/<ol>/<dl>`, tabel pakai `<caption>` + `<th scope="col|row">`, kutipan pakai `<blockquote>` + `<cite>`, tanggal pakai `<time datetime="...">`.

Detail: `references/semantics-and-structure.md`.

### 4. Pastikan aksesibilitas
- Sertakan skip link pertama di `<body>` bila ada navigasi sebelum `<main>`.
- Setiap `<img>` punya `alt` (atau `alt=""` bila murni dekoratif); ikon ber-`svg` beri `aria-hidden="true"` bila dekoratif atau `<title>`/`aria-label` bila bermakna.
- Setiap input punya `<label for>` yang terasosiasi (atau dibungkus `<label>`); pesan error terhubung via `aria-describedby` + `aria-invalid="true"`.
- Nama accessible untuk `<a>`/`<button>` harus jelas keluar dari konteks ("Simpan perubahan", bukan "Klik di sini").
- Fokus terlihat (`:focus-visible`), target ≥ 24×24 CSS px, hormati `prefers-reduced-motion`.

Detail: `references/accessibility.md`.

### 5. Terapkan performa & keamanan
- Gambar: `srcset`/`sizes`, `width`/`height`, `loading="lazy"` (kecuali LCP/above-the-fold), `decoding="async"`.
- Skrip eksternal memakai `defer` (atau `async` bila independen); hindari render-blocking yang tidak perlu.
- Tautan `target="_blank"` wajib `rel="noopener noreferrer"`; iframe beri `sandbox` bila memungkinkan.
- Jangan pernah menyisipkan HTML dari input pengguna tanpa sanitasi; pakai `textContent` untuk teks.

Detail: `references/performance-security.md`.

### 6. Verifikasi
```sh
sh .opencode/skills/html-standards/scripts/check-html.sh path/ke/halaman.html
```
Skrip read-only ini memeriksa struktur dokumen, heading, alt, label, ID duplikat, atribut inline, dan elemen deprecated. Untuk fragmen gunakan `--fragment`. Setelah itu, bila tersedia, jalankan validator HTML/linter proyek (mis. `npx html-validate <file>`) dan cek keyboard + pembaca layar untuk perubahan interaktif.

### 7. Laporkan hasil
Ringkas temuan yang diperbaiki, temuan yang masih tertunda, dan hasil verifikasi (termasuk bila ada error yang belum bisa diperbaiki karena menyangkut desain/produk).

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Navigasi ke halaman lain | `<a href="...">` |
| Aksi di halaman yang sama (submit, buka modal, toggle) | `<button type="button\|submit">` |
| Membuka/collapse konten tanpa JS | `<details><summary>` |
| Dialog/modal | `<dialog>` + `showModal()` |
| Gambar informatif / dekoratif | `<img alt="...">` / `<img alt="">` |
| Label input | `<label for="id">` (atau bungkus input) |
| Teks penting / penekanan makna | `<strong>` / `<em>` |
| Pemisah visual murni | `<hr>` atau CSS, bukan `<div>` kosong |
| Input tanggal/warna/email | `<input type="date\|color\|email">` + fallback bila perlu |

## Larangan Keras

- `div`/`span` sebagai tombol, tautan, atau landmark tanpa peran & perilaku keyboard yang benar.
- `<img>` tanpa atribut `alt`, atau `alt` yang mengulang nama file / menggambarkan "gambar dari…".
- `placeholder` sebagai pengganti `<label>`.
- `<a href="#">` atau `onclick="..."` untuk aksi; `javascript:` pada `href`.
- `target="_blank"` tanpa `rel="noopener noreferrer"`.
- Melewati level heading (`h1` → `h3`) atau memakai `<h1>` hanya untuk ukuran font.
- `id` duplikat, `tabindex` positif, `autofocus` tanpa alasan kuat, `<meta http-equiv="refresh">`.
- Elemen usang: `<font>`, `<center>`, `<big>`, `<strike>`, `<marquee>`, `<frame>`, `<frameset>`, `<table>` untuk layout.
- Menyuntikkan string tak tepercaya ke `innerHTML` / `document.write` tanpa sanitasi.

## Referensi

- `references/semantics-and-structure.md` — elemen semantik, landmark, heading, `<head>`, tabel & daftar.
- `references/accessibility.md` — WCAG 2.2 AA, keyboard, alt, formulir, ARIA, kontras & motion.
- `references/performance-security.md` — gambar, resource hints, skrip, CSP, tautan/iframe, sanitasi.
- `scripts/check-html.sh` — pengecekan statis read-only (butuh `python3`).
