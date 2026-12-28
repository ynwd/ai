# Performa & Keamanan HTML

## Performa Render

- Simpan CSS di `<head>` (`<link rel="stylesheet">`) agar render tanpa *flash of unstyled content*.
- Muat JS dengan `defer` agar eksekusi setelah parsing DOM dan berurutan:
  ```html
  <script src="/app.js" defer></script>
  ```
  Pakai `async` hanya untuk skrip independen (mis. analitik). Hindari `<script>` blocking di `<head>` tanpa `defer`/`async`.
- *Resource hints* secara selektif (jangan berlebihan):
  ```html
  <link rel="preconnect" href="https://cdn.example.com" crossorigin>
  <link rel="preload" as="image" href="/hero.webp" fetchpriority="high">
  ```
- Hindari `@import` CSS bertingkat dan font tanpa `font-display: swap`.

## Gambar & Media

```html
<img src="/hero-800.webp"
     srcset="/hero-400.webp 400w, /hero-800.webp 800w, /hero-1200.webp 1200w"
     sizes="(max-width: 600px) 100vw, 800px"
     width="800" height="450"
     alt="Tampilan dashboard penjualan bulan Desember"
     fetchpriority="high" decoding="async">
```

- Selalu cantumkan `width` dan `height` (atau `aspect-ratio` di CSS) untuk mencegah *layout shift* (CLS).
- `loading="lazy"` untuk gambar di bawah lipatan; **jangan** pada gambar LCP/above-the-fold, dan jangan pada gambar kecil yang segera terlihat.
- Pilih format modern (AVIF/WebP) dengan fallback bila perlu; kompres sesuai ukuran tampilan.
- Video: `preload="metadata"` atau `"none"`, `poster`, dan `playsinline` untuk mobile; hindari autoplay yang membebani bandwidth.

## Keamanan

| Risiko | Praktik aman |
| --- | --- |
| XSS | Escape semua data tak tepercaya; pakai `textContent` / template aman; **jangan** `innerHTML` dengan input user tanpa sanitasi (DOMPurify bila perlu) |
| Inline event handler | Hindari `onclick="..."` / `onerror="..."`; pasang event listener di JS (memudahkan CSP) |
| Tabnabbing | `<a href="https://..." target="_blank" rel="noopener noreferrer">` |
| CSP | Terapkan `Content-Security-Policy` lewat **HTTP header** (meta CSP keterbatasan: tidak mendukung `frame-ancestors`/reporting); hindari `'unsafe-inline'` bila memungkinkan |
| Sumber daya eksternal | Gunakan SRI (`integrity="sha384-..."` + `crossorigin="anonymous"`) untuk CDN statis |
| Iframe tak tepercaya | Batasi dengan `sandbox`, `referrerpolicy`, dan `allow` seminimal mungkin |
| Form & data sensitif | `method="post"` untuk data sensitif (jangan di query string), `autocomplete` tepat, `novalidate` hanya bila validasi kustom dijamin, dan CSRF token untuk state-changing request |
| Informasi bocor | Jangan menaruh token/kunci di markup, `data-*`, komentar HTML, atau `<meta>`; hindari `referrerpolicy="unsafe-url"` pada halaman sensitif |

Contoh tautan & iframe aman:
```html
<a href="https://docs.example.com" target="_blank" rel="noopener noreferrer">Dokumentasi</a>
<iframe src="https://player.example.com/embed/123" title="Video tutorial"
        loading="lazy" sandbox="allow-scripts allow-same-origin"></iframe>
```
Catatan: `allow-scripts allow-same-origin` bersamaan melemahkan sandbox bila konten berasal dari origin yang sama; sesuaikan dengan kebutuhan.

## Kebersihan Markup

- Hindari komentar HTML yang berisi data pribadi, token, atau catatan internal yang tidak perlu dipublikasikan.
- Jangan mengirim seluruh halaman/JSON besar di dalam atribut `data-*` bila bisa diambil lewat endpoint atau `<script type="application/json">` yang dikelola dengan aman.
- Pastikan `<html lang>`, `<meta charset>`, `<title>`, dan `<meta name="viewport">` hadir pada halaman penuh.
- Validasi akhir: `sh ../scripts/check-html.sh <file>` lalu validator independen bila tersedia di proyek.
