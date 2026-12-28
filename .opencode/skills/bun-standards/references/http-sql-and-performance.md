# HTTP, SQLite, File, Proses & Performa

## `Bun.serve`

```ts
const server = Bun.serve({
  port: env.PORT,
  hostname: env.HOST ?? "0.0.0.0",
  maxRequestBodySize: 1_000_000, // 1 MB
  idleTimeout: 30,               // detik
  async fetch(req, server) {
    const url = new URL(req.url);
    if (url.pathname === "/health") return Response.json({ ok: true });
    try {
      return await handleRequest(req, url, server);
    } catch (err) {
      logger.error({ err }, "request gagal");
      return Response.json({ error: "Internal Server Error" }, { status: 500 });
    }
  },
  error(err) {
    logger.error({ err }, "error server");
    return new Response("Internal Server Error", { status: 500 });
  },
});
```

- **Wajib** tetapkan `maxRequestBodySize` (mencegah OOM oleh upload besar) dan `idleTimeout`/`requestTimeout` (mencegah koneksi menggantung).
- Selalu sediakan `error` handler; jangan mengembalikan `err.message`/`err.stack` atau detail internal ke klien.
- Validasi method, path, query, header, dan body dengan skema sebelum logika bisnis; gunakan status code yang tepat (`400`, `401`, `403`, `404`, `409`, `429`, `500`).
- Override `req` dengan `AbortSignal` bila klien memutus; teruskan `req.signal` ke `fetch`/operasi panjang bila mendukung.
- Websocket: batasi ukuran pesan (`maxPayloadLength`) dan autentikasi saat upgrade; tutup koneksi idle.
- CORS allowlist eksplisit, header keamanan, dan rate limiting pada endpoint publik (Bun tidak menambahkannya otomatis).

## Streaming & I/O File

```ts
// Streaming response tanpa memuat seluruh file ke memori
const file = Bun.file(safePath);
return new Response(file.stream(), {
  headers: { "Content-Type": file.type, "Content-Length": String(file.size) },
});

// Tulis atomik sederhana untuk file kecil
await Bun.write(safePath, JSON.stringify(payload));
```

- Gunakan `Bun.file(path).stream()` / `ReadableStream` untuk file besar atau download; hindari `await file.text()` pada file berukuran tidak terbatas.
- `Bun.file`/`Bun.write` sangat cepat, tetapi tetap **validasi path** dari input pengguna:
  ```ts
  const base = resolve(UPLOAD_DIR);
  const target = resolve(base, userFilename);
  if (target !== base && !target.startsWith(base + sep)) throw new Error("Path tidak diizinkan");
  ```
- Simpan file upload dengan nama yang di-generate server, batasi ukuran & tipe, dan jangan mengeksekusi/serve file sebagai script dari direktori upload.

## `bun:sqlite`

```ts
import { Database } from "bun:sqlite";

const db = new Database(env.DB_PATH);
db.exec("PRAGMA journal_mode = WAL;");
db.exec("PRAGMA foreign_keys = ON;");
db.exec("PRAGMA busy_timeout = 5000;");

type UserRow = { id: string; email: string };
const findById = db.query<UserRow, [string]>("SELECT id, email FROM users WHERE id = ?");
const insert = db.query("INSERT INTO users (id, email) VALUES (?, ?)");

findById.get(userId);      // satu baris atau null
insert.run(crypto.randomUUID(), email);
```
- **Wajib parameterized query** (`?` / `$name` + argumen); jangan pernah menggabungkan input pengguna ke string SQL (`db.query(\`... ${input}\`)`).
- Aktifkan `WAL`, `foreign_keys`, dan `busy_timeout`; gunakan transaksi (`db.transaction(() => { ... })()`) untuk operasi multi-tulis yang harus atomik.
- Indeks kolom filter/sort; pantau query lambat; `db.close()` saat shutdown.
- Untuk Postgres/MySQL, pakai driver yang didukung Bun (`postgres.js`, `drizzle-orm`, `Prisma` sesuai dukungan runtime) dengan pool & parameterized query, dan uji kompatibilitas di Bun.

## `Bun.spawn` & Proses Eksternal

```ts
const proc = Bun.spawn(["git", "status", "--short", safeRepoPath], {
  stdout: "pipe",
  stderr: "pipe",
  env: { ...Bun.env },
});
const stdout = await new Response(proc.stdout).text();
const exitCode = await proc.exited;
if (exitCode !== 0) throw new Error(`git gagal: ${exitCode}`);
```
- Selalu **array argumen**, tanpa `shell: true`; **hindari `Bun.$`** untuk input yang berasal dari pengguna/API (risiko command injection).
- Baca stdout/stderr secara streaming untuk output besar agar buffer tidak penuh; selalu `await proc.exited` dan tangani exit code/timeout.
- Batasi waktu proses (`Bun.sleep` + `proc.kill()`) agar proses anak tidak menggantung selamanya.

## Performa & Concurrency

- Event Loop: jangan loop CPU berat, regex katastropik, atau JSON parsing dataset besar di handler `fetch` secara berulang; pindahkan ke worker proses/antrean bila berat.
- `fetch` eksternal: `signal: AbortSignal.timeout(ms)` + retry backoff hanya untuk error transient & operasi idempotent.
- Pakai `Bun.sleep(ms)` untuk jeda async (bukan busy-wait); hindari `Bun.gc()` di jalur request (hanya untuk diagnostik/control memori sadar).
- Pertahankan koneksi DB/HTTP reusable (pool), tutup saat shutdown.
- Ukur sebelum optimasi: `bun --cpu-prof` / `bun --heap-prof` atau metrik latensi p95/p99 di beban nyata.

## Graceful Shutdown

```ts
process.on("SIGTERM", async () => {
  logger.info("shutdown dimulai");
  server.stop(true); // tunggu request aktif selesai
  db.close();
  process.exit(0);
});
```
Tambahkan batas waktu paksa (`setTimeout(() => process.exit(1), 10_000).unref()`) agar proses tidak menggantung bila ada request yang tidak pernah selesai. Sesuaikan dengan `terminationGracePeriodSeconds` / `STOPSIGNAL` container.
