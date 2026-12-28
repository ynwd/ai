---
name: javascript-standards
description: Standar penulisan JavaScript modern (ES Modules) — deklarasi & gaya, modul, async/await & pembatalan, keamanan DOM/rahasia, pembersihan resource, pengujian, serta pengecekan statis. Gunakan saat menulis atau mereview file .js/.mjs/.cjs, logika browser/Node, handler event, atau memperbaiki bug JS.
---

# JavaScript Standards & Best Practices

Standar untuk JavaScript modern (ES2022+, ES Modules) di browser maupun Node.js. Apabila proyek memakai TypeScript, ikuti konvensi TS proyek sambil tetap menerapkan prinsip di sini.

## Prinsip Inti

1. **Kode eksplisit & dapat diprediksi.** `const` secara default, `let` bila perlu reassignment, **tanpa `var`**; perbandingan ketat `===`/`!==`; hindari *type coercion* implisit.
2. **Fungsi kecil & murni bila memungkinkan.** Pisahkan logika bisnis dari efek samping (DOM, I/O, network) agar mudah diuji; hindari mutasi argumen/objek global.
3. **Modul yang jelas.** Gunakan `import`/`export` (ESM), satu tanggung jawab per modul, impedansi minimum; tidak ada *side effect* tersembunyi saat import.
4. **Async yang terkendali.** `async/await` dengan penanganan error yang eksplisit, `Promise.all` untuk paralel independen, `Promise.allSettled` bila sebagian gagal boleh ditoleransi, dan `AbortController`/timeout untuk operasi yang bisa menggantung.
5. **Aman secara default.** Jangan `eval`/`new Function`, jangan sisipkan input tak tepercaya ke `innerHTML`, jangan menaruh rahasia di kode klien, dan validasi data dari luar (API, form, URL, localStorage).
6. **Bersihkan resource.** Lepaskan event listener, timer, observer, dan subscription saat komponen/sesi berakhir; hindari kebocoran memori.
7. **Dapat diverifikasi.** Ikuti lint/format proyek (ESLint + Prettier), tulis tes untuk logika penting, dan jangan meninggalkan `console.log`/`debugger`.

## Workflow Standar

### 1. Inspeksi dulu
Cek `package.json` (type module, scripts lint/test, dependensi), konfigurasi ESLint/Prettier, target runtime (browser/Node versi berapa), dan kode sekitar yang akan diubah. Jangan mengubah gaya yang sudah konsisten di proyek tanpa alasan.

### 2. Tulis logika yang jelas
```js
export function formatPrice(amount, currency = "IDR") {
  if (!Number.isFinite(amount)) throw new TypeError("amount harus berupa angka hingga");
  return new Intl.NumberFormat("id-ID", { style: "currency", currency }).format(amount);
}

const STATUSES = Object.freeze({ PENDING: "pending", PAID: "paid" });
```
- `const` untuk binding, `Object.freeze`/`structuredClone` bila immutability penting.
- Destrukturing & *optional chaining* (`user?.profile?.name`) + *nullish coalescing* (`??`) untuk default yang benar (`||` salah bila `0`/`""` valid).
- Pilih `map`/`filter`/`reduce`/`find`/`some`/`every` sesuai maksud; hindari mutasi array input (`push`/`sort` langsung) bila dipakai bersama.
- `Map`/`Set` untuk lookup berulang atau koleksi unik, bukan objek polos dengan kunci dinamis yang bisa terkena prototype pollution.

Detail: `references/language-and-style.md`.

### 3. Tangani async & error dengan benar
```js
async function loadUser(id, { signal } = {}) {
  const res = await fetch(`/api/users/${encodeURIComponent(id)}`, { signal });
  if (!res.ok) throw new Error(`Gagal memuat pengguna: HTTP ${res.status}`);
  return res.json();
}

const controller = new AbortController();
try {
  const [user, settings] = await Promise.all([
    loadUser(id, { signal: controller.signal }),
    loadSettings({ signal: controller.signal }),
  ]);
  return { user, settings };
} catch (err) {
  if (err.name === "AbortError") return null;
  reportError(err); // jangan menelan error diam-diam
  throw err;
}
```
- Jangan `await` di dalam loop untuk operasi independen; kumpulkan promise lalu `Promise.all` (atau batasi konkurensi bila banyak).
- Selalu cek `res.ok` pada `fetch` (HTTP 404/500 tidak melempar).
- `try/catch` di batas sistem (UI, handler, worker) dengan pesan yang dapat dipahami pengguna; jangan menelan error kosong.
- Bersihkan listener/timer dengan `removeEventListener`/`clearInterval` atau `signal.addEventListener("abort", ...)`.

Detail: `references/async-and-performance.md`.

### 4. Terapkan keamanan
- Teks ke DOM: `element.textContent = value` atau `document.createTextNode(value)`; **jangan** `innerHTML` dengan data tak tepercaya (bila tak terhindarkan, sanitasi dengan library terpercaya seperti DOMPurify).
- URL dari input pengguna: validasi protokol (`https:`/`http:`) sebelum dipakai di `href`/`fetch` untuk mencegah `javascript:` injection.
- Rahasia (API key, token, password): hanya di server / environment variabel, **tidak pernah** di bundle klien, log, atau pesan error publik.
- Hindari `eval`, `new Function`, `setTimeout(string)`, `__proto__`, dan penggabungan objek tak tepercaya tanpa `Object.create(null)`/validasi skema.
- Untuk angka/ID acak yang berkaitan dengan keamanan, pakai `crypto.getRandomValues()` / `crypto.randomUUID()`, bukan `Math.random()`.

Detail: `references/security-and-quality.md`.

### 5. Verifikasi
```sh
sh .opencode/skills/javascript-standards/scripts/check-javascript.sh src/ script.js
npm run lint && npm test   # bila tersedia di proyek
```
Skrip read-only mendeteksi `var`, `==`, `eval`, `debugger`, `innerHTML`, pola rahasia, `finally` dengan `return`, dan resource yang tidak dibersihkan. Lalu uji perilaku nyata (unit test + browser/Node) terutama pada jalur error & pembatalan.

### 6. Laporkan hasil
Ringkas perubahan, hasil lint/test, dan risiko yang masih perlu perhatian (mis. dependensi usang, rahasia yang harus dirotasi, perilaku async yang perlu konfirmasi).

## Keputusan Cepat

| Situasi | Gunakan |
| --- | --- |
| Binding baru | `const` (default), `let` bila reassignment |
| Cek nilai | `===` / `!==`; `Object.is()` untuk `NaN`/`-0` |
| Default bila `null`/`undefined` | `??` (bukan `||` bila `0`/`""` valid) |
| Akses properti bertingkat | `obj?.a?.b` |
| Daftar unik / lookup cepat | `Set` / `Map` |
| Salin objek/array nested | `structuredClone(obj)` |
| Tulis teks ke DOM | `textContent` (bukan `innerHTML`) |
| Jalankan tugas independen paralel | `Promise.all` |
| Toleransi sebagian kegagalan | `Promise.allSettled` |
| Batalkan fetch/async | `AbortController` + opsi `signal` |
| Tunda aksi berulang (input/scroll) | `debounce` / `throttle` atau `requestAnimationFrame` |
| ID/token acak aman | `crypto.randomUUID()` / `crypto.getRandomValues()` |
| Cek tipe runtime | `typeof`, `Array.isArray()`, `Number.isFinite()`, validasi skema |

## Larangan Keras

- `var`, `==`/`!=` (kecuali perbandingan eksplisit `== null` dengan alasan dan komentar), `debugger`, `console.log` yang tertinggal di kode produksi.
- `eval()`, `new Function()`, `setTimeout("...")`, `document.write()`.
- Menyuntikkan input pengguna/API ke `innerHTML`, `outerHTML`, `insertAdjacentHTML`, atau atribut `href`/`src` tanpa sanitasi & validasi protokol.
- Menyimpan API key, token, atau kredensial di source klien, komentar, atau log.
- `return`/`throw` di blok `finally` yang menimpa exception; `catch (e) {}` kosong tanpa penjelasan.
- `await` berurutan pada operasi independen dalam loop tanpa batasan konkurensi.
- Menambahkan `addEventListener`/`setInterval`/observer tanpa jalur pembersihan.
- Mutasi argumen fungsi atau objek/array global yang dibagikan tanpa disadari.
- `Math.random()` untuk token, kunci, atau ID sensitif.
- Mengakses `__proto__`/`prototype` dari objek tak tepercaya (risiko prototype pollution).

## Referensi

- `references/language-and-style.md` — deklarasi, tipe & coercions, modul ESM, fungsi, pola error, penamaan.
- `references/async-and-performance.md` — Promise, async/await, pembatalan, event/resources, performa main thread.
- `references/security-and-quality.md` — XSS/DOM sinks, rahasia, validasi, dependensi, lint/test, logging.
- `scripts/check-javascript.sh` — pengecekan statis read-only (butuh `python3`).
