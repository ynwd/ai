# Async, Event & Performa

## Promise & async/await

```js
// Paralel independen
const [profile, permissions] = await Promise.all([fetchProfile(id), fetchPermissions(id)]);

// Sebagian boleh gagal
const results = await Promise.allSettled(ids.map((id) => fetchItem(id)));
const ok = results.filter((r) => r.status === "fulfilled").map((r) => r.value);
```

- `Promise.all` gagal cepat; gunakan bila semua hasil wajib ada. `Promise.allSettled` bila kegagalan parsial masih bisa dilanjutkan (laporkan yang gagal).
- `Promise.race` untuk *timeout*, tetapi **selalu batalkan** operasi aslinya dengan `AbortController` agar tidak meninggalkan request menggantung.
- Jangan `await` berurutan di loop untuk operasi independen; bila jumlah besar, batasi konkurensi (mis. worker pool/chan berukuran tetap) agar tidak membanjiri server.
- `fetch`: selalu periksa `res.ok`, tangani error jaringan, dan tentukan strategi cache/headers dengan sadar.
- Promise yang tidak di-`await` harus ditangani (`.catch(...)`) agar tidak memicu *unhandled rejection*.

## Pembatalan & Batas Waktu

```js
async function withTimeout(fn, ms) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(new Error("Timeout")), ms);
  try {
    return await fn(controller.signal);
  } finally {
    clearTimeout(timer);
  }
}
```

- Teruskan `{ signal }` ke `fetch`, `addEventListener`, dan API async yang mendukung.
- Saat `AbortError` muncul karena pembatalan yang disengaja, tangani sebagai alur normal (jangan laporkan sebagai bug ke pengguna).
- Batalkan request lama saat input berubah (mis. pencarian live) agar respons lama tidak menimpa yang baru.

## Event, Timer & Pembersihan

```js
function attachResize(handler) {
  const controller = new AbortController();
  window.addEventListener("resize", handler, { signal: controller.signal, passive: true });
  return () => controller.abort(); // panggil saat komponen/sesi berakhir
}
```

- Selalu pasangkan `addEventListener` dengan `removeEventListener` atau `{ signal }` dari `AbortController`.
- `clearTimeout`/`clearInterval` saat selesai; simpan handle-nya, jangan membuat interval tanpa jalur berhenti.
- Lepaskan `ResizeObserver`, `IntersectionObserver`, `MutationObserver` (`disconnect()`), subscription, dan koneksi websocket saat tidak dipakai.
- Gunakan opsi `{ passive: true }` pada listener `scroll`/`touch`/`wheel` yang tidak memanggil `preventDefault()` agar scroll tetap halus.
- Delegasi event untuk daftar besar: satu listener pada parent daripada ribuan listener pada child.

## Main Thread & Optimasi

- Hindari kerja berat sinkron (loop besar, JSON parsing besar, komputasi intensif) di main thread saat interaksi pengguna; pindahkan ke **Web Worker** atau pecah dengan `requestIdleCallback`/`scheduler.yield()` bila tersedia.
-Untuk input/scroll berfrekuensi tinggi, gunakan `debounce` (jalankan setelah berhenti), `throttle` (maksimal satu per interval), atau `requestAnimationFrame` (sinkron dengan frame).
- Hindari *layout thrashing*: jangan bergantian membaca properti layout (`offsetHeight`, `getBoundingClientRect()`) lalu menulis style dalam loop yang sama; baca semua dulu, lalu tulis semua.
- Cache hasil yang mahal secara sadar dengan invalidasi yang jelas; jangan menyimpan data sensitif di cache/`/localStorage` tanpa perlu.
- Bila memakai `localStorage`/`sessionStorage`, bungkus `JSON.parse` dengan `try/catch` dan validasi skema (data bisa korup atau dimanipulasi pengguna).

## Contoh Debounce

```js
export function debounce(fn, delay = 200) {
  let timer;
  return (...args) => {
    clearTimeout(timer);
    timer = setTimeout(() => fn(...args), delay);
  };
}
```
Tambahkan pembatalan (`cancel()`) bila fungsi dipakai di komponen yang bisa di-unmount.
