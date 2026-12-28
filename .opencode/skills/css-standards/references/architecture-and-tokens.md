# Arsitektur, Cascade & Design Token

## Urutan Layer

```css
@layer reset, tokens, base, components, utilities, overrides;
```

| Layer | Isi |
| --- | --- |
| `reset` | Normalisasi browser (`box-sizing: border-box`, margin default, dll.) |
| `tokens` | Custom properties global (warna, spasi, font, radius, shadow, z-index, motion) |
| `base` | Elemen HTML polos (`body`, `h1`, `a`, `button`, `input`, `:focus-visible`) |
| `components` | Style komponen (`.card`, `.btn`, `.field`) |
| `utilities` | Kelas utilitas tunggal (`.visually-hidden`, `.text-center`) |
| `overrides` | Penyesuaian pihak ketiga / pengecualian terakhir |

Aturan di layer yang disebut belakangan menang **terlepas dari spesifitas** selector di layer sebelumnya. Selain itu, selectors dalam `@layer` tidak mengalahkan style unlayered — jadi konsistenlah meletakkan semua CSS di dalam layer.

## Design Token

```css
@layer tokens {
  :root {
    /* Palet (opsional, referensi internal) */
    --blue-600: #0b5fff;

    /* Token peran (dipakai komponen) */
    --color-bg: #ffffff;
    --color-surface: #f6f7f9;
    --color-text: #1a1d21;
    --color-text-muted: #525960;
    --color-accent: var(--blue-600);
    --color-border: #d0d5dd;
    --color-danger: #b42318;

    /* Skala spasi & tipografi */
    --space-1: 0.25rem;
    --space-2: 0.5rem;
    --space-4: 1rem;
    --space-8: 2rem;
    --font-sans: system-ui, -apple-system, "Segoe UI", sans-serif;
    --text-sm: 0.875rem;
    --text-base: 1rem;
    --radius-md: 0.5rem;

    /* Skala z-index & motion */
    --z-sticky: 100;
    --z-overlay: 200;
    --z-modal: 300;
    --duration-fast: 150ms;
    --ease-standard: cubic-bezier(0.2, 0, 0, 1);
  }

  [data-theme="dark"] {
    --color-bg: #101317;
    --color-text: #f3f5f7;
    /* ... */
  }
}
```

Pedoman:
- Token memakai `--` dengan kebab-case, diawali kategori (`--color-*`, `--space-*`, `--font-*`, `--radius-*`, `--z-*`, `--duration-*`).
- Komponen mengonsumsi **token peran**, bukan langsung kode hex; memudahkan theming dan kontras terpusat.
- Nyatakan fallback atau `@supports` bila memakai fitur baru yang belum didukung target browser.
- Hindari mendefinisikan ulang token yang sama di banyak file tanpa satu lokasi otoritatif.

## Spesifitas & Penamaan

- Pakai **class** sebagai dasar penamaan; hindari ID selector untuk styling (`#header { ... }` menyulitkan override dan reuse).
- Bila perlu konvensi, BEM (`.card__title`, `.card--featured`) atau kombinasi komponen + modifier yang konsisten; jangan mencampur beberapa konvensi tanpa aturan jelas.
- Manfaatkan `:where()` (spesifitas 0) untuk reset/base dan `:is()` untuk grouping tanpa menaikkan spesifitas berlebih.
- Batasi kedalaman nesting (maksimal ~3 level) agar selector tetap mudah dibaca dan tidak melampaui batas spesifitas.
- Gunakan `cascade-layers` untuk mengatasi konflik, bukan perang spesifitas atau `!important`.

## Satuan & Properti Logis

| Konteks | Satuan / Properti |
| --- | --- |
| Font, spasi komponen | `rem` / `em` (menghormati pengaturan pengguna) |
| Ukuran wadah/layout | `%`, `fr`, `minmax()`, `ch`, `vi` |
| Ukuran adaptif | `clamp(min, preferred, max)` |
| Jarak & posisi arah baca | `margin-inline-*`, `padding-inline-*`, `inset-inline-*`, `border-inline-*` |
| Jarak & posisi vertikal | `margin-block-*`, `padding-block-*`, `inset-block-*` |
| Tinggi layar penuh | `100dvh` (fallback `100vh`), atau `min-height: 100svh` |

Hindari `px` untuk ukuran teks yang dibaca pengguna; `px` boleh untuk border tipis, ikon tetap, atau detail presisi.

## Organisasi File

Pisahkan berdasarkan tanggung jawab, bukan per halaman (kecuali ada stylesheet khusus yang memang unik):
```
styles/
├── tokens.css
├── reset.css
├── base.css
├── components/
│   ├── button.css
│   └── card.css
└── utilities.css
```
Saat memakai bundler/CSS Modules, ikuti konvensi proyek dan pastikan layer tetap terdefinisi di satu titik masuk (`main.css`).
