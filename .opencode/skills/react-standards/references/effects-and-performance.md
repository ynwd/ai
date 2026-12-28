# Effect, Async & Performa

## Kapan `useEffect` Diperlukan

`useEffect` adalah **pelarian ke sistem eksternal** (jaringan, DOM API, subscription, timer, storage, pihak ketiga), bukan tempat untuk menghitung data turunan atau menangani event pengguna.

```jsx
useEffect(() => {
  const onKey = (e) => { if (e.key === 'Escape') onClose(); };
  window.addEventListener('keydown', onKey);
  return () => window.removeEventListener('keydown', onKey);
}, [onClose]);
```

Aturan:
- Callback **tidak boleh `async`** — React mengabaikan Promise yang dikembalikan sehingga cleanup tidak berjalan. Buat fungsi async di dalam effect, atau pakai `.then/.catch` dengan `AbortController`.
- Setiap resource yang didaftarkan harus dikembalikan bersihannya: listener, timer (`clearTimeout`/`clearInterval`), observer (`disconnect()`), subscription (`unsubscribe`), request (`controller.abort()`).
- Array dependensi lengkap dan jujur; bila dependensi berubah terlalu sering, restrukturisasi (mis. stabilkan fungsi dengan `useCallback`, simpan nilai terbaru di ref bila memang perlu membaca tanpa memicu effect).
- Hindari effect tanpa array dependensi (berjalan setiap render) kecuali memang disengaja dan ada cleanup yang aman.
- Untuk data fetching berulang di klien, pakai TanStack Query/SWR (cache, dedupe, retry, refetch) alih-alih `useEffect` + `fetch` manual di banyak komponen.

## Transitions, Actions & Optimistic UI (React 19)

```jsx
const [isPending, startTransition] = useTransition();

function onSubmit(formData) {
  startTransition(async () => {
    await saveProfile(formData);
  });
}
```

- `useTransition` menandai update non-darurat agar UI tetap responsif; `isPending` dipakai untuk indikator loading.
- `useActionState` mengelola state hasil aksi form (`pending`, error, nilai) tanpa boilerplate `useState` + `useEffect`.
- `useOptimistic` menampilkan perkiraan hasil segera saat aksi async berjalan, lalu otomatis kembali ke state server saat selesai/gagal.
- `useDeferredValue` menunda pembaruan tampilan yang mahal (mis. daftar hasil pencarian) tanpa mem-blok input.

## Context & State Global

- Context cocok untuk nilai yang jarang berubah (tema, sesi, fitur flag), **bukan** untuk update berfrekuensi tinggi (posisi kursor, input tiap ketikan) karena semua konsumen re-render.
- Pecah Context per domain (`AuthContext`, `ThemeContext`) agar perubahan satu domain tidak mengganggu konsumen lain.
- Bila butuh performa tinggi, pisahkan `state` dan `dispatch`/API ke dua Context, atau gunakan store eksternal dengan selector (`useSyncExternalStore`, Zustand, Redux Toolkit).

## Performa Render & Bundle

- **Profil dulu** (React DevTools Profiler / `Profiler` API) sebelum menambah `memo`/`useMemo`/`useCallback`.
- Pecah daftar sangat panjang dengan **virtualisasi** (`@tanstack/react-virtual`, `react-window`) daripada merender ribuan node.
- *Code splitting* rute/fitur berat dengan `React.lazy` + `<Suspense>`; beri fallback yang tidak menggeser layout.
- Hindari membuat objek/array/fungsi baru sebagai props pada komponen yang dimemokan di setiap render (menanggap gagalnya `memo`).
- Hindari `key` yang berubah setiap render (mis. `Math.random()`, `Date.now()`) karena memaksa unmount/remount dan kehilangan state/fokus.
- Di SSR/RSC: pastikan hasil render pertama klien identik dengan server (hindari `Date.now()`/`Math.random()`/`window` langsung saat render awal) untuk mencegah *hydration mismatch*.

## Contoh Effect dengan Fetch + Abort

```jsx
useEffect(() => {
  const controller = new AbortController();
  let active = true;

  async function load() {
    try {
      const res = await fetch(`/api/items?q=${encodeURIComponent(query)}`, { signal: controller.signal });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const data = await res.json();
      if (active) setItems(data);
    } catch (err) {
      if (err.name !== 'AbortError' && active) setError(err);
    }
  }
  load();
  return () => { active = false; controller.abort(); };
}, [query]);
```
