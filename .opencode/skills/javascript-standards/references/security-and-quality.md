# Keamanan, Kualitas & Pengujian

## XSS & DOM Sinks

| Sink berisiko | Praktik aman |
| --- | --- |
| `el.innerHTML = data` | `el.textContent = data` atau buat node dengan `createElement`/`createTextNode` |
| `insertAdjacentHTML`, `document.write` | Hindari; bila HTML kaya diperlukan, sanitasi dengan DOMPurify + allowlist ketat |
| `a.href = url` / `fetch(url)` | Validasi protokol (`https:`/`http:`) & origin; tolak `javascript:`, `data:text/html` |
| `el.setAttribute("style", value)` | Hindari string CSS dari pengguna; pakai kelas/token atau allowlist properti |
| `window.location = url` | Validasi URL terhadap origin yang diizinkan (mencegah open redirect/phishing) |
| `postMessage` | Selalu cek `event.origin`, dan tentukan `targetOrigin` eksplisit (bukan `"*"`) |

```js
function isSafeHttpUrl(raw) {
  try {
    const url = new URL(raw, window.location.origin);
    return url.protocol === "https:" || url.protocol === "http:";
  } catch {
    return false;
  }
}
```

## Eksekusi Kode & Prototype

- **Dilarang** `eval()`, `new Function()`, `setTimeout("...")`, `setInterval("...")` — membutuhkan CSP `'unsafe-eval'` dan membuka celah injeksi kode.
- Jangan menggabungkan objek yang berasal dari input tak tepercaya langsung ke objek aplikasi: kunci `__proto__`, `constructor`, `prototype` dapat memicu *prototype pollution*. gunakan `Object.create(null)` untuk lookup, `Object.hasOwn(obj, key)`, atau validasi skema (mis. Zod) sebelum dipakai.
- Angular/express/Node: hindari `child_process.exec` dengan string yang mengandung input pengguna; pakai `execFile`/`spawn` dengan array argumen.
- Untuk token/ID/KSA acak, pakai `crypto.randomUUID()` atau `crypto.getRandomValues()` (browser & Node modern), bukan `Math.random()`.

## Rahasia & Konfigurasi

- Kunci API, token, dan password **hanya** di sisi server melalui environment variable / secret manager; jangan pernah di-bundle klien, `window.__CONFIG__`, komentar, atau log.
- Baca `process.env` di satu modul konfigurasi, validasi keberadaannya saat startup, dan **jangan** mencetak nilainya.
- Batasi CORS ke origin yang diketahui; jangan `Access-Control-Allow-Origin: *` bersama kredensial.
- Aktifkan header keamanan di server: `Content-Security-Policy`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, dan `Strict-Transport-Security` (lihat juga `html-standards`/`css-standards` untuk implikasi CSP pada markup & style).
- Bila rahasia terlanjur masuk ke Git: **rotasi dulu**, baru perbaiki riwayat (lihat `git-standards/references/safety-recovery.md`).

## Validasi & Logging

- Perlakukan semua data dari form, URL/query, header, API, WebSocket, dan storage sebagai tak tepercaya: validasi tipe, panjang, rentang, dan format sebelum dipakai (skema > pengecekan ad-hoc).
- Encode nilai saat membangun HTML/URL/SQL; untuk database gunakan *parameterized query* / ORM, jangan konkatenasi string SQL.
- Log cukup untuk diagnosis (event, ID, status, stack di server), **tanpa** token, password, header `Authorization`, atau data pribadi.
- Di klien, hapus `console.log`/`console.debug` sebelum rilis; gunakan logger terkonfigurasi dengan level bila perlu.

## Kualitas: Lint, Format & Tes

- Jalankan ESLint + Prettier (atau tooling proyek) pada perubahan; aturan yang melarang `var`, `eval`, `no-unused-vars`, `eqeqeq`, `no-constant-condition` sebaiknya aktif.
- Tes unit untuk logika murni & kasus tepi (`0`, `""`, `null`, array kosong, error jaringan, abort).
- Tes integrasi untuk batas sistem: handler HTTP, interaksi DOM, dan alur async dengan mock/timeout.
- Uji manual jalur error & pembatalan: apa yang terjadi saat request gagal, lambat, atau diabaikan pengguna?
- Sebelum commit, jalankan `sh .opencode/skills/javascript-standards/scripts/check-javascript.sh <paths>` lalu verifikasi sesuai `git-standards`.

## Dependensi

- Sebelum menambah paket, evaluasi kebutuhan, ukuran, pemeliharaan, dan lisensi; hindari dependensi untuk fungsi satu baris yang sudah ada di platform.
- Kunci versi dengan lockfile (`package-lock.json`/`pnpm-lock.yaml`/`yarn.lock`) dan commit lockfile bersama `package.json`.
- Perbarui dependensi secara berkala; periksa advisory keamanan (`npm audit`) dan jangan mengabaikan patch keamanan tanpa alasan tertulis.
- Hindari skrip `postinstall` dari sumber tak dikenal; pahami izin yang dibutuhkan tiap paket.

## Checklist Review JavaScript

- [ ] `const`/`let`, `===`, tanpa `var`/`eval`/`debugger`/`console.log` tersisa.
- [ ] Async punya penanganan error, cek `res.ok`, dan pembatalan/timeout bila bisa menggantung.
- [ ] Event listener, timer, dan observer punya jalur pembersihan.
- [ ] Tidak ada input tak tepercaya ke `innerHTML`, `href`, `eval`, atau objek proto.
- [ ] Tidak ada rahasia di source/log; validasi data dari luar.
- [ ] Lint, format, dan tes relevan lolos.
- [ ] `sh ../scripts/check-javascript.sh <paths>` lolos tanpa error.
