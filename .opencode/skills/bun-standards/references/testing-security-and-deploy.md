# Pengujian, Keamanan & Deploy

## `bun:test`

```ts
import { describe, test, expect, mock, beforeEach } from "bun:test";
import { createApp } from "../src/app";

describe("POST /users", () => {
  test("menolak email tidak valid", async () => {
    const app = createApp({ users: mockUsers });
    const res = await app.fetch(new Request("http://localhost/users", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email: "bukan-email" }),
    }));
    expect(res.status).toBe(400);
  });
});
```
- Pisahkan `createApp()` / handler dari `Bun.serve()` agar test dapat memanggil `app.fetch(new Request(...))` tanpa membuka port atau mengikat DB produksi.
- Gunakan `describe`, `test`/`it`, `expect`, `mock`, `spyOn`, `beforeEach`/`afterEach` dari `bun:test`; uji **perilaku** (status code, payload, efek samping), bukan detail implementasi.
- Uji kasus tepi: body invalid/terlalu besar, auth gagal, upstream timeout, error DB, dan shutdown.
- Jalankan `bun test --coverage` dengan `coverageThreshold` di `bunfig.toml`; mock batas eksternal (HTTP/clock/DB sementara), bukan modul internal.

## Keamanan Khusus Bun

| Risiko | Praktik aman |
| --- | --- |
| Command injection | `Bun.spawn(["cmd", arg])`; hindari `Bun.$` / `shell: true` dengan input pengguna |
| SQL injection | `bun:sqlite` prepared statement + argumen; migrasi/DDL tidak mengandung input pengguna |
| Path traversal | `resolve(base, input)` + cek prefix + `realpath` bila perlu; nama file dari server |
| XSS / injeksi HTML | `Bun.HTML` / escaping; **jangan** menyisipkan HTML mentah dari input (lihat `html-standards`) |
| Password | `Bun.password.hash(password)` (argon2id) + `Bun.password.verify`; jangan SHA/MD5 |
| Token/ID acak | `crypto.randomUUID()` / `crypto.getRandomValues()` / `Bun.randomUUIDv7()` |
| Rahasia | `Bun.env` tervalidasi, secret manager di produksi, tidak di log/respons/bundle klien |
| DoS request | `maxRequestBodySize`, `idleTimeout`, rate limit, ukuran pesan websocket, batas konkurensi |
| Kredensial default | Jangan `hostname: "0.0.0.0"` tanpa kontrol akses di jaringan publik; batasi origin CORS |

## CI & Reproduktivitas

```yaml
# .github/workflows/ci.yml (contoh langkah inti)
steps:
  - uses: oven-sh/setup-bun@v2
  - run: bun install --frozen-lockfile
  - run: bunx tsc --noEmit
  - run: bun test --coverage
  - run: sh .opencode/skills/bun-standards/scripts/check-bun.sh src/
```
- Selalu `bun install --frozen-lockfile` di CI agar `bun.lock` tidak berubah diam-diam; commit `bun.lock`.
- Jalankan **keduanya** `bun test` dan `bunx tsc --noEmit` (transpilasi Bun tidak menggantikan typecheck).
- Bila target produksi juga Node, jalankan test di Node pada CI dan hindari API `Bun.*` pada kode bersama.

## Deploy (Docker / Container)

```dockerfile
FROM oven/bun:1-alpine
WORKDIR /app
COPY package.json bun.lock ./
RUN bun install --frozen-lockfile --production
COPY . .
ENV NODE_ENV=production
EXPOSE 3000
CMD ["bun", "src/index.ts"]
```
- Jalankan sebagai user non-root; jangan menyalin `.env` atau kunci privat ke image.
- Kirim `SIGTERM` ke proses Bun dan pastikan handler memanggil `server.stop(true)` + menutup DB; atur `STOPSIGNAL SIGTERM` / grace period container.
- Untuk `bun --compile`, bangun di stage terpisah dan salin hanya executable + aset yang dibutuhkan.
- Pantau health check (`/health`), log JSON, metrik latensi/error, dan penggunaan memori/DB di produksi.

## Checklist Review Bun

- [ ] ESM, `tsconfig.json` strict + `@types/bun`, `bunx tsc --noEmit` lolos.
- [ ] `Bun.env` divalidasi sekali saat startup; `.env` tidak ter-commit; tidak ada rahasia di kode/log/bundle.
- [ ] `Bun.serve` punya `maxRequestBodySize`, `idleTimeout`, `error`; tidak membocorkan stack.
- [ ] Query `bun:sqlite` parameterized + WAL + `db.close()`; path file dicek prefix-nya.
- [ ] Proses eksternal pakai `Bun.spawn` array argumen (tanpa `Bun.$` untuk input pengguna).
- [ ] `SIGTERM` → `server.stop(true)` + tutup resource + batas waktu paksa.
- [ ] `bun test --coverage`, `bun install --frozen-lockfile`, dan `sh ../scripts/check-bun.sh src/` lolos.
