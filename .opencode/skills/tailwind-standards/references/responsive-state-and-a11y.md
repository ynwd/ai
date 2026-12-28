# Responsivitas, State & Aksesibilitas

## Mobile-First

```html
<div class="grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-3">
```
- Kelas tanpa prefix = untuk semua ukuran (terkecil); `sm:`/`md:`/`lg:` menimpa ke atas.
- Batasi breakpoint yang dipakai (mis. `md`, `lg`) sesuai titik rusaknya konten, bukan meniru ukuran perangkat.
- Hindari menimpa kelas yang sama berulang kali (`p-4 sm:p-4 md:p-6` → `p-4 md:p-6`).
- `container` (max-width responsif) untuk membatasi lebar konten: `mx-auto w-full max-w-5xl px-4`.

## Container Queries

Gunakan bila komponen tampil di wadah dengan lebar bervariasi (sidebar vs halaman penuh):

```html
<div class="@container">
  <article class="grid grid-cols-1 gap-4 @md:grid-cols-[10rem_1fr]">
    ...
  </article>
</div>
```
- **v4**: `@container`, `@sm:`, `@md:`, `@lg:` sudah bawaan; juga `@min-[475px]:`.
- **v3**: butuh plugin `@tailwindcss/container-queries`; sintaks `@container` + `@[400px]:...`.
- Tetap sediakan tampilan default (tanpa query) yang terbaca.

## Varian State & Interaksi

| Variant | Penggunaan |
| --- | --- |
| `hover:` | Arah kursor (bukan satu-satunya affordance) |
| `focus-visible:` | **Wajib** untuk indikator fokus keyboard |
| `active:` | State ditekan |
| `disabled:` | Konten nonaktif; selalu sertakan atribut `disabled` di HTML |
| `aria-invalid:border-danger`, `aria-expanded:...` | State berbasis ARIA (native, tanpa JS kelas tambahan) |
| `data-[state=open]:block` | State komponen headless (mis. Radix) |
| `group-hover:*`, `group-focus-within:*` | State turunan dari induk ber-`group` |
| `peer-checked:*`, `peer-focus-visible:*` | State saudara setelah elemen ber-`peer` |
| `dark:` | Tema gelap (butuh `@custom-variant dark` / `darkMode: "class"`) |
| `motion-reduce:` | Nonaktifkan animasi saat pengguna meminta pengurangan motion |
| `print:` | Tampilan cetak |

Hindari `hover:` tanpa `focus-visible:`/state fokus lain pada tombol dan tautan.

## Fokus & Kontras

```html
<a href="#konten"
   class="sr-only focus:not-sr-only focus:fixed focus:start-4 focus:top-4
          focus:z-50 focus:rounded focus:bg-surface focus:px-4 focus:py-2
          focus:ring-2 focus:ring-brand-500">
  Lewati ke konten utama
</a>
```

- **Jangan** `outline-none` / `outline-0` tanpa `focus-visible:ring-2` atau `focus-visible:outline-2` dengan kontras ≥ 3:1.
- `ring-offset-2` membantu memisahkan fokus dari latar; pastikan offset tidak memotong elemen di wadah `overflow-hidden`.
- Uji kontras teks ≥ 4.5:1 (teks besar/UI ≥ 3:1) di **kedua** tema (`light` dan `dark`), termasuk `placeholder:text-*`, `text-muted`, dan warna error/sukses.
- Status tidak boleh hanya warna: sertakan ikon/teks (`aria-invalid` + pesan error).

## Motion & Target Sentuh

- Untuk elemen dengan `transition-*` / `animate-*`, tambahkan `motion-reduce:transition-none` atau `motion-reduce:animate-none`, atau guard global CSS (lihat `css-standards`).
- Pakai `transition-colors`, `transition-transform`, `transition-opacity` — hindari `transition-all` pada daftar/grid besar.
- Target interaktif minimal `min-h-11 min-w-11` (44 px) untuk aksi sentuh utama; bila lebih kecil, beri jarak antar target (`gap-2`).
- Hormati zoom 200% & lebar 320 px: hindari `whitespace-nowrap` pada teks panjang, gunakan `truncate` hanya bila teks lengkap tetap tersedia.

## Pola Komponen Umum

```html
<!-- Input dengan error -->
<label for="email" class="block text-sm font-medium text-foreground">Email</label>
<input id="email" type="email" aria-invalid="true" aria-describedby="email-err"
  class="mt-1 w-full rounded-lg border border-danger bg-surface px-3 py-2 text-foreground
         focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-500
         aria-invalid:border-danger">
<p id="email-err" class="mt-1 text-sm text-danger">Masukkan alamat email yang valid.</p>
```
```html
<!-- Kartu yang berubah sesuai wadah, bukan viewport -->
<div class="@container">
  <section class="rounded-lg border border-border bg-surface p-4 @lg:p-6">...</section>
</div>
```
