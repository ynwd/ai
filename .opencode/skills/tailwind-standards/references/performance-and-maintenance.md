# Performa, Scanning & Pemeliharaan

## Cara Tailwind Menemukan Kelas

- **v4**: `@import "tailwindcss"` mengaktifkan *automatic source detection* (mengabaikan `.gitignore`); gunakan `@source "../path"` bila sumber berada di luar deteksi, atau `@source not "..."` untuk mengecualikan.
- **v3**: daftar semua file di `content` (`./index.html`, `./src/**/*.{js,ts,jsx,tsx,vue,svelte}`). Kelas yang tidak ter-capture **tidak akan ada** di CSS hasil build.

**Aturan emas:** compiler hanya membaca *string literal utuh*. Ia tidak mengeksekusi JS/TS.

```ts
// SALAH — tidak terdeteksi
const cls = `bg-${tone}-500`;
<div className={`p-${size}`} />

// BENAR — peta ke kelas lengkap
const toneClasses = {
  info: "bg-brand-500 text-white",
  danger: "bg-danger text-white",
} as const;
<div className={toneClasses[tone]} />
```

Bila nilai benar-benar berasal dari data/prop pengguna, buat **allowlist** yang memetakan ke kelas statis. Jangan pernah mengirim string kelas mentah ke `className`.

## Menggabungkan Kelas Conditionally

Gunakan `clsx` + `tailwind-merge` agar kelas yang saling konflik tidak duplicated/di-override secara tidak terduga:

```ts
// lib/cn.ts
import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";
export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

// Pemakaian
<button className={cn("rounded-lg px-4 py-2", isPrimary ? "bg-brand-500" : "bg-surface", className)} />
```

`twMerge` menyelesaikan konflik seperti `px-4` + `px-6` (menang yang terakhir) dan`p-4` + `pt-2`.

## Urutan Kelas & Keterbacaan

- Pasang `prettier-plugin-tailwindcss` agar urutan kelas konsisten otomatis (layout → spacing → sizing → typography → colors → states).
- Untuk elemen dengan > ~10 kelas, pertimbangkan ekstrak komponen atau memecah baris per grup (layout, tampilan, state).
- Hindari menyimpan seluruh string kelas panjang di konfigurasi/JSON yang sulit dipindai compiler bila bisa ditulis di komponen.

## `safelist` & Ukuran Bundle

- Hindari `safelist` besar: setiap kelas yang di-safelist masuk ke CSS final walaupun tidak dipakai.
- Bila dinamis tak terhindarkan (mis. kelas dari CMS), daftarkan **hanya kombinasi yang benar-benar mungkin** atau ubah CMS agar menyimpan token/peran, bukan nama kelas Tailwind.
- Pantau ukuran CSS hasil build; pertumbuhan tiba-tiba biasanya menandakan `@source`/`content` terlalu luas, safelist berlebih, atau arbitrary value yang tak terkendali.

## CSP & Keamanan

- Gunakan **CSS hasil kompilasi** (`<link rel="stylesheet" href="/app.css">`), bukan skrip CDN runtime (v4 browser build) di produksi yang membutuhkan `style-src 'unsafe-inline'`/`'unsafe-eval'`.
- Jangan memasukkan input pengguna ke dalam nama kelas, arbitrary value, atau `@theme` tanpa validasi ketat (bisa memicu injeksi CSS / permintaan `url()` tak diinginkan).
- Bila memakai `bg-[url(...)]` atau `background-image`, pastikan URL berasal dari sumber tepercaya.

## Checklist Review Tailwind

- [ ] Token didefinisikan terpusat (`@theme` / `theme.extend`); komponen memakai token peran.
- [ ] Tidak ada interpolasi/konkatenasi nama kelas; kelas kondisional lewat peta statis + `cn()`.
- [ ] Tidak ada `outline-none` tanpa `focus-visible:*`; state `disabled:`/`aria-invalid:` lengkap.
- [ ] Ada `motion-reduce:*` atau guard global untuk animasi/transisi.
- [ ] Kontras lolos di light & dark; target sentuh ≥ 44 px untuk aksi utama.
- [ ] Responsif mobile-first; `@container` dipakai bila bergantung pada wadah.
- [ ] `@apply` hanya di `@utility`/`@layer components`; tidak ada `!` modifier atau `transition-all` berlebih.
- [ ] Build CSS sukses dan `sh ../scripts/check-tailwind.sh <paths>` lolos tanpa error.
