# Semantik & Struktur Dokumen

## Kerangka Minimal Halaman Penuh

```html
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Judul Halaman — Nama Situs</title>
  <meta name="description" content="Ringkasan halaman yang unik dan informatif.">
</head>
<body>
  <a class="skip-link" href="#konten">Lewati ke konten utama</a>
  <header>
    <nav aria-label="Navigasi utama">...</nav>
  </header>
  <main id="konten">
    <h1>Judul Utama Halaman</h1>
    ...
  </main>
  <footer>...</footer>
</body>
</html>
```

- `<!DOCTYPE html>` mencegah *quirks mode*; selalu gunakan huruf kecil.
- `lang` pada `<html>` wajib (BCP 47, mis. `id`, `en`, `id-ID`) agar pembaca layar memilih pelafalan yang benar; gunakan `lang="..."` pada fragmen bahasa lain.
- `<meta charset="utf-8">` harus muncul di awal `<head>`.
- `<title>` unik per halaman, deskriptif, ~50–60 karakter, judul spesifik di depan nama situs.
- `viewport` tanpa `user-scalable=no` atau `maximum-scale=1` (menghalangi zoom).

## Landmark & Pemilihan Elemen

| Elemen | Makna / Pemakaian |
| --- | --- |
| `<header>` | Pengantar halaman atau bagian (`<article>`/`<section>`) |
| `<nav>` | Kumpulan tautan navigasi; beri `aria-label` bila lebih dari satu |
| `<main>` | Konten utama **tepat satu** per halaman; tidak di dalam `<header>`, `<nav>`, `<aside>`, `<footer>` |
| `<section>` | Pengelompokan bertema, biasanya dengan heading |
| `<article>` | Konten mandiri yang masuk akal didistribusikan sendiri (post, kartu berita, komentar) |
| `<aside>` | Konten pelengkap/samping (sidebar, related links) |
| `<footer>` | Informasi penutup halaman atau bagian |
| `<div>` / `<span>` | **Hanya** bila tidak ada elemen semantik yang cocok dan untuk keperluan styling/layout |

## Heading

- Tepat satu `<h1>` yang merangkum tujuan halaman (bukan sekadar logo/nama situs di semua halaman).
- Urut tanpa loncat: `h1` → `h2` → `h3`. Kembali ke `h2` untuk subbagian baru, jangan memilih level berdasarkan ukuran font — atur ukuran lewat CSS.
- Setiap `<section>`/`<article>` yang signifikan sebaiknya memiliki heading.

## Teks, Daftar & Tabel

- Penekanan makna: `<strong>` (penting), `<em>` (tekanan), `<mark>` (highlight relevan), `<abbr title="...">`, `<cite>`, `<q>`, `<code>`, `<pre>`, `<kbd>`, `<samp>`, `<var>`.
- Daftar: `<ul>` (tak berurutan), `<ol>` (berurutan), `<dl>` + `<dt>`/`<dd>` (pasangan istilah–definisi). Jangan memakai `<br>` atau `•` untuk membuat daftar.
- Tabel data:
  ```html
  <table>
    <caption>Ringkasan tagihan per bulan</caption>
    <thead>
      <tr><th scope="col">Bulan</th><th scope="col">Jumlah</th></tr>
    </thead>
    <tbody>
      <tr><th scope="row">Januari</th><td>Rp 250.000</td></tr>
    </tbody>
  </table>
  ```
  Tabel **hanya** untuk data tabular, bukan layout.
- Tanggal/waktu mesin: `<time datetime="2026-12-28">28 Desember 2026</time>`.
- Alamat kontak: `<address>` (bukan alamat pos sembarangan).

## ID, Nama & Atribut

- `id` unik dalam satu dokumen, gunakan kebab-case yang stabil (`id="email"`), jangan bergantung pada ID yang di-generate acak bila dipakai `for`/`aria-describedby`.
- Atribut boolean cukup ditulis nama attributesnya (`disabled`, `required`, `hidden`); hindari `disabled="false"` (tetap aktif karena keberadaan atributnya).
- `<a href>` untuk tujuan navigasi; `<button>` untuk aksi. Jangan memakai `<a>` tanpa `href` sebagai tombol (tidak fokus via keyboard).
- Hindari `<b>`/`<i>` bila maknanya `<strong>`/`<em>`; keduanya boleh untuk styling murni bila memang tidak membawa makna tambahan.

## Hindari

- `<div class="header">` menggantikan `<header>`, `<span onclick>` menggantikan `<button>`.
- `<font>`, `<center>`, `<big>`, `<strike>`, `<tt>`, `<marquee>`, `<blink>`, `<frameset>`, `<frame>`, `<applet>`.
- `<br>` beruntun atau `&nbsp;` untuk mengatur spasi/layout — itu tugas CSS.
- Mengabaikan `<head>` pada halaman penuh (charset, viewport, title).
