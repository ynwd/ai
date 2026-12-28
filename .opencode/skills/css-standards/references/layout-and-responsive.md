# Layout & Responsivitas Modern

## Memilih Sistem Layout

| Kebutuhan | Pilihan |
| --- | --- |
| Grid halaman/2 dimensi | `display: grid` |
| Baris item 1 dimensi | `display: flex` |
| Teks mengalir mengelilingi gambar (artikel) | `float` + `shape-outside` (kasus khusus) |
| Elemen tumpang tindih yang terikat posisi | `position: relative` + `absolute` pada parent |
| Overlay/modal | `<dialog>` + `::backdrop`, atau `position: fixed` dengan token z-index |

## Pola Grid yang Berguna

```css
/* Kartu adaptif tanpa banyak media query */
.grid-cards {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(18rem, 100%), 1fr));
  gap: var(--space-4);
}

/* Layout halaman: sidebar + konten */
.layout {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: var(--space-8);
}
@media (min-width: 48rem) {
  .layout {
    grid-template-columns: 16rem minmax(0, 1fr);
  }
}
```

- Gunakan `minmax(0, 1fr)` untuk kolom yang berisi teks/gambar panjang agar tidak meluber keluar grid.
- `gap` menggantikan margin antar child; kurangi penggunaan `:last-child { margin-bottom: 0 }`.
- `align-items`/`justify-items` untuk perataan, bukan margin otomatis yang rapuh (kecuali `margin-inline: auto` untuk memusatkan blok berlebar maksimal).
- `subgrid` bila baris/kolom anak perlu sejajar dengan induk (dukung fallback bila target browser belum mendukung).

## Flexbox

```css
.toolbar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: var(--space-2);
}
.toolbar__brand { margin-inline-end: auto; }
.toolbar__item { min-width: 0; }
```

- Selalu pertimbangkan `flex-wrap: wrap` pada toolbar/nav agar tidak overflow di layar sempit.
- `flex: 1` hanya bila memang ingin item tumbuh; gunakan `flex: 0 1 auto` untuk ukuran natural.
- `min-width: 0` pada flex item berisi ellipsis/teks panjang.

## Mobile-First & Breakpoint

```css
/* Default: mobile */
.card { padding: var(--space-4); }

@media (min-width: 48rem) {
  .card { padding: var(--space-8); }
}
```

- Tentukan breakpoint berdasarkan **titik rusaknya konten**, bukan ukuran perangkat tertentu.
- Pertahankan sedikit breakpoint yang bermakna (mis. `48rem`, `64rem`) dan gunakan token/standard yang konsisten.
- `@media (min-width: ...)` (mobile-first) lebih mudah dirawat daripada `max-width` yang menimpa berulang.

## Container Queries

Gunakan saat komponen harus beradaptasi terhadap **lebar wadahnya**, bukan lebar layar (mis. kartu yang tampil di sidebar maupun di halaman utama):

```css
.card-host { container-type: inline-size; }

@container (min-width: 30rem) {
  .card { display: grid; grid-template-columns: 12rem 1fr; }
}
```

Beri `container-name` bila ada beberapa container bersarang; sediakan fallback layout yang tetap terbaca tanpa dukungan `@container`.

## Tipografi & Ukuran Adaptif

- `font-size` dasar di `html` biarkan pada default pengguna (`1rem`); **jangan** `html { font-size: 62.5% }` atau `font-size: 14px` yang mengubah skala pengguna.
- Panjang baris teks bacaan ideal ~45–75 `ch`; batasi dengan `max-width: 65ch`.
- `line-height` ~1.5 untuk paragraf, lebih rapat untuk heading.
- Fluid type dengan `clamp()`:
  ```css
  h1 { font-size: clamp(1.75rem, 1.25rem + 2vw, 3rem); }
  ```
- Pastikan teks tidak terpotong saat zoom 200% dan pada lebar 320 CSS px.

## Overflow, Scroll & Tinggi

- Gunakan `overflow-wrap: break-word` / `word-break` yang tepat untuk URL atau string panjang; `text-overflow: ellipsis` hanya bila informasi lengkap tetap dapat diakses (mis. `title` atau teks penuh di halaman detail).
- Hindari `overflow: hidden` pada `html`/`body`; bila perlu mencegah scroll saat modal terbuka, atur pada elemen dialog/overlay dengan hati-hati dan kembalikan setelah ditutup.
- `height: 100vh` sering terpotong oleh toolbar mobile; gunakan `min-height: 100dvh` (atau `100svh`) dengan fallback.
- `scroll-behavior: smooth` harus dimatikan pada `prefers-reduced-motion: reduce`.
- `scrollbar-gutter: stable` membantu mencegah pergeseran horizontal saat konten bertambah tinggi.
