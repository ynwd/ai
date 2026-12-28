# Token, Tema & Konfigurasi

## Tailwind v4 (CSS-first, direkomendasikan)

File masuk CSS:
```css
@import "tailwindcss";
@source "../src";                 /* v4 mendeteksi sumber otomatis; @source bila perlu eksplisit */
@custom-variant dark (&:where(.dark, .dark *));

@theme {
  /* Palet dasar */
  --color-brand-50: oklch(0.97 0.02 250);
  --color-brand-500: oklch(0.62 0.20 250);
  --color-brand-600: oklch(0.54 0.20 250);

  /* Token semantik (dipetakan ke variabel runtime untuk theming) */
  --color-surface: var(--surface);
  --color-surface-muted: var(--surface-muted);
  --color-foreground: var(--foreground);
  --color-border: var(--border);
  --color-danger: var(--danger);

  --font-sans: "Inter", system-ui, sans-serif;
  --radius-lg: 0.75rem;
  --spacing: 0.25rem;
}

:root {
  --surface: #ffffff;
  --surface-muted: #f6f7f9;
  --foreground: #1a1d21;
  --border: #d0d5dd;
  --danger: #b42318;
}
.dark {
  --surface: #101317;
  --surface-muted: #1b2026;
  --foreground: #f3f5f7;
  --border: #303841;
  --danger: #f97066;
}
```

- Setiap variabel di `@theme` otomatis menghasilkan utility (`--color-surface` → `bg-surface`, `text-surface`, `border-surface`; `--radius-lg` → `rounded-lg`).
- Pisahkan **palet** (`brand-500`) dari **peran/semantik** (`surface`, `foreground`, `danger`); komponen sebaiknya memakai peran agar ganti tema tidak menyentuh markup.
- Gunakan `oklch()` bila memungkinkan untuk kontras & persepsi warna yang lebih konsisten; uji kontras tetap wajib.
- `@custom-variant dark` diperlukan bila ingin mengontrol kelas `.dark` secara manual (default v4 memakai `prefers-color-scheme`).

## Tailwind v3 (ekuivalen)

```js
// tailwind.config.js
module.exports = {
  darkMode: "class",
  content: ["./index.html", "./src/**/*.{js,ts,jsx,tsx,vue}"],
  theme: {
    extend: {
      colors: {
        brand: { 500: "oklch(0.62 0.20 250)", 600: "oklch(0.54 0.20 250)" },
        surface: "rgb(var(--surface) / <alpha-value>)",
        foreground: "rgb(var(--foreground) / <alpha-value>)",
      },
    },
  },
  plugins: [require("@tailwindcss/container-queries")],
};
```
`content` wajib mencakup semua file yang berisi nama kelas; kelas yang tidak tercakup tidak akan di-generate.

## `@utility` / `@apply` — Kapan Dipakai

**Utamakan komponen UI** (React/Vue/Astro/partial) untuk pola berulang. Gunakan CSS kustom hanya bila:
- Menulis aturan yang tidak memiliki utility (mis. selector pseudo elemen kompleks, animasi `@keyframes`, focus-ring kustom).
- Mengintegrasikan markup pihak ketiga yang tidak bisa diubah (mis. editor, Markdown render).

```css
/* v4: utility kustom didefinisikan di @utility */
@utility field-base {
  @apply w-full rounded-lg border border-border bg-surface px-3 py-2 text-foreground;
  @apply focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-500;
}

/* v3: di dalam @layer components */
@layer components {
  .field-base {
    @apply w-full rounded-lg border border-border bg-surface px-3 py-2 text-foreground;
  }
}
```

Aturan:
- `@apply` **hanya** di dalam `@utility` (v4) atau `@layer components` (v3) — jangan di `@layer utilities` sembarangan atau di selector bebas.
- Jangan memakai `@apply` untuk satu dua utility yang lebih jelas ditulis langsung di markup.
- Hindari `@apply` pada kelas yang nanti perlu di-override lewat props; lebih baik gabung di markup dengan `cn()`.

## Kebijakan Arbitrary Value `[...]`

Utility skala (`p-4`, `text-sm`, `gap-2`, `bg-brand-500`) adalah default. Arbitrary value diperbolehkan bila:
- Memang nilai sekali pakai yang tidak masuk skala, **dan** diberi komentar singkat alasannya; atau
- Nilai runtime yang sudah divalidasi/aman (mis. `grid-cols-[var(--sidebar-width)]`).

```html
<!-- Boleh, dengan alasan -->
<div class="mt-[4.25rem]"><!-- kompensasi tinggi header sticky 68px --></div>

<!-- Hindari: sebaiknya jadi token -->
<div class="bg-[#0b5fff] p-[13px] text-[15px]"></div>
```
Bila nilai arbitrary muncul ≥ 3 kali, promosikan ke token di `@theme`.

## Konvensi Penamaan

- Token: kebab-case dengan prefiks kategori (`--color-*`, `--font-*`, `--radius-*`, `--spacing`).
- Utility kustom: nama deskriptif peran (`@utility btn-primary`), bukan nama warna/ukuran mentah.
- Jangan membuat banyak varian tema yang tidak terpakai; satu set token semantik + `dark` biasanya cukup.
