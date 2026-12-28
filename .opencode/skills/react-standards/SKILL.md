---
name: react-standards
description: Standar pengembangan React modern — Server vs Client Components, komposisi & state, aturan hooks, useEffect & cleanup, aksesibilitas, keamanan, performa, dan pengujian. Gunakan saat membuat atau mereview komponen, hooks, halaman, form, atau memperbaiki bug/performa React.
---

# React Standards & Best Practices

Standar untuk React modern (React 19+, including Server/Client Components, Actions) dalam ekosistem Next.js/Vite. Berlaku bersama `javascript-standards`, `html-standards`, dan `css-standards`/`tailwind-standards`.

## Prinsip Inti

1. **Komponen kecil, komposisi di atas konfigurasi.** Pisahkan *presentational* dari *container*/logika; utamakan `children`, *compound components*, dan props eksplisit daripada prop drilling atau ratusan flag boolean.
2. **Render adalah fungsi murni dari props & state.** Tidak ada mutasi props/state, tidak ada efek samping saat render, dan tidak ada `setState` langsung di badan render.
3. **State minimal & turunkan, jangan duplikasi.** Simpan hanya state yang tidak bisa dihitung dari props/state lain; *derived state* dihitung saat render, bukan disalin ke state lewat `useEffect`.
4. **Effect hanya untuk sinkronisasi dengan sistem eksternal.** Fetch/data fetching, subscription, DOM API, timer, dan event listener — selalu dengan **cleanup** dan dependensi yang benar.
5. **Server Component secara default (bila memakai RSC).** Tambahkan `'use client'` hanya pada komponen yang benar-benar membutuhkan interaktivitas/hooks/browser API; jangan menandai seluruh pohon sebagai client.
6. **Aksesibilitas & semantik HTML dulu.** React tidak menggantikan `<button>`, `<label>`, `<form>`, atau fokus keyboard (lihat `html-standards`).
7. **Optimasi berbasis bukti.** `React.memo`/`useMemo`/`useCallback` hanya bila profil/showrender membuktikan masalah; jangan mengoptimasi secara membabi buta.

## Workflow Standar

### 1. Inspeksi dulu
Cek `package.json` (React version, Next.js/Vite, TypeScript), struktur `app/` vs `src/`, konvensi penamaan, ESLint (`eslint-plugin-react-hooks`), dan komponen yang sudah ada. Jangan mengubah pola arsitektur proyek tanpa persetujuan.

### 2. Tentukan batas Server/Client
```jsx
// app/users/page.jsx — Server Component (default)
async function UsersPage() {
  const users = await getUsers(); // fetch/DB di server
  return <UsersList users={users} />;
}
```
```jsx
// components/SearchField.jsx — Client Component
'use client';
import { useState } from 'react';

export function SearchField({ onSearch }) {
  const [query, setQuery] = useState('');
  return (
    <input
      type="search"
      value={query}
      aria-label="Cari pengguna"
      onChange={(e) => { setQuery(e.target.value); onSearch(e.target.value); }}
    />
  );
}
```
- Minta data di Server Component bila memungkinkan; kirim hanya data yang dibutuhkan ke Client Component (jangan meneruskan objek besar/rahasia).
- Hindari `'use client'` pada root/layout yang membungkus seluruh aplikasi.

### 3. Rancang state & hooks
- `useState` dengan **updater fungsional** bila nilai baru bergantung pada nilai lama: `setCount((c) => c + 1)`.
- `useReducer` untuk state dengan beberapa transisi terkait; `useState` untuk nilai tunggal sederhana.
- Hitung nilai turunan langsung saat render (`const total = items.reduce(...)`), **bukan** `useState` + `useEffect`.
- `useMemo`/`useCallback` hanya untuk perhitungan benar-benar mahal atau stabilitas referensi yang terukur; sertakan semua dependensi yang dipakai.
- Jalankan aturan Hooks: panggil hanya di top-level komponen/hook kustom, bukan di loop, kondisi, atau nested function.

Detail: `references/components-and-state.md`.

### 4. Gunakan effect dengan disiplin
```jsx
useEffect(() => {
  const controller = new AbortController();
  fetch(`/api/items?q=${encodeURIComponent(query)}`, { signal: controller.signal })
    .then((r) => { if (!r.ok) throw new Error(`HTTP ${r.status}`); return r.json(); })
    .then(setItems)
    .catch((err) => { if (err.name !== 'AbortError') setError(err); });
  return () => controller.abort();
}, [query]);
```
- Setiap listener/timer/subscription/observer harus memiliki **cleanup**.
- Callback `useEffect` **tidak boleh `async`** (Promise yang dikembalikan bukan fungsi cleanup); definisikan fungsi async di dalamnya.
- Pertimbangkan `useTransition`/`useActionState`/`useOptimistic` untuk update UI yang terkait aksi/async, dan library data fetching (TanStack Query/SWR) untuk cache data daripada mengelola fetch manual berulang.

Detail: `references/effects-and-performance.md`.

### 5. Jaga aksesibilitas, keamanan & kualitas
- Setiap elemen daftar punya `key` **stabil** (`item.id`), bukan index array bila urutan dapat berubah.
- Form pakai `<label htmlFor>` + `name`, state error terhubung via `aria-describedby`, dan `aria-invalid`.
- Jangan `dangerouslySetInnerHTML` dengan data tak tepercaya; bila wajib, sanitasi dengan DOMPurify dan beri komentar alasan.
- Bungkus pohon dengan **Error Boundary** di batas fitur; tampilkan fallback yang dapat dipulihkan.
- Uji perilaku dengan React Testing Library (`screen.getByRole`, `userEvent`), bukan detail implementasi/state internal.

Detail: `references/a11y-security-testing.md`.

### 6. Verifikasi
```sh
sh .opencode/skills/react-standards/scripts/check-react.sh src/
npm run lint && npm test && npm run build   # bila tersedia
```
Skrip read-only mendeteksi `useEffect(async)`, `useEffect`/`useMemo`/`useCallback` tanpa array dependensi, `.map()` JSX tanpa `key`, `key={index}`, `dangerouslySetInnerHTML` tanpa sanitasi, `console.log`, dan `: any`. Lalu uji interaksi keyboard, jalur loading/error, dan hydation mismatch (bila SSR).

### 7. Laporkan hasil
Ringkas komponen/hook yang berubah, batas Server/Client, hasil lint/test/build, dan hal yang perlu konfirmasi (mis. perilaku async, kontrak API, keputusan desain).

## Keputusan Cepat

| Kebutuhan | Pendekatan |
| --- | --- |
| Fetch data awal (RSC) | `async` Server Component; kirim data ke client bila perlu interaksi |
| Interaksi/hooks/browser API | Client Component (`'use client'`) sekecil mungkin |
| State turunan dari props/state | Hitung saat render (tanpa `useState`/`useEffect`) |
| Update berbasis nilai lama | `setState((prev) => ...)` |
| State multi-transisi | `useReducer` |
| Sinkronisasi ke sistem eksternal | `useEffect` + cleanup + dependensi lengkap |
| Fetch & cache data sisi klien | TanStack Query / SWR, bukan effect manual berulang |
| Aksi form & status pending | `useActionState` / `useTransition` (React 19) |
| Berbagi state antar banyak komponen | Composition dulu; Context untuk nilai stabil, dibagi per domain |
| Daftar dinamis | `key={item.id}` stabil |
| Hindari re-render mahal | Profil dulu → `React.memo`, virtualisasi, atau pecah komponen |
| Error runtime per fitur | Error Boundary |

## Larangan Keras

- Memanggil Hook di dalam kondisi/loop/nested function, atau di komponen non-React biasa.
- `useEffect` dengan callback `async`, tanpa cleanup bila mendaftarkan resource, atau tanpa array dependensi.
- `setState` langsung saat render, atau menyalin props ke state lalu menyinkronkannya dengan `useEffect`.
- `.map()` yang menghasilkan elemen JSX tanpa `key` stabil; memakai index sebagai `key` pada daftar yang dapat diurut/ditambah/dihapus.
- Mutasi props, state, atau objek dari Context.
- `dangerouslySetInnerHTML`, `ref.current.innerHTML`, atau `href`/`src` dari input tak tepercaya tanpa sanitasi/validasi.
- `'use client'` pada seluruh layout/root tanpa kebutuhan; mengirim rahasia/token ke Client Component.
- `console.log`/`debugger` tertinggal; `key={Math.random()}` (memaksa remount setiap render).
- Mengganti elemen semantik dengan `div` + `onClick` tanpa aksesibilitas keyboard.

## Referensi

- `references/components-and-state.md` — komposisi, Server/Client Components, props, state, turunan, daftar & key.
- `references/effects-and-performance.md` — useEffect/cleanup, transitions, memoization, context, virtualisasi, bundle.
- `references/a11y-security-testing.md` — aksesibilitas, error boundary, keamanan, pengujian RTL, struktur file.
- `scripts/check-react.sh` — pengecekan statis read-only (butuh `python3`).
