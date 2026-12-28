---
name: bun-standards
description: Standar pengembangan Bun — API Bun (Bun.serve, Bun.file, Bun.spawn, bun:sqlite, Bun.password), ESM & TypeScript native, bun:test, package manager & bun.lock, build/deploy, serta keamanan dan graceful shutdown. Gunakan saat menulis/mereview server, skrip, test, atau konfigurasi yang berjalan di Bun.
---

# Bun Standards & Best Practices

Standar untuk **Bun 1.x** sebagai runtime, package manager, bundler, dan test runner. Bun kompatibel dengan banyak API Node, tetapi memiliki perbedaan penting — jangan mengasumsikan perilaku identik tanpa pengujian. Melengkapi `nodejs-standards`, `typescript-standards`, dan `javascript-standards`.

## Prinsip Inti

1. **ESM & TypeScript native, tetap typecheck.** Bun men-transpile TS/JSX tanpa alat tambahan, tetapi **tidak** melakukan pemeriksaan tipe: jalankan `tsc --noEmit` tetap wajib. Pakai `"type": "module"`, impor relatif dengan ekstensi `.ts`/`.js` sesuai konvensi proyek.
2. **Gunakan API Bun secara sadar, bukan campur sembarangan.** `Bun.serve`, `Bun.file`, `Bun.write`, `Bun.spawn`, `bun:sqlite`, `Bun.password`, `Bun.env` bila proyek memang Bun-only; bila harus lintas runtime (Node + Bun), pakai `node:*` yang didukung keduanya dan uji di target runtime.
3. **Validasi konfigurasi & input.** `Bun.env` tetap string tak tervalidasi — validasi sekali saat startup (Zod/Valibot); validasi body/query/params `Bun.serve` sebelum dipakai.
4. **Aman dari shell & SQL injection.** `Bun.spawn` dengan **array argumen**, hindari `Bun.$` untuk input pengguna; query `bun:sqlite` **wajib** parameterized (`.query(...).all(...)`), jangan interpolasi string SQL.
5. **Batasi server & bersihkan resource.** `Bun.serve` perlu `maxRequestBodySize`, `idleTimeout`/`requestTimeout`, dan handler `error`; tutup DB/pool dan panggil `server.stop(true)` saat `SIGTERM`/`SIGINT`.
6. **Lockfile & build reproduktif.** Commit `bun.lock`, gunakan `bun install --frozen-lockfile` di CI, dan hasilkan artefak produksi dengan `bun build` / `bun --compile` atau jalankan langsung dari source yang sudah divalidasi.
7. **Uji dengan `bun:test` + cek kompatibilitas.** `bun test --coverage` untuk unit/integrasi, `tsc --noEmit` untuk tipe, dan uji pada runtime/OS target deploy.

## Workflow Standar

### 1. Inspeksi dulu
Cek `package.json` (`type`, `scripts`, dependensi), `bun.lock`/`bun.lockb`, `bunfig.toml`, `tsconfig.json`, dan apakah target deploy Bun-only atau perlu kompatibel dengan Node. Jalankan `bun test` dan `bunx tsc --noEmit` untuk kondisi awal.

### 2. Konfigurasi proyek & env
```json
{
  "name": "orders-api",
  "type": "module",
  "scripts": {
    "dev": "bun --watch src/index.ts",
    "start": "bun src/index.ts",
    "test": "bun test",
    "typecheck": "tsc --noEmit"
  }
}
```
- Pilih satu package manager per repo (jangan mencampur `bun install` dan `npm install` yang menghasilkan lockfile berbeda); commit tepat satu lockfile (`bun.lock`).
- Validasi `Bun.env` di satu modul:
  ```ts
  import { z } from "zod";
  export const env = z.object({
    PORT: z.coerce.number().int().positive().default(3000),
    DATABASE_URL: z.string().url(),
  }).parse(Bun.env);
  ```
- Sediakan `.env.example` tanpa nilai asli; `.env` masuk `.gitignore` (lihat `git-standards`).

Detail: `references/runtime-and-modules.md`.

### 3. Bangun HTTP server yang tangguh
```ts
import { z } from "zod";

const server = Bun.serve({
  port: env.PORT,
  maxRequestBodySize: 1_000_000,
  idleTimeout: 30,
  async fetch(req) {
    const url = new URL(req.url);
    if (url.pathname === "/health") return Response.json({ ok: true });
    if (url.pathname !== "/users" || req.method !== "POST") {
      return Response.json({ error: "Not found" }, { status: 404 });
    }
    let body: unknown;
    try { body = await req.json(); } catch { return Response.json({ error: "JSON tidak valid" }, { status: 400 }); }
    const parsed = CreateUserSchema.safeParse(body);
    if (!parsed.success) return Response.json({ error: "Input tidak valid" }, { status: 400 });
    return Response.json(await createUser(parsed.data), { status: 201 });
  },
  error(err) {
    console.error(JSON.stringify({ err: err.message }));
    return new Response("Internal Server Error", { status: 500 });
  },
});

process.on("SIGTERM", () => { server.stop(true); db.close(); });
```
- Tetapkan `maxRequestBodySize`, `idleTimeout`/`requestTimeout`, dan `error`; jangan mengembalikan `err.stack` ke klien.
- `fetch` handler tidak boleh mem-blok event loop; gunakan stream (`new Response(ReadableStream)`) untuk payload besar dan `AbortSignal.timeout()` untuk panggilan eksternal.
- Graceful shutdown: `server.stop(true)` menunggu request aktif selesai, lalu tutup DB/pool dan keluar bersih.

Detail: `references/http-sql-and-performance.md`.

### 4. Akses data & proses eksternal dengan aman
```ts
import { Database } from "bun:sqlite";

const db = new Database("app.db");
db.exec("PRAGMA journal_mode = WAL;");
const getUser = db.query<User, [string]>("SELECT id, email FROM users WHERE id = ?");
const row = getUser.get(id); // parameterized, bukan interpolasi

const proc = Bun.spawn(["git", "status", "--short", safeRepoPath], {
  stdout: "pipe",
  stderr: "pipe",
});
const out = await new Response(proc.stdout).text();
await proc.exited;
```
- `bun:sqlite` selalu pakai placeholder `?`/`$param` + argumen; aktifkan WAL untuk konkurensi baca, tutup `db.close()` saat shutdown.
- `Bun.spawn` dengan array argumen; **jangan** `Bun.$` / `shell: true` pada input pengguna.
- `Bun.file`/`Bun.write` untuk file; cek *path traversal* dengan `resolve` + prefix sebelum membaca path dari pengguna.
- Hash password dengan `Bun.password.hash(password)` (argon2id default) dan verifikasi `Bun.password.verify`; token/ID pakai `crypto.randomUUID()`/`Bun.randomUUIDv7()`.

### 5. Uji & verifikasi
```sh
sh .opencode/skills/bun-standards/scripts/check-bun.sh src/
bun test --coverage && bunx tsc --noEmit && bun install --frozen-lockfile
```
- `bun:test` mendukung `describe`/`test`/`expect`/`mock`/`spyOn` dan kompatibel dengan sebagian besar Jest API; uji handler HTTP lewat `server.fetch(new Request(...))` tanpa membuka port nyata.
- Uji jalur error, body terlalu besar, timeout, dan shutdown; pastikan tidak ada dependensi Node-native yang gagal di target Bun bila deploy lintas runtime.

### 6. Laporkan hasil
Ringkas perubahan (API/DB/konfigurasi), hasil `bun test`/`tsc`/`bun install --frozen-lockfile`, dan catatan kompatibilitas/runtime yang perlu diperhatikan saat deploy.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| HTTP server Bun-only | `Bun.serve({ fetch, error, maxRequestBodySize, idleTimeout })` |
| Baca/tulis file cepat | `Bun.file(path).text()` / `Bun.write(path, data)` |
| File besar / streaming | `ReadableStream` / `Bun.file(path).stream()` |
| SQLite bawaan | `bun:sqlite` + prepared statement parameterized + WAL |
| Proses eksternal aman | `Bun.spawn(["cmd", arg])` (tanpa shell) |
| Hash password | `Bun.password.hash()` / `Bun.password.verify()` |
| Env | `Bun.env` divalidasi Zod sekali saat startup |
| Tunggu tanpa busy-loop | `Bun.sleep(ms)` |
| Tes | `bun:test` (`bun test --coverage`) |
| Typecheck | `bunx tsc --noEmit` (Bun tidak mengecek tipe) |
| Install di CI | `bun install --frozen-lockfile` |
| Build/artefak | `bun build` atau `bun --compile` |
| Graceful shutdown | `server.stop(true)` + tutup DB + tangani `SIGTERM` |

## Larangan Keras

- `Bun.$` / `Bun.spawn` dengan string perintah atau `shell: true` yang mengandung input pengguna (command injection).
- Interpolasi/konkatenasi input pengguna ke SQL `db.query(...)` / `db.exec(...)` (wajib parameterized).
- `eval`, `new Function`, rahasia/hardcoded API key, atau `console.log` yang membocorkan token/PII.
- `Bun.serve` tanpa batas ukuran body/timeout/handler `error`, atau mengembalikan `err.stack` ke klien.
- `Bun.file(path)` / `Bun.write(path)` dengan path dari pengguna tanpa pengecekan tetap berada di direktori yang diizinkan.
- Mengandalkan transpilasi Bun sebagai pengganti `tsc --noEmit`; mencampur lockfile npm/yarn/pnpm dengan `bun.lock` dalam satu repo.
- `bun install` tanpa `--frozen-lockfile` di CI; `process.exit()` mendadak tanpa `server.stop(true)`/penutupan DB.
- Mengasumsikan kompatibilitas penuh API Node (terutama addon native, `node:cluster`, perilaku `node:worker_threads`) tanpa pengujian di Bun.

## Referensi

- `references/runtime-and-modules.md` — perbedaan Bun vs Node, TS/JSX native, `Bun.env`, `bunfig.toml`, package manager, build.
- `references/http-sql-and-performance.md` — `Bun.serve`, streaming, `bun:sqlite`, `Bun.file`, `Bun.spawn`, performa & shutdown.
- `references/testing-security-and-deploy.md` — `bun:test`, keamanan (shell/SQL/path/rahasia), CI, Docker & checklist rilis.
- `scripts/check-bun.sh` — pengecekan statis read-only khusus Bun (butuh `python3`).
