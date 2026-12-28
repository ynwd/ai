# Keamanan, Logging, Lifecycle & Pengujian

## Keamanan Input & Sistem

### Command Injection
```js
import { execFile } from "node:child_process";
import { promisify } from "node:util";
const execFileAsync = promisify(execFile);

// AMAN: argumen sebagai array, tanpa shell
await execFileAsync("git", ["status", "--short", safeRepoPath]);
```
- **Dilarang** `exec`/`execSync` dengan string yang mengandung input pengguna; jangan `shell: true` kecuali benar-benar diperlukan dan input divalidasi ketat terhadap allowlist.
- Validasi argumen (karakter yang diizinkan, panjang, enumerasi) sebelum diteruskan ke proses eksternal.

### Path Traversal
```js
import { resolve, sep } from "node:path";

function safeResolve(baseDir, userPath) {
  const base = resolve(baseDir);
  const target = resolve(base, userPath);
  if (target !== base && !target.startsWith(base + sep)) {
    throw new Error("Path di luar direktori yang diizinkan");
  }
  return target;
}
```
- Jangan `path.join(base, req.params.file)` lalu langsung `readFile`; cek hasil resolusi tetap berada di dalam `base` (hati-hati untuk symlink bila needed: `realpath`).
- Batasi ukuran file/upload dan tipe MIME; simpan dengan nama yang dihasilkan server, bukan nama asli pengguna.

### Rahasia & Permissions
- Rahasia (DB password, API key, signing key) dari env/secret manager, **bukan** hardcode, file `.env` ter-commit, atau log.
- Gunakan `crypto.randomUUID()`/`randomBytes()` untuk token & ID sensitif; hash password dengan Argon2/bcrypt/scrypt (bukan SHA/MD5), bandingkan token dengan `timingSafeEqual`.
- CORS allowlist eksplisit (jangan `origin: "*"` bersama `credentials: true`); terapkan Helmet, rate limiting, CSRF bila memakai cookie sesi, dan validasi `Content-Type`.
- Jalankan proses dengan user non-root dan filesystem/izin jaringan seminimal mungkin di produksi.
- Periksa `npm audit --omit=dev` secara berkala; perbarui patch keamanan.

## Logging & Error Handling

```js
logger.info({ requestId: req.id, method: req.method, path: req.path, durationMs }, "request selesai");
logger.error({ requestId: req.id, err: { name: err.name, message: err.message } }, "gagal memproses request");
```
- Format **JSON terstruktur** dengan level, timestamp, `requestId`, dan konteks; gunakan `AsyncLocalStorage` untuk membawa `requestId` lintas async call.
- **Jangan** log `Authorization`, `Cookie`, password, token, nomor kartu, atau PII; *redact* secara default.
- Error handler terpusat di HTTP: log detail di server, kembalikan `{ error: "Internal Server Error", requestId }` dengan status `500` — **tidak pernah** `err.stack`.
- Bedakan `NotFoundError`/`ValidationError` (4xx, aman ditampilkan) dari error internal (5xx, disamarkan).
- Di entrypoint, pasang handler `uncaughtException` & `unhandledRejection`: log lalu `process.exit(1)` dan biarkan orchestrator me-restart; jangan menelan atau melanjutkan dalam state tidak konsisten.

## Graceful Shutdown

```js
function createShutdown(server, closeResources, logger) {
  let closing = false;
  return (signal) => {
    if (closing) return;
    closing = true;
    logger.info({ signal }, "shutdown dimulai");
    const force = setTimeout(() => {
      logger.error("shutdown timeout, paksa keluar");
      process.exit(1);
    }, 10_000);
    force.unref();
    server.close(async (err) => {
      try { await closeResources(); } catch (e) { logger.error({ err: e }, "gagal menutup resource"); }
      clearTimeout(force);
      process.exit(err ? 1 : 0);
    });
  };
}
```
- Tangani `SIGTERM` & `SIGINT`: hentikan penerimaan request baru (`server.close`), tunggu in-flight selesai, tutup pool DB/queue/stream, lalu keluar dengan kode `0`.
- Batas waktu paksa (~10–30 detik) mencegah proses menggantung selamanya; sesuaikan dengan timeout upstream/container termination grace period.
- Hentikan interval/cron/worker yang masih berjalan saat shutdown.

## Pengujian

```js
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import { safeResolve } from "../src/lib/path.js";

describe("safeResolve", () => {
  test("menolak path di luar base", () => {
    assert.throws(() => safeResolve("/data/files", "../../etc/passwd"), /di luar direktori/);
  });
});
```
- **Unit test**: `node:test` + `node:assert/strict` (tanpa dependency tambahan); uji fungsi murni, validasi skema, dan kasus tepi (`null`, empty, batas panjang, error).
- **Integration test**: jalankan `app` pada port ephemeral (`app.listen(0)`) + `fetch`/Supertest, dan DB/Redis sementara (Testcontainers atau SQLite in-memory bila kompatibel); uji status code, validasi input, dan jalur error.
- Mock batas eksternal (upstream HTTP, clock, queue), bukan modul internal; uji timeout/abort dan retry.
- Tambahkan uji shutdown & start-up gagal (env wajib hilang → fail fast).
- Jalankan `node --test` di CI bersama lint & `npm audit`; integrasikan dengan `git-standards` sebelum commit.

## Checklist Review Node.js

- [ ] ESM konsisten, `node:` prefix, impor relatif ber-ekstensi, tanpa side effect saat import.
- [ ] Env divalidasi saat startup; `.env` tidak ter-commit; tidak ada rahasia di kode/log.
- [ ] Tidak ada `*Sync`/komputasi berat di jalur request; file besar pakai stream.
- [ ] Semua fetch/query punya timeout & AbortSignal; pool dibuka/tutup dengan benar.
- [ ] Input divalidasi; `execFile`/`spawn` array argumen; path dicek prefix-nya.
- [ ] Error handler terpusat tanpa membocorkan stack; logging JSON tanpa PII.
- [ ] `SIGTERM`/`SIGINT` → graceful shutdown + batas waktu paksa.
- [ ] `node --test`, lint, dan `npm audit --omit=dev` lolos; `sh ../scripts/check-nodejs.sh src/` tanpa error.
