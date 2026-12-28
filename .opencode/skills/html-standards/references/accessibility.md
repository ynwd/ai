# Aksesibilitas (WCAG 2.2 AA)

Empat pilar **POUR**: *Perceivable* (dapat dipersepsi), *Operable* (dapat dioperasikan), *Understandable* (dapat dipahami), *Robust* (kokoh untuk teknologi bantu).

## Struktur & Navigasi

- **Skip link** sebagai elemen pertama di `<body>`, terlihat saat fokus:
  ```html
  <a class="skip-link" href="#konten">Lewati ke konten utama</a>
  ```
  Target harus Focusable (mis. `<main id="konten" tabindex="-1">` bila perlu).
- Urutan DOM = urutan fokus = urutan bacaan. Jangan menggunakan CSS `order`/`flex-direction` yang membalik urutan makna.
- Beri judul yang descriptive pada `<iframe>` (`title="..."`).
- Pastikan fokus terlihat jelas (minimal 3:1 terhadap sekitar) lewat `:focus-visible`; jangan `outline: none` tanpa pengganti.
- Hindari `tabindex` > 0 dan `autofocus` (kecuali dialog yang memang perlu fokus awal).

## Teks Alternatif & Media

Pohon keputusan `alt`:
1. **Dekoratif / murni visual** → `alt=""` (jangan dihapus; `alt=""` membuat pembaca layar melewatinya).
2. **Menyampaikan informasi yang sama dengan teks di sekitar** → `alt=""` agar tidak diulang.
3. **Menyampaikan informasi unik** → deskripsikan *makna/isi*, ringkas (~≤125 karakter), tanpa awalan "Gambar tentang…" atau nama file.
4. **Gambar yang berisi teks** → transkripsikan teksnya di `alt` (atau gunakan teks HTML asli).
5. **Gambar sebagai satu-satunya isi tautan/tombol** → `alt` menjelaskan *tujuan tautan*, bukan tampilan gambar.

Media lain:
- `<svg>` dekoratif: `aria-hidden="true" focusable="false"`; bermakna: `role="img" aria-label="..."` atau `<title>` + `aria-labelledby`.
- Video/audio: menyediakan caption (`<track kind="captions">`), transkrip, dan kontrol; **jangan autoplay** yang berjalan otomatis > 5 detik tanpa tombol pause/mute.
- Konten berkedip/bergerak: hormati `@media (prefers-reduced-motion: reduce)` dan sediakan cara menghentikan animasi > 5 detik.

## Formulir

```html
<label for="email">Alamat email</label>
<input id="email" name="email" type="email" autocomplete="email"
       required aria-describedby="email-hint email-error" aria-invalid="true">
<p id="email-hint">Kami hanya mengirim notifikasi transaksi.</p>
<p id="email-error" role="alert">Masukkan alamat email yang valid.</p>
```

- Setiap kontrol punya label yang terlihat; `placeholder` **bukan** label dan jangan menggantikannya.
- Kelompokkan kontrol terkait dengan `<fieldset>` + `<legend>` (mis. pilihan jenis kelamin, alamat).
- Gunakan `autocomplete` yang sesuai (`name`, `email`, `tel`, `street-address`, `new-password`, `one-time-code`).
- Error: beri pesan jelas yang menyebut cara memperbaiki, kaitkan dengan `aria-describedby`, tandai `aria-invalid="true"`, dan fokuskan ke ringkasan error/kontrol pertama setelah submit.
- Jangan mengandalkan warna saja untuk menandai error/sukses; sertakan ikon atau teks.
- Tombol submit punya teks eksplisit ("Daftar akun"), bukan hanya ikon tanpa `aria-label`.

## Nama Accessible & ARIA

- Nama untuk `<a>`/`<button>` jelas tanpa konteks visual: hindari "Klik di sini", "Selengkapnya" (perbaiki dengan teks tersembunyi atau `aria-label` yang spesifik, mis. `aria-label="Baca selengkapnya tentang OIDC"`).
- **Aturan pertama ARIA**: jangan pakai ARIA bila elemen HTML native sudah cukup. ARIA yang salah lebih berbahaya daripada tidak ada ARIA.
- Jangan mengubah peran semantik yang sudah benar (mis. `<button role="link">`); bila memang butuh link, pakai `<a>`.
- Semua `aria-controls`, `aria-labelledby`, `aria-describedby` harus merujuk ke `id` yang **ada**.
- Konten dinamis: gunakan `aria-live="polite"` untuk notifikasi non-darurat dan `role="alert"`/`aria-live="assertive"` untuk error penting; jangan menyalahgunakan live region pada seluruh halaman.
- Status expanded/selected memakai atribut native bila tersedia (`<details open>`, `aria-expanded` pada tombol toggle).

## Kontras, Ukuran & Reflow

- Kontras teks normal ≥ **4.5:1**, teks besar (≥ 18pt / 24px atau ≥ 14pt / 18.66px bold) dan komponen UI ≥ **3:1** terhadap latar.
- Teks tetap terbaca saat zoom 200% dan pada lebar **320 CSS px** tanpa scroll horizontal dua arah (kecuali tabel/data khusus).
- Target interaktif ≥ **24×24 CSS px** (WCAG 2.2 AA; 44×44 px direkomendasikan untuk sentuhan), dengan jarak yang cukup agar tidak saling tumpang tindih.
- Tidak ada *keyboard trap*: pengguna selalu bisa keluar dari dialog/modal dengan `Esc` dan `Tab` (manfaatkan `<dialog>`).
- Hindari menghalangi input dengan *timing*; bila ada batas waktu, sediakan perpanjangan.

## Verifikasi Manual Minimum

1. Navigasi seluruh halaman hanya dengan `Tab`, `Shift+Tab`, `Enter`, `Spasi`, `Esc`.
2. Periksa urutan fokus dan visibilitas indikator fokus.
3. Uji dengan pembaca layar (NVDA/VoiceOver) untuk heading, landmark, tombol, dan error form.
4. Uji zoom 200% dan lebar 320 px; periksa kontras dengan *contrast checker*.
