---
name: nodejs-standards
description: Standar pengembangan Node.js modern — ESM & struktur proyek, validasi konfigurasi, async/streams, HTTP server & graceful shutdown, keamanan (command/path injection, rahasia), logging terstruktur, dan pengujian dengan node:test. Gunakan saat menulis atau mereview API, CLI, worker, skrip server, package.json, atau memperbaiki bug/error Node.js.
---

# Node.js Standards & Best Practices

Standar untuk Node.js LTS modern (v22+): ESM, `node:*` built-ins, `node:test`, TypeScript opsional. Melengkapi `javascript-standards` dan `typescript-standards` untuk lingkungan server/CLI.

## Prinsip Inti

1. **ESM & modul eksplisit.** `"type": "module"`, `import`/`export`, ekstensi `.js` pada impor relatif (atau `.ts` bila menjalankan TypeScript native/stripping), satu tanggung jawab per modul.
2. **Jangan mem-blok event loop.** Hindari `fs.*Sync`, `crypto.*Sync`, JSON/loop berat di jalur permintaan; gunakan `node:fs/promises`, `node:stream`, dan `worker_threads` untuk beban CPU.
3. **Setiap operasi eksternal punya batas.** Timeout/`AbortSignal` pada `fetch`, query DB, dan panggilan eksternal; batasi ukuran body, konkurensi, dan retry agar satu dependensi lambat tidak menjatuhkan proses.
4. **Konfigurasi divalidasi saat startup.** Baca `process.env` di satu modul, validasi dengan Zod/Valibot, gagal cepat bila wajib tidak ada; tidak pernah membocorkan nilai rahasia ke log/respons.
5. **Aman terhadap input pengguna.** Validasi skema untuk body/query/params, hindari `exec` dengan string dinamis (`execFile`/`spawn` + array argumen), cegah *path traversal* dengan resolusi + cek prefix, dan terapkan prinsip least privilege.
6. **Lifecycle proses yang bersih.** Tangani `SIGTERM`/`SIGINT` untuk *graceful shutdown* (hentikan server, tunggu request selesai, tutup DB/pool), log error tak tertangani lalu keluar dengan kode bukan nol.
7. **Observabilitas & pengujian.** Logging terstruktur (JSON) dengan *request ID* tanpa PII/rahasia; uji dengan `node:test` + `node:assert/strict` dan integrasi pada batas HTTP/DB.

## Workflow Standar

### 1. Inspeksi dulu
Baca `package.json` (`type`, `engines`, scripts), `.nvmrc`, konfigurasi env (`.env.example`, bukan `.env`!), struktur `src/`, dan dependensi yang sudah ada. Jalankan `npm test` / `npm run lint` untuk kondisi awal.

### 2. Susun proyek & konfigurasi
```json
{
  "name": "my-service",
  "type": "module",
  "engines": { "node": ">=22" },
  "scripts": {
    "start": "node src/server.js",
    "dev": "node --watch --env-file=.env src/server.js",
    "test": "node --test",
    "lint": "eslint src"
  }
}
```
- Commit `package-lock.json` (atau lockfile manajer yang dipakai), `.env.example`, dan `.nvmrc`; **jangan** commit `.env`, `node_modules/`, atau kredensial (lihat `git-standards`).
- Validasi env saat startup:
  ```js
  import { z } from "zod";
  const Env = z.object({ PORT: z.coerce.number().int().positive().default(3000), DATABASE_URL: z.string().url() });
  export const env = Env.parse(process.env);
  ```
- Pisahkan `src/server.js` (entrypoint/lifecycle), `src/app.js` (rute/middleware, mudah diuji), `src/services/`, `src/repositories/`, `src/config/`.

Detail: `references/project-and-modules.md`.

### 3. Tulis async yang aman & responsif
```js
import { readFile } from "node:fs/promises";

export async function withTimeout(promise, ms) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(new Error("Timeout")), ms);
  try {
    return await promise;
  } finally {
    clearTimeout(timer);
  }
}
```
- Pakai API promise/`stream` untuk I/O; untuk file besar, gunakan `createReadStream`/`pipeline` daripada memuat seluruh isi ke memori.
- `fetch` selalu dengan `signal` + timeout; tangani `AbortError` sebagai alur normal.
- Beban CPU berat → `worker_threads` / `child_process.fork` / antrean terpisah; jangan mem-blok event loop server.
- Gunakan *connection pool* untuk DB (bukan membuka koneksi per request), dan tutup pool saat shutdown.

Detail: `references/async-http-and-performance.md`.

### 4. Bangun HTTP API yang tangguh
- Validasi input (body/query/params/header) dengan skema sebelum logika bisnis; kembalikan `400` untuk input invalid, `401`/`403` untuk auth, `404` untuk tidak ada, `409` konflik, `429` rate limit, `500` untuk error internal.
- **Jangan** mengirim `err.stack` atau detail internal ke klien; log di server, kembalikan pesan generik + kode referensi.
- Tetapkan body size limit, request timeout, CORS eksplisit (bukan `*` + kredensial), header keamanan (Helmet), dan rate limiting pada endpoint publik.
- Idempotency key untuk operasi pembayaran/penulisan yang bisa diulang klien; race condition dicegah dengan transaksi/kunci DB.

### 5. Terapkan lifecycle & observabilitas
```js
const server = app.listen(env.PORT);
function shutdown(signal) {
  logger.info({ signal }, "memulai graceful shutdown");
  server.close(async () => {
    await db.pool.end();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref(); // batas waktu paksa
}
process.on("SIGTERM", () => shutdown("SIGTERM"));
process.on("SIGINT", () => shutdown("SIGINT"));
process.on("unhandledRejection", (err) => { logger.error({ err }, "unhandled rejection"); process.exit(1); });
process.on("uncaughtException", (err) => { logger.error({ err }, "uncaught exception"); process.exit(1); });
```
- Logging JSON terstruktur dengan `requestId`, level, dan durasi; **jangan** log token, password, header `Authorization`, atau PII.
- Di container, tangani `SIGTERM` agar in-flight request selesai sebelum proses dihentikan.

Detail: `references/security-logging-and-testing.md`.

### 6. Verifikasi
```sh
sh .opencode/skills/nodejs-standards/scripts/check-nodejs.sh src/
npm test && npm run lint && npm audit --omit=dev   # bila tersedia
```
Tambahkan uji integrasi (HTTP + DB sementara/Testcontainers) dan uji jalur error/timeout/shutdown sebelum deploy.

### 7. Laporkan hasil
Ringkas perubahan (API/lifecycle/konfigurasi), hasil test/lint/audit, dan risiko operasional (mis. migrasi DB, env baru yang perlu diset, dependensi yang perlu diperbarui).

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Baca/tulis file | `node:fs/promises` (atau `node:stream` untuk file besar) |
| File besar / upload | `node:stream` + `stream/promises.pipeline` |
| Eksekusi program eksternal | `execFile`/`spawn` dengan **array argumen**, bukan `exec(string)` |
| Path dari input pengguna | `path.resolve(base, input)` + cek hasil tetap di dalam `base` |
| HTTP request eksternal | `fetch` + `AbortSignal.timeout(ms)` |
| Tunggu sebentar | `node:timers/promises.setTimeout` |
| ID / token acak | `node:crypto.randomUUID()` / `randomBytes()` |
| CPU-intensif | `worker_threads` / proses terpisah / antrean |
| Context lintas async (requestId) | `node:async_hooks.AsyncLocalStorage` |
| Konfigurasi | Validasi env sekali saat startup (Zod) |
| Tes bawaan | `node:test` + `node:assert/strict` |
| Shutdown container | `SIGTERM` → `server.close()` → tutup pool → `exit(0)` |

## Larangan Keras

- `child_process.exec`/`execSync` dengan string yang mengandung input pengguna (command injection); packaged `shell: true` tanpa kebutuhan mutlak dan validasi ketat.
- `fs.*Sync` / `crypto.*Sync` / komputasi berat di jalur request (mem-blok event loop; `readFileSync` hanya boleh saat startup/config).
- `eval`, `new Function`, `new Buffer()`, `require` di file ESM, atau `module.exports` bercampur `export`.
- Mengirim `err.stack`, detail query, atau konfigurasi internal ke respons HTTP; `console.log` yang membocorkan rahasia/PII.
- `process.env` dipakai langsung tanpa validasi; commit `.env` atau kredensial; CORS `*` bersama kredensial.
- `fetch`/query DB tanpa timeout atau pembatalan; `server.close()` tanpa batas waktu paksa saat shutdown.
- `catch {}` kosong, `process.exit()` mendadak di tengah request/handler pustaka (biarkan error naik & ditangani di entrypoint).
- Mengabaikan `unhandledRejection`/`uncaughtException` atau `npm audit` untuk kerentanan kritis.
- Menjalankan proses sebagai `root` di produksi tanpa alasan; memberikan izin FS/jaringan lebih luas dari kebutuhan.

## Referensi

- `references/project-and-modules.md` — ESM, `package.json`, TypeScript di Node, validasi env, struktur & dependensi.
- `references/async-http-and-performance.md` — event loop, streams, timeout/abort, HTTP server, pool, CPU-bound.
- `references/security-logging-and-testing.md` — command/path injection, rahasia, logging, graceful shutdown, `node:test`.
- `scripts/check-nodejs.sh` — pengecekan statis read-only (butuh `python3`).
