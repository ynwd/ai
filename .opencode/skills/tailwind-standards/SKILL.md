---
name: tailwind-standards
description: Standar penggunaan Tailwind CSS (v4, dengan catatan v3) — utility-first, design token via @theme, dark mode, varian responsif/state, aksesibilitas fokus & motion, penanganan kelas dinamis, serta pengecekan statis. Gunakan saat menulis atau mereview komponen UI, stylesheet Tailwind, konfigurasi tema, atau memperbaiki styling.
---

# Tailwind CSS Standards & Best Practices

Standar untuk Tailwind CSS **v4** (CSS-first: `@import "tailwindcss"`, `@theme`, `@utility`, `@source`), dengan catatan ekuivalen untuk **v3** (`tailwind.config.js`). Melengkapi `html-standards` dan `css-standards`: HTML tetap menentukan semantik/aksesibilitas, Tailwind hanya menangani presentasi.

## Prinsip Inti

1. **Utility-first, komponen untuk abstraksi.** Susun UI dari utility di markup; ekstrak komponen (React/Vue/partial) bila pola berulang. `@apply`/`@utility` hanya untuk pola yang benar-benar stabil atau integrasi pihak ketiga.
2. **Token, bukan angka sihir.** Warna, spasi, radius, dan tipografi berasal dari `@theme` (v4) / `theme.extend` (v3). Pakai token semantik (`bg-surface`, `text-foreground`) agar theming & dark mode terpusat. Arbitrary value `[...]` adalah *escape hatch*, bukan kebiasaan.
3. **Mobile-first & varian yang jelas.** Base = layar sempit, lalu `sm:`/`md:`/`lg:`; gunakan `@container` bila responsivitas bergantung pada wadah komponen, bukan viewport.
4. **Aksesibilitas tidak boleh hilang.** Pertahankan indikator fokus (`focus-visible:ring-*`), kontras di semua tema, `motion-reduce:`, dan target sentuh ≥ 44×44 px (`min-h-11 min-w-11`) untuk aksi utama.
5. **Kelas statis & dapat dipindai.** Jangan merakit nama kelas secara dinamis (`bg-${color}-500`); compiler Tailwind hanya mengenali string utuh yang terlihat di sumber.
6. **Konsisten & rapi.** Urutkan kelas dengan `prettier-plugin-tailwindcss`, dan gabungkan kelas kondisional lewat `clsx` + `tailwind-merge` (`cn()`) agar tidak saling menimpa.

## Workflow Standar

### 1. Inspeksi dulu
Cek versi Tailwind (`package.json`), file masuk CSS (`@import "tailwindcss"` vs `@tailwind base;`), konfigurasi tema/dark mode, dan konvensi komponen proyek. Jangan mengganti konfigurasi yang sudah ada tanpa memahami konsumennya.

### 2. Pastikan token & tema terpusat
```css
/* v4: app.css */
@import "tailwindcss";
@custom-variant dark (&:where(.dark, .dark *));

@theme {
  --color-brand-500: oklch(0.62 0.20 250);
  --color-surface: var(--surface);
  --color-foreground: var(--foreground);
  --font-sans: "Inter", system-ui, sans-serif;
}
```
Komponen memakai `bg-surface text-foreground`, bukan `bg-[#f8fafc] text-[#0f172a]`. Detail: `references/tokens-and-config.md`.

### 3. Bangun UI dengan utility semantik
```html
<button type="button"
  class="inline-flex min-h-11 items-center gap-2 rounded-lg bg-brand-500 px-4 py-2
         text-sm font-semibold text-white transition-colors
         hover:bg-brand-600 focus-visible:outline-2 focus-visible:outline-offset-2
         focus-visible:outline-brand-500 disabled:opacity-50 motion-reduce:transition-none">
  Simpan perubahan
</button>
```
- Gunakan `gap` untuk jarak, `size-*`/`min-h-*` untuk ukuran target, `focus-visible:*` untuk fokus keyboard, `disabled:*` / `aria-invalid:*` untuk state.
- Jangan `outline-none` tanpa `focus-visible:ring-*` atau `focus-visible:outline-*` pengganti.
- Pisahkan kelas layout dari kelas warna/tipografi agar mudah dibaca.

### 4. Responsif & state
- Mobile-first: `grid-cols-1 md:grid-cols-3`, `hidden md:block`.
- Container query: `<div class="@container">` lalu `@md:grid-cols-2` (v4 built-in; v3 butuh plugin `@tailwindcss/container-queries`).
- State berbasis data/ARIA: `data-[state=open]:block`, `aria-expanded:true:rotate-180`, `group-hover:*`, `peer-checked:*`.
- Tema gelap: `dark:bg-surface dark:text-foreground`, dan pastikan kontras tetap ≥ 4.5:1.

Detail: `references/responsive-state-and-a11y.md`.

### 5. Kelola kelas dinamis & duplikasi
```ts
import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";
export const cn = (...inputs: ClassValue[]) => twMerge(clsx(inputs));
```
- Peta nilai ke **objek kelas lengkap** (`{ error: "border-danger", ok: "border-success" }[status]`), bukan interpolasi prefix.
- Bila satu pola muncul di banyak tempat, buat komponen; `@utility` (v4) / `@layer components` + `@apply` hanya bila menulis komponen tidak memungkinkan.
- Detail: `references/performance-and-maintenance.md`.

### 6. Verifikasi
```sh
sh .opencode/skills/tailwind-standards/scripts/check-tailwind.sh src/ components/ app.css
```
Skrip read-only mendeteksi kelas dinamis, `outline-none` tanpa fokus, arbitrary value berlebih, `!important`, `transition-all`, dan `@apply` di luar layer/utility. Lalu jalankan build CSS (`npm run build` / `npx @tailwindcss/cli -i app.css -o dist.css`), cek output tidak membengkak, dan uji visual + keyboard pada tiap breakpoint/tema.

### 7. Laporkan hasil
Ringkas komponen/token yang diubah, temuan yang diperbaiki, hasil build, dan hal yang masih membutuhkan keputusan desain.

## Keputusan Cepat

| Kebutuhan | Pendekatan |
| --- | --- |
| Warna/spasi/radius baru | Tambah token di `@theme` / `theme.extend`, lalu pakai utility |
| Nilai sekali pakai yang tidak ada di skala | Arbitrary value `[...]` dengan komentar alasan, atau usulkan token baru |
| Pola kelas berulang di banyak komponen | Ekstrak komponen UI; `@utility` bila markup tidak bisa diubah |
| Kelas kondisional / override props | `cn()` (`clsx` + `tailwind-merge`) |
| Warna dari data/prop pengguna | Peta allowlist ke kelas statis, **jangan** interpolasi string |
| Responsif terhadap wadah | `@container` + `@md:*` (v4) |
| Mengurangi animasi pengguna | `motion-reduce:transition-none` / `motion-reduce:animate-none` |
| Sembunyikan dari visual, tetap dibaca SR | `sr-only` (dan `focus:not-sr-only` pada skip link) |
| Indikator fokus | `focus-visible:ring-2 focus-visible:ring-offset-2` (atau `outline-*`) |

## Larangan Keras

- Nama kelas dinamis/terinterpolasi: `` `bg-${color}-500` ``, `` `p-${size}` ``, `w-[${value}px]` (tidak terdeteksi oleh compiler).
- `outline-none` / `outline-0` tanpa pengganti `focus-visible:*`.
- `@apply` di luar `@layer components` / `@utility` (v4) atau `@layer components` (v3); `@apply` berlebih untuk satu perubahan kecil.
- `!` important modifier (`!mt-4`) atau `transition-all` pada elemen banyak.
- Arbitrary nilai warna/ukuran (`bg-[#...]`, `text-[13px]`) secara rutin menggantikan token skala.
- Mengandalkan `hover:` saja pada kontrol interaktif tanpa state fokus & keyboard.
- `dark:` tanpa konfigurasi dark variant dan tanpa uji kontras tema gelap.
- Memasukkan string kelas dari input pengguna tanpa allowlist (risiko CSP/injeksi kelas).
- Menggabungkan dua utility konflik pada elemen yang sama (`p-4 p-6`, `text-sm text-lg`) tanpa `twMerge`.
- Menimpa semantik HTML dengan `div` + kelas Tailwind (lihat `html-standards`).

## Referensi

- `references/tokens-and-config.md` — `@theme` v4 vs config v3, token semantik, dark mode, `@utility` vs `@apply`, arbitrary value.
- `references/responsive-state-and-a11y.md` — mobile-first, container query, varian state/ARIA, fokus, motion, target sentuh.
- `references/performance-and-maintenance.md` — source detection, kelas dinamis, `cn()`, pengurutan, safelist, ukuran bundle & CSP.
- `scripts/check-tailwind.sh` — pengecekan statis read-only (butuh `python3`).
