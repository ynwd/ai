# Aksesibilitas, Performa & Keamanan CSS

## Aksesibilitas

### Fokus & Interaksi
```css
:where(a, button, input, select, textarea, summary, [tabindex]):focus-visible {
  outline: 3px solid var(--color-accent);
  outline-offset: 2px;
}
```
- **Jangan** menghapus outline tanpa pengganti yang setidaknya kontras 3:1 terhadap latar sekitar.
- `cursor: pointer` bukan pengganti indikator fokus; elemen interaktif harus mencapai fokus lewat keyboard.
- Target interaktif ≥ 24×24 CSS px (WCAG 2.2 AA; 44×44 px untuk sentuhan), dengan `gap` yang cukup antar target.
- Jangan memakai `pointer-events: none` pada elemen yang tetap harus dapat dijangkau/keyboard.

### Kontras & Warna
- Teks normal ≥ **4.5:1**, teks besar (≥ 24 px atau ≥ 18.66 px bold) dan komponen UI/border kontrol ≥ **3:1**.
- Status (error/sukses) tidak boleh hanya dibedakan warna — sertakan ikon/teks.
- Placeholder yang dibaca sebagai petunjuk juga harus memenuhi kontras (atau gunakan `<label>`/hint teks).

### Motion & Preferensi Pengguna
```css
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after {
    animation-duration: 0.01ms !important;
    animation-iteration-count: 1 !important;
    transition-duration: 0.01ms !important;
    scroll-behavior: auto !important;
  }
}
```
- Animasi dekoratif/berulang > 5 detik harus bisa dihentikan pengguna.
- Hindari efek berkedip cepat (risiko seizures) dan parallax/zoom yang memicu mual.
- Hormati `prefers-contrast: more` dan `forced-colors: active` bila warna kustom penting untuk makna:
  ```css
  @media (forced-colors: active) {
    .badge { border: 1px solid currentColor; }
  }
  ```

### Reflow & Zoom
- Tidak ada scroll horizontal dua arah pada lebar 320 CSS px (kecuali konten data yang memang tabular).
- Uji pada zoom 200%: teks tidak tumpang tindih atau terpotong; gunakan unit relatif dan layout yang membungkus.

## Performa

| Area | Praktik |
| --- | --- |
| Animasi | Utamakan `transform` & `opacity` (compositor); hindari transisi `width`, `height`, `top`, `left`, `margin`, `padding` pada banyak elemen |
| Selector | Hindari `* { ... }` yang luas, selector sangat dalam, dan atribut selector kompleks pada DOM besar |
| Font | `@font-face` dengan `font-display: swap`, subset font, `preload` untuk font kritikal |
| CSS delivery | Hindari `@import` (render-blocking); gabungkan/minify CSS kritikal, muat sisanya sesuai kebutuhan |
| Layout cost | `contain: layout paint` atau `content-visibility: auto` + `contain-intrinsic-size` untuk daftar/section panjang di bawah lipatan |
| Paint | Gunakan token warna solid bila memungkinkan; `box-shadow`/`filter` besar pada banyak elemen dapat mahal |
| Inline style | Kurangi `<style>`/`style=""` berulang agar tetap ramah cache dan kebijakan CSP |

Contoh optimasi konten panjang:
```css
.list-section {
  content-visibility: auto;
  contain-intrinsic-size: auto 40rem;
}
```

## Keamanan & CSP

- Jangan memakai `expression()` (IE legacy) atau `javascript:` di `url()`.
- `url()` yang berasal dari input pengguna harus divalidasi (hanya origin/format yang diizinkan) untuk mencegah exfiltrasi data atau XSS.
- Bila situs memberlakukan CSP ketat (`style-src 'self'` tanpa `'unsafe-inline'`), hindari `<style>` dan atribut `style=""` inline; pakai stylesheet eksternal atau nonce/hash yang dikelola framework.
- Berhati-hati dengan CSS injection pada tema yang dikonfigurasi pengguna: batasi nilai yang diterima ke daftar token/format aman, bukan string CSS bebas.

## Checklist Review CSS

- [ ] Token didefinisikan terpusat, komponen memakai token peran.
- [ ] `@layer` terdefinisi jelas, tanpa `!important` di stylesheet reguler.
- [ ] Tidak ada `outline: none` tanpa `:focus-visible`.
- [ ] Ada guard `prefers-reduced-motion: reduce`.
- [ ] Kontras teks & kontrol memenuhi 4.5:1 / 3:1.
- [ ] Mobile-first, tidak meluber pada 320 px & zoom 200%.
- [ ] Animasi hanya transform/opacity untuk elemen berat.
- [ ] Tidak ada `@import`, `100vh` tanpa fallback, atau `overflow: hidden` pada body.
- [ ] `sh ../scripts/check-css.sh <file>` lolos tanpa error.
