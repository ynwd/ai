# Katalog Terjemahan, Intl, Pluralisasi & Interpolasi Aman

## Ekstraksi String ke Katalog

Semua teks yang dilihat pengguna hidup di katalog terjemahan (`locales/<locale>/<namespace>.json`, `.po`, atau FormatJS message descriptor), bukan di dalam komponen.

```json
// locales/id/checkout.json
{
  "title": "Pembayaran",
  "save": "Simpan Data",
  "submit": "Bayar Sekarang",
  "empty": "Keranjang Anda masih kosong",
  "items": "{count, plural, =0 {Tidak ada item} one {# item} other {# item}}",
  "greeting": "Halo, {name}",
  "aria.close": "Tutup dialog"
}
```
```tsx
// i18next
const { t } = useTranslation("checkout");
<button aria-label={t("save")}>{t("save")}</button>
<input placeholder={t("search", { defaultValue: "Cari" })} />

// FormatJS / react-intl
<FormattedMessage id="checkout.save" defaultMessage="Simpan Data" />
```
Yang **wajib** diekstraksi: label tombol/menu, heading, deskripsi, `placeholder`, `aria-label`, `aria-describedby`, `title`, `alt` gambar, pesan error/validasi/sukses, status kosong/loading, dan teks dalam notifikasi/toast.

**Pedoman kunci**
- Stabil, hierarkis, dan bermakna (`checkout.save`), hindari kunci berupa kalimat penuh bila akan dikelola many-locale; `defaultMessage` hanya untuk pengembangan, bukan pengganti terjemahan produksi.
- Jangan memakai satu kunci untuk dua konteks berbeda (mis. "Save" untuk tombol vs kata kerja di kalimat) karena terjemahannya bisa berbeda; gunakan konteks atau kunci terpisah.
- Pisahkan namespace per fitur agar *lazy-load* dan peninjauan terjemahan mudah; validasi kunci yang hilang/berlebih di CI dengan `i18next-scanner`/`formatjs extract` + diff katalog.
- Katalog berisi teks publik saja; **jangan** menaruh rahasia, token, atau data pengguna di sana.

## Format Tanggal, Waktu, Angka & Mata Uang

Gunakan `Intl` dengan locale aktif (bukan format string manual yang Eropa/AS-sentris):

```ts
const locale = i18n.language; //mis. "id-ID", "en-US", "ar-SA"
const currency = new Intl.NumberFormat(locale, { style: "currency", currency: "IDR", maximumFractionDigits: 0 }).format(15000);
const date = new Intl.DateTimeFormat(locale, { dateStyle: "medium", timeStyle: "short", timeZone: "Asia/Jakarta" }).format(new Date());
const relative = new Intl.RelativeTimeFormat(locale, { numeric: "auto" }).format(-2, "day");
const list = new Intl.ListFormat(locale, { style: "long", type: "conjunction" }).format(["A", "B", "C"]);
```
- Simpan waktu sebagai UTC/ISO 8601 di backend & DB; konversi ke zona waktu pengguna saat tampil, dan tampilkan zona waktu bila relevan.
- Pisahkan format angka untuk data (ritable `Intl.NumberFormat`) vs teks; jangan memakai `toLocaleString()` tanpa locale eksplisit bila hasilnya harus konsisten di server & klien (hydration mismatch pada SSR).
- Untuk tanggal relatif di SSR/CSR, pastikan *reference time* konsisten atau render di klien setelah hidrasi.

## Pluralisasi (CLDR)

Bahasa memiliki jumlah bentuk jamak yang berbeda (Inggris 2, Arab 6, Jepang 1). Gunakan aturan CLDR, bukan `count === 1 ? ... : ...`:

```ts
// i18next v21+ (pola Intl.MessageFormat / JSON v4)
"items_one": "{{count}} item",
"items_other": "{{count}} item",

// FormatJS ICU MessageFormat
"items": "{count, plural, =0 {Tidak ada item} one {# item} other {# item}}"
```
- Sertakan bentuk `=0`, `one`, `few`, `many`, `other` sesuai kebutuhan bahasa target; gunakan `Intl.PluralRules(locale).select(count)` bila merender manual.
- Jangan menggabungkan kata dengan spasi di luar pola plural (`t("item") + "s"`), karena urutan angka & kata berbeda antar bahasa.

## Interpolasi Aman

```tsx
// AMAN: nilai dienkode otomatis
t("greeting", { name: user.name });

// AMAN bila markup diperlukan: daftar tag eksplisit, bukan HTML bebas
<Trans i18nKey="terms" components={{ link: <a href="/terms" /> }} />
```
- Jangan merangkai `t("hello") + " " + name` (urutan kata tidak universal) dan **jangan** memasukkan data pengguna ke `dangerouslySetInnerHTML` untuk keperluan terjemahan.
- Nilai interpolasi seperti nama, jumlah, atau tanggal harus sudah diformat sesuai locale; enkode tetap dilakukan oleh pustaka i18n/React.
- Bila mengirim pesan terjemahan dari server ke klien, hindari mengeksekusi formatted string sebagai HTML; kirim data terstruktur + kunci, lalu render dengan komponen.

## Validasi & Workflow Terjemahan

1. Ekstrak string otomatis dari source → katalog referensi; tolak PR bila ada string UI baru tanpa kunci.
2. Cek kunci hilang/berlebih, placeholder tidak cocok (`{name}` vs `{nama}`), dan tag ICU seimbang di CI.
3. Terjemahkan oleh manusia/peninjau untuk konten sensitif; mesin terjemahan boleh untuk draft, tetap diverifikasi.
4. Uji dengan pseudolocale (`æææ` / ekspansi 130–200%) untuk menemukan string yang terlewat sebelum rilis.

## Checklist Review

- [ ] Tidak ada literal teks UI di JSX/HTML; semua memakai `t(...)` / `FormattedMessage`.
- [ ] `placeholder`, `aria-label`, `alt`, `title`, dan pesan error ikut terjemahan.
- [ ] Tanggal/jam/angka/mata uang diformat dengan `Intl` dan locale eksplisit; UTC di penyimpanan.
- [ ] Pluralisasi memakai aturan CLDR; interpolasi terenkode tanpa konkatenasi manual.
- [ ] CI memvalidasi kunci, placeholder, dan kelengkapan katalog tiap locale.
