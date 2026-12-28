# Aksesibilitas, Keamanan, Error & Pengujian

## Aksesibilitas di React

- Pakai elemen HTML semantik (lihat `html-standards`): `<button type="button">` untuk aksi, `<a href>` untuk navigasi, `<form>` + `<label htmlFor>` + `<fieldset>/<legend>` untuk input.
- `htmlFor` (bukan `for`) pada `<label>`, `className` (bukan `class`), `tabIndex`, `aria-*`, `autoComplete` mengikuti nama properti React.
- Nama accessible untuk tombol ikon: `aria-label="Hapus item"` + `aria-hidden="true"` pada SVG dekoratif.
- State/kontrol: `aria-expanded`, `aria-controls`, `aria-selected`, `aria-current`, `aria-invalid`, `aria-describedby` harus sinkron dengan state React dan merujuk ke `id` yang ada.
- Fokus: jangan `outline: none` tanpa `:focus-visible`; saat membuka modal/dialog, kelola fokus awal & pemulihan fokus saat tutup (utamakan `<dialog>` / library headless seperti Radix/Base UI).
- Konten dinamis: gunakan `role="status"`/`aria-live="polite"` untuk notifikasi non-darurat; `role="alert"` untuk error penting.
- Pastikan urutan tab mengikuti urutan visual/DOM, dan semua interaksi bisa dilakukan dengan keyboard (Tab, Enter, Spasi, Esc).

## Keamanan

- **XSS**: jangan merender string tak tepercaya lewat `dangerouslySetInnerHTML`. Bila benar-benar perlu (mis. HTML dari CMS), sanitasi dengan DOMPurify pada batas masuk dan beri komentar alasan pada pemakaiannya.
- **URL**: validasi `href`/`src`/`redirect` dari input pengguna (protokol `https:`/`http:` atau path relatif; tolak `javascript:` dan open redirect).
- **Rahasia**: jangan menaruh API key/token di komponen Client, `NEXT_PUBLIC_*`, props SSR, atau state awal yang diserialize ke HTML. Rahasia tetap di Server Component / API route / server.
- **Data sensitif**: hindari menyimpan token/PII di `localStorage` bila bisa memakai cookie `HttpOnly; Secure; SameSite`; hati-hati dengan log dan error boundary yang menampilkan detail teknis ke pengguna.
- **CSP**: hindari inline script/style bila kebijakan CSP ketat; ikuti `html-standards`/`css-standards`/`javascript-standards`.

## Error Boundary & Fallback

```jsx
class FeatureBoundary extends React.Component {
  state = { error: null };
  static getDerivedStateFromError(error) { return { error }; }
  componentDidCatch(error, info) { reportError(error, info); }
  render() {
    if (this.state.error) return <p>Gagal memuat bagian ini. <button onClick={this.props.onRetry}>Coba lagi</button></p>;
    return this.props.children;
  }
}
```

- Pasang Error Boundary di batas fitur (bukan hanya satu di root), sediakan tombol *retry*/refresh, dan jangan menampilkan stack trace/rahasia ke pengguna.
- Error Boundary **tidak** menangkap error di event handler, async code, atau Server Component — tangani itu dengan `try/catch` / `useActionState` / `error.jsx` sesuai framework.
- Tangani tiga state UI untuk setiap data async: **loading**, **error**, **empty**, selain **success**.

## Pengujian

- Gunakan **React Testing Library** + `userEvent`: uji perilaku yang diamati pengguna (`getByRole`, `getByLabelText`, `findByText`), bukan state internal, nama fungsi, atau jumlah render.
  ```jsx
  render(<LoginForm onSubmit={mockSubmit} />);
  await user.type(screen.getByLabelText(/email/i), 'a@b.com');
  await user.click(screen.getByRole('button', { name: /masuk/i }));
  expect(mockSubmit).toHaveBeenCalledWith(expect.objectContaining({ email: 'a@b.com' }));
  ```
- Uji kasus tepi & interaksi: input kosong, error API, abort/pembatalan, tombol disabled saat pending, keyboard navigation.
- Hindari `act()` manual bila `userEvent`/`waitFor` sudah menangani; hindari snapshot besar yang rapuh terhadap perubahan styling.
- Mock batas jaringan (`fetch`/MSW), bukan modul internal aplikasi; jalankan `npm test` dan lint sebelum commit.

## Struktur & Konvensi

```
src/
├── components/        # Komponen UI reusable (Button, Field, Card)
├── features/          # Fitur domain (auth/, users/) berisi komponen + hook + tes
├── hooks/             # Hook kustom lintas fitur
├── lib/               # Utilitas murni, api client, validasi skema
└── app/ / pages/      # Routing & entrypoint
```

- Kelompokkan berdasarkan **fitur/domain**, bukan hanya tipe file, agar perubahan fitur tetap lokal.
- Ekspor publik yang jelas dari setiap modul/barrel; hindari impor melingkar.
- Ikuti konvensi TypeScript proyek bila ada; hindari `any` — gunakan `unknown` + validasi atau tipe eksplisit.
