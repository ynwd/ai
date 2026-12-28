---
name: i18n-design-system-standards
description: Standar internasionalisasi dan design system — ekstraksi katalog terjemahan, locale & lang/dir RTL, format Intl, pluralisasi/interpolasi aman, aksesibilitas WCAG AA, design token, konsistensi komponen & tema terang/gelap, serta uji pseudolocale. Gunakan saat menulis atau mereview UI, stylesheet, katalog terjemahan, komponen desain, dan tampilan multi-bahasa.
---

# I18n & Design System Standards & Best Practices

Standar antarmuka multi-bahasa dan konsistensi visual yang berlaku untuk React/TSX, HTML, CSS, dan katalog JSON. Semua teks yang tampil berasal dari katalog terjemahan, dan semua nilai visual berasal dari design token — bukan literal yang tersebar di komponen.

## Prinsip Inti

1. **Ekstraksi penuh ke katalog terjemahan.** Gunakan i18next, FormatJS/react-intl, atau `Intl.MessageFormat`; **jangan hardcode teks UI** (label, tombol, placeholder, `aria-label`, pesan error) di JSX/HTML — panggil `t("key")` / `intl.formatMessage`.
2. **Locale eksplisit & arah baca benar.** Set `lang` dan `dir` pada `<html>`/root sesuai locale (`ltr`/`rtl`), gunakan properti CSS logik (`margin-inline-start`, `padding-inline`) agar tata letak otomatis tercermin untuk RTL, dan siapkan font yang mendukung aksara & skrip target.
3. **Format dengan `Intl`, bukan konkatenasi.** Format tanggal, waktu, zona waktu, angka, mata uang, dan daftar memakai `Intl.DateTimeFormat`/`NumberFormat`/`ListFormat`/`RelativeTimeFormat` dengan locale aktif — jangan menyusun `DD/MM/YYYY` atau menambahkan simbol mata uang manual.
4. **Pluralisasi & interpolasi yang aman.** Pakai aturan plural CLDR (`Intl.PluralRules`, `t(key, { count })`) dan interpolasi bernilai terenkripsi/auto-escaped; tidak menggabungkan string mentah menjadi HTML dan tidak menyisipkan data pengguna tanpa enkode (lihat `appsec-standards`).
5. **Aksesibilitas WCAG 2.2 AA.** Kontras teks ≥ 4.5:1 (besar ≥ 3:1), *focus visible* jelas (jangan `outline: none` tanpa `:focus-visible` pengganti), target interaktif ≥ 44×44 px, hormati `prefers-reduced-motion`, dan beri label/alt yang diterjemahkan.
6. **Design token, bukan hardcode.** Definisikan warna, tipografi, spacing, radius, shadow, dan elevasi sekali sebagai token (CSS custom property / `@theme` Tailwind); komponen mengonsumsi `var(--...)` atau utility token, dengan dukungan tema terang/gelap.
7. **Konsistensi komponen & uji ekspansi teks.** Pakai komponen & varian pustaka bersama (bukan gaya ad-hoc), uji pseudolocale dan overflow teks (bahasa Jerman/Arab lebih panjang), serta verifikasi tier kontras pada kedua tema.

## Workflow Standar

### 1. Inspeksi & siapkan katalog
Periksa struktur `locales/` (atau `i18n/`), konfigurasi i18n, token CSS, dan komponen dasar yang sudah ada. Pastikan ada satu *single source of truth* untuk kunci dan fallback locale.

```json
// locales/id/common.json
{
  "save": "Simpan Data",
  "items": "{count, plural, =0 {Tidak ada item} one {# item} other {# item}}"
}
```
- Kunci stabil & deskriptif (`common.save`, `checkout.submit`), bukan kalimat bahasa sumber sebagai kunci bila tim menerjemahkan banyak bahasa; hindari menyalin string yang sama ke banyak kunci tanpa referensi.
- Jangan pernah menaruh API key atau pesan rahasia di katalog; katalog hanya berisi teks UI yang boleh dipublikasikan.

### 2. Ekstraksi string & format locale
```tsx
const { t, i18n } = useTranslation("common");
return (
  <button
    type="button"
    className="min-h-11 rounded-md bg-brand-500 px-4 focus-visible:outline-2 focus-visible:outline-offset-2"
    aria-label={t("save")}
  >
    {t("save")}
  </button>
);
```
```tsx
const formatted = new Intl.NumberFormat(i18n.language, {
  style: "currency", currency: "IDR",
}).format(amount);
const when = new Intl.DateTimeFormat(i18n.language, { dateStyle: "medium", timeStyle: "short", timeZone: userTz }).format(date);
```
- Terjemahkan juga `placeholder`, `title`, `alt`, `aria-label`, pesan validasi, dan teks kosong/loading.
- Interpolasi: `t("greeting", { name })` — biarkan pustaka melakukan enkode; bila perlu menyisipkan markup, gunakan komponen `<Trans>` dengan daftar tag yang diizinkan, bukan `dangerouslySetInnerHTML`.
- Jangan menggabungkan terjemahan (`t("hello") + " " + name`) karena urutan kata berbeda antar bahasa.

### 3. Locale, `dir` & tata letak responsif
```html
<html lang="id" dir="ltr">
```
- Set `lang`/`dir` dinamis saat pengguna mengganti bahasa; untuk RTL (`ar`, `he`, `fa`) gunakan `dir="rtl"` dan properti logik (`margin-inline`, `inset-inline-start`, `border-inline-start`), hindari `float: left/right` dan `text-align: left` yang keras.
- Ikon arah (panah back/next) dicerminkan di RTL; formatted angka/tanggal mengikuti locale aktif.

### 4. Token, tema & aksesibilitas
```css
@layer tokens {
  :root {
    --color-bg: #ffffff;
    --color-fg: #111827;
    --color-brand-500: #1d4ed8;
    --space-4: 1rem;
    --radius-md: 0.5rem;
    --focus-ring: 2px solid var(--color-brand-500);
  }
  [data-theme="dark"] { --color-bg: #0b1120; --color-fg: #f8fafc; }
  :where(button, a, input, [tabindex]):focus-visible { outline: var(--focus-ring); outline-offset: 2px; }
  @media (prefers-reduced-motion: reduce) { *, *::before, *::after { animation-duration: 0.01ms !important; transition-duration: 0.01ms !important; } }
}
```
- Hindari `font-size` px pada `html`/`body` (pakai `rem` agar pengaturan ukuran font pengguna tetap berlaku); gunakan target sentuh minimal `44px` (`min-h-11`), kontras WCAG AA di tema terang & gelap, serta `alt` dan label yang diterjemahkan.
- Elemen interaktif memakai `<button>`/`<a>` semantik; bila `<div>`/`<span>` terpaksa interaktif, wajib `role`, `tabIndex`, dan nama aksesibel (`aria-label`/teks) plus handler keyboard.

### 5. Uji pseudolocale & overflow
- Jalankan pseudolocale (mis. i18next `pseudo: true`, FormatJS pseudo-locale) untuk mendeteksi string yang belum diekstraksi, teks terpotong, dan layout yang kaku.
- Uji bahasa dengan ekspansi panjang (de-DE) dan RTL (ar) pada viewport kecil; pastikan tombol tidak meluber, `overflow-wrap`/`text-wrap` aman, dan tidak ada `text-overflow` tanpa akses ke teks lengkap.
- Uji kontras otomatis (axe/WCAG) pada kedua tema, urutan tab/fokus, serta `prefers-reduced-motion`.

### 6. Verifikasi
```sh
sh .opencode/skills/i18n-design-system-standards/scripts/check-i18n-design-system.sh src/ index.html styles/
```
Tindak lanjuti ERROR; tinjau WARNING untuk konsistensi token & aksesibilitas.

### 7. Laporkan hasil
Ringkas kunci baru/berubah, bahasa yang diperbarui, perubahan token/tema, dan hasil uji pseudolocale/RTL/kontras.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Teks UI | `t("key")` / `intl.formatMessage` dari katalog |
| Tanggal, jam, angka, mata uang | `Intl.DateTimeFormat` / `NumberFormat` / `RelativeTimeFormat` |
| Pluralisasi | `Intl.PluralRules` / pola `plural` di katalog + `{count}` |
| Arah bahasa | `<html lang="..." dir="ltr|rtl">` + properti CSS logik |
| Warna/spacing/tipografi | Token CSS (`var(--...)`) / `@theme` / utility token |
| Fokus keyboard | `:focus-visible` dengan outline/ring terlihat |
| Target sentuh | `min-height/min-width: 44px` (`min-h-11`) |
| Teks panjang / RTL | Pseudolocale, `min-h`, flex-wrap, `overflow-wrap` |
| Tombol & tautan | `<button>` / `<a>` semantik, bukan `<div onClick>` |
| Tema terang/gelap | Token yang di-override via `[data-theme="dark"]` / `prefers-color-scheme` |

## Larangan Keras

- Hardcode teks UI yang tampil di JSX/HTML (termasuk `placeholder`, `aria-label`, `title`, `alt`, dan pesan error).
- `outline: none` / `outline: 0` tanpa pengganti `:focus-visible` yang terlihat; menghapus indikator fokus.
- `font-size` dalam px pada `html`/`body` yang mengabaikan preferensi ukuran font pengguna.
- `<div>`/`<span>` dengan `onClick` tanpa `role`, `tabIndex`, dan nama aksesibel; `<img>` tanpa `alt`.
- Warna hex/RGB hardcoded di komponen (bukan token), `!important` berulang, atau `:root` tanpa token warna/spacing.
- Menggabungkan terjemahan dengan konkatenasi string, format tanggal/mata uang manual, atau interpolasi yang memasukkan HTML tak aman.
- Properti fisik `left`/`right`/`margin-left` untuk tata letak yang harus bekerja di RTL; mengabaikan `prefers-reduced-motion`.

## Referensi

- `references/i18n-catalogs-and-intl.md` — ekstraksi string, katalog i18next/FormatJS, `Intl`, pluralisasi & interpolasi aman.
- `references/locale-rtl-and-a11y.md` — `lang`/`dir`, CSS logik, WCAG 2.2 AA, fokus, kontras, target 44px, reduced motion.
- `references/design-tokens-and-pseudolocale.md` — token warna/tipografi/spacing/radius, tema terang/gelap, varian komponen, uji pseudolocale & overflow.
- `scripts/check-i18n-design-system.sh` — pengecekan statis read-only (butuh `python3`).
