---
name: css-standards
description: Standar penulisan CSS modern yang terstruktur, aksesibel, responsif, dan performant — design token, cascade layer, layout Grid/Flexbox, container query, fokus & reduced motion, serta pengecekan statis. Gunakan saat membuat atau mereview stylesheet, komponen UI, tema, atau memperbaiki layout/responsivitas.
---

# CSS Standards & Best Practices

Standar untuk CSS modern (CSS Cascade 5/6, Grid, Flexbox, Container Queries, Custom Properties) dengan fokus pada maintainability, aksesibilitas, dan performa.

## Prinsip Inti

1. **Satu sumber kebenaran untuk desain.** Warna, tipografi, spasi, radius, dan elevasi didefinisikan sebagai *design token* lewat CSS custom properties; hindari nilai sihir yang diulang-ulang.
2. **Kendalikan cascade, bukan spesifitas.** Gunakan `@layer` (`reset`, `tokens`, `base`, `components`, `utilities`, `overrides`) agar urutan prioritas eksplisit dan tidak perlu `!important`.
3. **Mobile-first & konten yang menentukan ukuran.** Mulai dari layout sempit, tambah `@media (min-width: ...)`; gunakan `min()`, `max()`, `clamp()`, dan container query bila komponen bergantung pada lebar wadah, bukan viewport.
4. **Aksesibilitas bawaan.** Fokus selalu terlihat (`:focus-visible`), kontras memenuhi WCAG, animasi menghormati `prefers-reduced-motion`, dan teks tetap terbaca pada zoom 200% / lebar 320 px.
5. **Layout modern, CSS untuk presentasi.** Grid/Flexbox untuk layout; hindari float/table untuk posisi, `position: absolute` berlebihan, dan `overflow: hidden` pada `<body>`.
6. **Animasi yang murah.** Pasang animasi/transisi terutama pada `transform` dan `opacity` (compositor), hindari transisi properti yang memicu reflow.
7. **Property logis.** Pakai `margin-inline`, `padding-block`, `inset-inline-start`, `border-inline-end` agar mudah mendukung RTL/LTR.

## Workflow Standar

### 1. Inspeksi dulu
Baca stylesheet yang ada, token/tema yang dipakai, framework (bila ada), dan konvensi penamaan proyek. Jangan menimpa variabel atau layer yang sudah ada tanpa memahami konsumennya.

### 2. Rancang token & layer
```css
@layer reset, tokens, base, components, utilities;

@layer tokens {
  :root {
    --color-bg: #fff;
    --color-text: #1a1a1a;
    --color-accent: #0b5fff;
    --space-2: 0.5rem;
    --space-4: 1rem;
    --radius-md: 0.5rem;
    --focus-ring: 2px solid var(--color-accent);
  }
}
```
Nama token deskriptif berdasarkan *peran* (`--color-text`, `--surface-raised`) atau skala (`--space-4`), bukan nilai mentah (`--blue-500` boleh untuk palet, tapi komponen sebaiknya memakai token peran). Detail: `references/architecture-and-tokens.md`.

### 3. Bangun layout dengan Grid/Flexbox
- Grid untuk layout dua dimensi (halaman, kartu, galeri); Flexbox untuk satu dimensi (toolbar, nav, alignment).
- Gunakan `gap` daripada margin pada child; `min-width: 0` pada flex/grid item yang berisi teks panjang agar tidak meluber.
- Hindari `height: 100vh` (masalah mobile browser chrome); pakai `100dvh` dengan fallback `100vh` atau `min-height: 100svh`.
- Detail: `references/layout-and-responsive.md`.

### 4. Pastikan aksesibilitas
```css
:where(a, button, input, select, textarea, [tabindex]):focus-visible {
  outline: var(--focus-ring);
  outline-offset: 2px;
}

@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after {
    animation-duration: 0.01ms !important;
    transition-duration: 0.01ms !important;
    scroll-behavior: auto !important;
  }
}
```
- Jangan `outline: none` tanpa pengganti indikator fokus yang kontras.
- Kontras teks ≥ 4.5:1 (teks besar/UI ≥ 3:1); jangan mengandalkan warna saja untuk status.
- Uji `forced-colors: active` (Windows High Contrast) bila memakai warna kustom untuk border/ikon penting.
- Detail: `references/accessibility-and-performance.md`.

### 5. Verifikasi
```sh
sh .opencode/skills/css-standards/scripts/check-css.sh path/ke/style.css
```
Skrip read-only mendeteksi `!important`, `@import`, `outline: none`, transisi properti layout, resolved physical property, dan kelengkapan guard aksesibilitas. Lanjutkan dengan pengecekan visual di devtools (responsive/zoom), validator CSS bila tersedia, dan uji keyboard.

### 6. Laporkan hasil
Ringkas perubahan (token/layer/layout yang ditambah), temuan yang diperbaiki, dan batasan yang masih perlu keputusan desain atau pengujian browser.

## Keputusan Cepat

| Kebutuhan | Pendekatan |
| --- | --- |
| Warna/spasi berulang | Token CSS custom property di `@layer tokens` |
| Override style pihak ketiga | `@layer overrides` atau spesifitas yang tepat, **bukan** `!important` |
| Layout 2 dimensi | `display: grid` + `gap` + `minmax()` / `auto-fit` |
| Baris tombol / nav 1 dimensi | `display: flex` + `gap` |
| Komponen responsif terhadap wadah | `@container` + `container-type: inline-size` |
| Ukuran teks adaptif | `clamp(1rem, 0.9rem + 0.5vw, 1.25rem)` + `rem` |
| Jarak antar elemen | `gap`, atau token `--space-*` |
| Margin kiri/kanan yang mengikuti arah baca | `margin-inline-start` / `margin-inline-end` |
| Sembunyikan elemen dari visual tapi tetap dibaca SR | `clip-path: inset(50%)` pola *visually-hidden*, **bukan** `display: none` |
| Sembunyikan dari semua (visual + SR) | `hidden` / `display: none` |

## Larangan Keras

- `!important` di stylesheet reguler (kecuali utilitas yang memang dirancang untuk override atau guard `prefers-reduced-motion`).
- `@import` di CSS (memblokir render); gunakan `<link rel="stylesheet">` di HTML.
- `outline: none` / `outline: 0` tanpa indikator `:focus-visible` pengganti.
- `position` / `width` / `height` / `margin` / `padding` ditransisikan pada elemen banyak (memicu layout & paint; gunakan `transform`/`opacity`).
- `height: 100vh` tanpa alternatif `dvh`/`svh` untuk halaman penuh di mobile.
- `overflow: hidden` pada `html`/`body` (memecah scroll & akses keyboard).
- `font-size` dalam `px` pada `html`/`body` (menghapus preferensi ukuran font pengguna).
- Selector terlalu dalam (`> 4` level) atau ID selector untuk styling umum; angka `z-index` acak tanpa skala token.
- `expression()`, `javascript:`, atau `url()` dengan input pengguna tak tepercaya (risiko CSP/XSS).
- Inline `style="..."` untuk aturan statis / berulang (kecuali nilai dinamis yang memang dikontrol JS, mis. posisi kustom).

## Referensi

- `references/architecture-and-tokens.md` — struktur file, `@layer`, custom properties, spesifitas, penamaan, satuan & logical properties.
- `references/layout-and-responsive.md` — Grid/Flexbox, mobile-first, container query, tipografi fluid, overflow & alignment.
- `references/accessibility-and-performance.md` — fokus, kontras, motion, forced colors, performa render, CSP/keamanan.
- `scripts/check-css.sh` — pengecekan statis read-only (butuh `python3`).
