# Async, HTTP & Performa

## Event Loop & I/O Non-Blocking

- Jalur request **tidak boleh** memanggil `readFileSync`, `writeFileSync`, `existsSync`, `statSync`, `crypto.pbkdf2Sync`, `zlib.*Sync`, atau loop/JSON parsing sangat besar secara sinkron.
- Gunakan `node:fs/promises` (`await readFile`) atau `node:stream` + `pipeline` untuk file besar:
  ```js
  import { createReadStream, createWriteStream } from "node:fs";
  import { pipeline } from "node:stream/promises";

  await pipeline(createReadStream(src), createWriteStream(dst));
  ```
- Hindari `await` berurutan pada operasi independen; pakai `Promise.all`, atau `Promise.allSettled` bila sebagian kegagalan ditoleransi. Batasi konkurensi bila jumlah operasi besar (jangan `Promise.all` 10.000 request sekaligus).
- Selalu `await` promise; jangan membiarkan *floating promise* (memicu `unhandledRejection`).
- Bersihkan timer/listener/stream; gunakan `AbortController` untuk membatalkan operasi saat klien memutuskan.

## Timeout & Ketahanan Eksternal

```js
async function callExternal(url, { timeoutMs = 3000, signal } = {}) {
  const res = await fetch(url, {
    signal: signal ? AbortSignal.any([signal, AbortSignal.timeout(timeoutMs)]) : AbortSignal.timeout(timeoutMs),
  });
  if (!res.ok) throw new Error(`Upstream HTTP ${res.status}`);
  return res.json();
}
```
- Setiap `fetch`/query DB/akses cache punya timeout & strategi retry (dengan *exponential backoff* + *jitter*, hanya untuk error transient, dan idempotent).
- Gunakan circuit breaker / bulkhead bila satu upstream rentan lambat agar tidak memenuhi event loop/connection pool.
- Pertimbangkan `server.requestTimeout`, `server.headersTimeout`, dan `server.keepAliveTimeout` yang wajar (mis. 30–60 detik) agar koneksi menggantung tidak menumpuk.

## HTTP Server & API

```js
import express from "express"; // atau Fastify / Hono / node:http

const app = express();
app.use(express.json({ limit: "1mb" }));
app.use((req, res, next) => { req.id = crypto.randomUUID(); next(); });

app.get("/users/:id", async (req, res, next) => {
  try {
    const parsed = IdSchema.safeParse(req.params.id);
    if (!parsed.success) return res.status(400).json({ error: "ID tidak valid" });
    const user = await service.getUser(parsed.data);
    if (!user) return res.status(404).json({ error: "Tidak ditemukan" });
    return res.json(user);
  } catch (err) {
    next(err); // error handler terpusat, jangan res.send(err.stack)
  }
});
```

Praktik:
- Validasi **semua** input (params, query, body, header) dengan skema; jangan mempercayai `req.body` mentah.
- Status code konsisten: `200/201/204`, `400` invalid, `401` belum auth, `403` tidak berwenang, `404` tidak ada, `409` konflik, `422` validasi domain, `429` rate limit, `500/503` server.
- Error handler terpusat: log detail di server (dengan `requestId`), kembalikan payload generik ke klien; jangan membocorkan stack/SQL/internal host.
- Header keamanan (Helmet), CORS allowlist eksplisit, kompresi, dan rate limiting pada endpoint publik.
- Idempotency key untuk operasi tulis yang dapat diulang (mis. pembayaran); gunakan transaksi/kunci DB untuk mencegah race condition.
- Pagination berbasis cursor untuk daftar besar; hindari `OFFSET` besar dan pengembalian seluruh dataset.

## Database & Resource Pool

- Gunakan *connection pool* (pg, mysql2, Prisma, Drizzle) dengan batas yang jelas; buka sekali saat startup, tutup saat shutdown.
- Query parametris/ORM — **jangan** menggabungkan input pengguna ke string SQL.
- Indeks kolom yang dipakai filter/sort; pantau *slow query* dan jumlah koneksi aktif.
- Cache dengan invalidasi/TTL yang jelas; jangan menyimpan rahasia atau data sensitif di cache tanpa enkripsi/isolasi.

## CPU-Intensive & Skala

- Komputasi berat (image processing, hashing besar, analitik, ML) → `worker_threads`, `child_process.fork`, atau antrean pekerja terpisah (BullMQ/SQS), bukan di event loop HTTP.
- Gunakan `AsyncLocalStorage` untuk membawa `requestId`/konteks pengguna lintas `await` tanpa meneruskan parameter di setiap fungsi.
- Untuk memanfaatkan banyak core, jalankan beberapa proses dengan cluster/manager proses (PM2, Node cluster, atau beberapa replica container) daripada satu proses yang over-parallel.
- Profil dengan `node --cpu-prof`, `node --heap-prof`, atau ` clinic`/`0x` sebelum optimasi; ukur latensi p95/p99 dan *heap* di bawah beban nyata.
