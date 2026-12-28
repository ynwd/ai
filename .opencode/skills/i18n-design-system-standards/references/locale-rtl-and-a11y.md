# Locale, RTL & Aksesibilitas WCAG 2.2 AA

## `lang`, `dir` & Tata Letak RTL

```html
<!DOCTYPE html>
<html lang="id" dir="ltr">
```
- Nilai `lang` mengikuti BCP 47 (`id`, `id-ID`, `en-US`, `ar-SA`) dan diperbarui saat pengguna mengganti bahasa; ini memengaruhi pembaca layar, *hyphenation*, font fallback, dan `Intl`.
- Atur `dir="rtl"` untuk bahasa Arab, Ibrani, Persia, Urdu; di React, perbarui `document.documentElement.lang` dan `.dir` di efek perubahan locale (atau via metadata/SSR).
- **Gunakan properti CSS logik** sehingga tata letak otomatis tercermin:

| Fisik (hindari untuk layout) | Logik (RLT-safe) |
| --- | --- |
| `margin-left` / `margin-right` | `margin-inline-start` / `margin-inline-end` |
| `padding-left` / `padding-right` | `padding-inline-start` / `padding-inline-end` |
| `left` / `right` | `inset-inline-start` / `inset-inline-end` |
| `border-left` / `border-right` | `border-inline-start` / `border-inline-end` |
| `text-align: left` | `text-align: start` |
| `float: left` | `float: inline-start` |

- Ikon directional (panah kembali/lanjut, chevron, breadcrumb) dicerminkan di RTL; simbol non-direktional (jam, logo, centang) tidak dibalik.
- Angka & tanggal mengikuti locale (`Intl`), sedangkan urutan kolom tabel dan posisi tombol mengikuti `dir`.
- Hindari `unicode-bidi: embed` / `bidi-override` kecuali untuk teks campur tertentu; bungkus fragmen dengan `dir="auto"` bila arah teks pengguna tidak diketahui.

## Kontras & Tema

- **WCAG 2.2 AA**: rasio kontras minimal **4.5:1** untuk teks normal, **3:1** untuk teks besar (≥ 18pt / 24px atau ≥ 14pt bold), dan **3:1** untuk komponen UI/batas input yang menyampaikan makna.
- Verifikasi kontras di **tema terang dan gelap**, pada state hover/active/disabled (teks disabled tetap mudah dibaca bila informasi penting), dan di atas gambar/overlay.
- Jangan menyampaikan informasi hanya lewat warna (tambahkan ikon/teks untuk error/sukses).
- Gunakan token warna semantik (`--color-surface`, `--color-fg`, `--color-danger`) agar kontras dijaga terpusat saat tema berubah.

## Fokus & Interaksi Keyboard

```css
:where(button, a, input, select, textarea, summary, [tabindex]):focus-visible {
  outline: 3px solid var(--color-focus);
  outline-offset: 2px;
}
```
- **Dilarang** `outline: none` / `outline: 0` tanpa `:focus-visible` pengganti yang terlihat; `outline-none` Tailwind wajib dipasangkan `focus-visible:ring-*` / `focus-visible:outline-*`.
- Urutan tab mengikuti urutan DOM visual (hati-hati dengan `order`/grid yang mengubah urutan visual); jangan memakai `tabindex` positif.
- Target interaktif minimal **44×44 px** (`min-h-11 min-w-11` pada Tailwind) atau jarak antar target yang memenuhi WCAG 2.2 *Target Size (Minimum)*; untuk ikon kecil, perbesar area klik tanpa mengubah ukuran visual.
- Elemen semantik lebih dulu: `<button>` untuk aksi, `<a href>` untuk navigasi; bila `<div>`/`<span>` terpaksa interaktif, wajib:
  ```tsx
  <div role="button" tabIndex={0} aria-label={t("open")} onClick={open} onKeyDown={(e) => {
    if (e.key === "Enter" || e.key === " ") { e.preventDefault(); open(); }
  }}>...</div>
  ```
  Lebih baik menggantinya dengan `<button>`.
- Dialog/modal: fokus masuk saat dibuka, fokus terperangkap (*focus trap*), `Escape` menutup, dan fokus kembali ke pemicu saat ditutup; beri `aria-modal="true"` + label.

## Teks, Gambar & Motion

- `alt` pada `<img>` diterjemahkan (`alt={t("product.photo", { name })}`); gambar dekoratif memakai `alt=""` + `aria-hidden="true"` agar tidak dibaca berulang.
- Teks dapat diperbesar hingga 200% tanpa hilang konten atau tumpang tindih; gunakan `rem`/`em`, `min-height`, dan `flex-wrap` daripada `height` tetap.
- Sediakan *skip link* ke konten utama, heading berurutan (`h1` → `h2`), dan label `<label for>` pada setiap input (bukan hanya `placeholder` yang hilang saat diisi).
- Hormati `prefers-reduced-motion`: matikan/pendekkan animasi & transisi non-esensial, dan hindari animasi berkedip > 3 kali per detik.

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

## Contoh Pengujian Aksesibilitas Otomatis

```ts
// Playwright + axe: uji dua tema & dua arah bahasa pada alur utama
for (const [theme, lang, dir] of [["light", "id", "ltr"], ["dark", "ar", "rtl"]]) {
  await page.emulateMedia({ colorScheme: theme as "light" | "dark" });
  await page.goto(`/?lang=${lang}`);
  expect(await page.locator("html").getAttribute("dir")).toBe(dir);
  const results = await new AxeBuilder({ page }).withTags(["wcag2a", "wcag2aa", "wcag22aa"]).analyze();
  expect(results.violations).toEqual([]);
}
```
Selain audit otomatis, lakukan pengecekan manual yang tidak terdeteksi mesin:
1. **Tab & Shift+Tab** melewati seluruh kontrol tanpa jebakan, urutan fokus mengikuti tampilan (termasuk di RTL), dan fokus selalu terlihat.
2. **Pembaca layar** mengumumkan label tombol, nama input, pesan error, dan perubahan status dialog secara tepat.
3. **Zoom 200%** serta lebar 320 px: tidak ada teks terpotong, tombol tetap dapat disentuh, dan tidak ada scroll horizontal tak disengaja.
4. **Reduced motion**: aktifkan preferensi sistem lalu pastikan animasi transisi tidak mengganggu dan konten tetap tampil lengkap.
5. **Pseudolocale**: jalankan build uji dengan ekspansi teks untuk menemukan string yang belum masuk katalog sebelum terjemahan selesai.

## Checklist Review

- [ ] `<html lang dir>` benar dan berubah bersama locale; CSS memakai properti logik untuk layout.
- [ ] Kontras ≥ 4.5:1 (teks normal) / ≥ 3:1 (besar & UI) di tema terang dan gelap.
- [ ] `:focus-visible` terlihat; tidak ada `outline: none` tanpa pengganti.
- [ ] Target interaktif ≥ 44 px; elemen interaktif semantik & keyboard-accessible.
- [ ] `alt`, label form, dan aria-label diterjemahkan; `prefers-reduced-motion` dihormati.
