# Design Token, Tema & Uji Pseudolocale

## Arsitektur Design Token

Token adalah *contract* antara desain dan kode: satu nilai didefinisikan sekali, dikonsumsi banyak komponen, dan dapat diubah per tema/locale tanpa menyentuh tiap komponen.

```css
@layer tokens {
  :root {
    /* Warna semantik */
    --color-bg: #ffffff;
    --color-surface: #f8fafc;
    --color-fg: #0f172a;
    --color-brand-500: #1d4ed8;
    --color-danger-600: #dc2626;
    --color-focus: #1d4ed8;
    /* Tipografi (ukuran dalam rem, bukan px pada root) */
    --font-sans: system-ui, "Noto Sans", sans-serif;
    --text-sm: 0.875rem;
    --text-base: 1rem;
    --leading-base: 1.5;
    /* Spacing, radius, elevation */
    --space-2: 0.5rem;
    --space-4: 1rem;
    --radius-md: 0.5rem;
    --shadow-sm: 0 1px 2px rgb(15 23 42 / 0.08);
  }
  [data-theme="dark"] {
    --color-bg: #0b1120;
    --color-surface: #111c33;
    --color-fg: #f8fafc;
    --color-brand-500: #60a5fa;
  }
}
```
Tiga lapisan yang disarankan:
1. **Primitive**: skala mentah (`--blue-500`, `--space-4`) — jarang dipakai langsung di komponen.
2. **Semantic**: peran (`--color-bg`, `--color-danger`, `--text-muted`) — dipakai komponen, di-override per tema.
3. **Component**: khusus komponen bila perlu (`--button-bg`) — tetap merujuk token semantik.

Di Tailwind v4, definisikan lewat `@theme` (`--color-brand-500`, `--spacing-4`, `--radius-md`) dan konsumsi utility statis (`bg-brand-500`, `p-4`, `rounded-md`); **jangan** memakai warna hex/RGB acak pada `style={{ color: "#..." }}` atau kelas dinamis `bg-${x}-500`.

## Tema Terang/Gelap & Preferensi Sistem

```css
:root { color-scheme: light; }
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) { color-scheme: dark; /* override token gelap */ }
}
[data-theme="dark"] { color-scheme: dark; }
```
- Simpan pilihan pengguna (`light`/`dark`/`system`), terapkan sebelum paint untuk menghindari *flash of wrong theme*, dan hormati `prefers-color-scheme` bila belum ada pilihan.
- Pastikan **semua** warna teks, border, ikon, focus ring, dan chart memiliki pasangan kontras AA di kedua tema; hindari translasi opacity yang menurunkan kontras di bawah ambang.
- Jangan mengunci `font-size` px pada `html`/`body`; pakai `rem` dan `clamp()` agar preferensi ukuran font serta zoom pengguna tetap bekerja.

## Konsistensi Komponen & Varian

- Bangun komponen dasar bersama (`Button`, `Input`, `Badge`, `Dialog`) dengan varian eksplisit (`variant="primary|secondary|danger"`, `size="sm|md|lg"`), bukan menyalin styling per halaman.
- Satukan state `default/hover/active/disabled/focus-visible` dalam satu definisi komponen; hindari `!important` berulang yang menandakan *override* bertumpuk (bila terpaksa, gunakan `@layer` dan satu guard `prefers-reduced-motion`).
- Pisahkan **struktur** (semantik & a11y), **varian** (token), dan **konten** (katalog terjemahan); perubahan label tidak boleh mengubah styling, perubahan tema tidak boleh mengubah struktur.
- Dokumentasikan token & varian di Storybook/style guide sehingga desainer dan engineer memakai nama yang sama.

## Uji Pseudolocale & Overflow Teks

**Pseudolocale** mengubah teks terjemahan (mis. `Simpan Data` → `[Šimþąñ Ɖąţą ššš]`) untuk menguji:
- string yang masih hardcode (tidak berubah saat locale diganti),
- ekspansi panjang ~130–200% yang memicu terpotong/overlay,
- arah karakter campur & dukungan aksara (Arab/India/CJK),
- interpolasi & plural yang tidak rusak saat urutan kata berubah.

```ts
// i18next
i18next.init({ lng: "pseudo", ... }); // atau plugin pseudo dengan lengthFactor: 1.3
// FormatJS: gunakan pseudo-locale pada build uji
```
Skenario uji wajib:
1. **Ekspansi**: jalankan UI pada pseudo/de-DE dengan tombol, menu, tabel, notifikasi, dan dialog; pastikan tidak ada `text-overflow` yang menyembunyikan informasi penting, tidak ada tumpang tindih, dan `min-height` fleksibel.
2. **RTL**: uji `ar` pada layout dengan sidebar, breadcrumb, icon arah, dan input dengan suffix/prefix; cek `margin-inline`/`padding-inline` dan `dir="rtl"`.
3. **Zoom 200% & viewport kecil**: teks tidak hilang, target tetap ≥ 44 px, scroll tetap berfungsi (jangan `overflow: hidden` pada `html`/`body`).
4. **Kontras & fokus**: jalankan axe/Lighthouse pada tema terang & gelap, tab melalui seluruh alur, verifikasi fokus terlihat dan reduced motion berlaku.
5. **Snapshot terjemahan**: uji kunci yang hilang mengembalikan fallback yang jelas (bukan `undefined`/`key` mentah di produksi).

## Checklist Review

- [ ] Token warna/tipografi/spacing/radius didefinisikan terpusat dan dipakai komponen.
- [ ] Tema terang/gelap memakai override token, kontras AA terpenuhi di keduanya.
- [ ] Komponen memakai varian bersama, bukan style ad-hoc atau `!important` berulang.
- [ ] Uji pseudolocale, ekspansi teks, RTL, zoom, kontras, dan reduced motion berjalan di CI/QA.
- [ ] Pengecekan statis `check-i18n-design-system.sh` menghasilkan `0 error`.
