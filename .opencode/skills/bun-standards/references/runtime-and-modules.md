# Runtime, Modul & Toolchain Bun

## Bun vs Node: Pilih Secara Sadar

| Area | Bun | Catatan |
| --- | --- | --- |
| TypeScript/JSX | Didukung native (transpile + run langsung) | **Tidak** typecheck → tetap `bunx tsc --noEmit` |
| Modul | ESM & CJS interoperable | Tetap pilih `"type": "module"` + impor eksplisit |
| Env | `Bun.env` (juga `process.env`) | Pilih satu gaya; validasi dengan skema |
| HTTP | `Bun.serve` atau `node:http`/Hono/Elysia | `Bun.serve` cepat, tetapi API berbeda dari Express |
| File | `Bun.file`, `Bun.write` | `node:fs/promises` juga tersedia untuk kompatibilitas |
| SQLite | `bun:sqlite` bawaan | Prepared statement wajib |
| Proses | `Bun.spawn` (array), `Bun.$` (shell) | Hindari `Bun.$` pada input pengguna |
| Test | `bun:test` | Kompatibel sebagian dengan Jest |
| Package manager | `bun install`, `bun.lock` | Jangan campur lockfile manager lain |

Bila kode harus berjalan di **Node dan Bun**, pakai `node:*` yang stabil di keduanya dan jalankan test pada kedua runtime di CI; hindari addon native Node yang tidak didukung Bun.

## TypeScript di Bun

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "strict": true,
    "noEmit": true,
    "verbatimModuleSyntax": true,
    "types": ["bun-types"]
  }
}
```
- Tambahkan `@types/bun` (`bun add -d @types/bun`) agar tipe `Bun.*`, `bun:sqlite`, dan `bun:test` tersedia.
- Jalankan `bunx tsc --noEmit` di CI: Bun mengeksekusi TS dengan *type stripping*, sehingga error tipe **tidak** menghentikan `bun run`.
- Impor relatif: konsisten gunakan `.ts` (bun-native) atau `.js` (bila also dikompilasi `tsc`); jangan dicampur tanpa alasan.

## `bunfig.toml`

```toml
[test]
coverage = true
coverageThreshold = 0.8
preload = ["./test/setup.ts"]

[install]
frozenLockfile = true
```
- Simpan konfigurasi test/coverage/install yang konsisten di `bunfig.toml` agar perilaku lokal & CI sama.
- `preload` berguna untuk setup DB sementara, env test, atau mock global; jangan menyuntikkan rahasia produksi.
- `frozenLockfile = true` mencegah perubahan lockfile tak sengaja saat `bun install`.

## Package Manager & Lockfile

```sh
bun add zod
bun add -d @types/bun
bun install --frozen-lockfile
bunx tsc --noEmit
```
- Commit `bun.lock` (atau `bun.lockb` pada proyek lama) bersama `package.json`; **satu** package manager per repo.
- Di CI gunakan `bun install --frozen-lockfile`; jangan `bun install` biasa yang bisa memperbarui lockfile diam-diam.
- Audit dependensi (`bun pm` / `npm audit`) secara berkala; perbarui patch keamanan.
- Workspace monorepo: gunakan `[workspaces]` di `package.json` + `bun install`, dan jalankan skrip per paket dengan `bun run --filter`.

## Build & Distribusi

```sh
bun build src/index.ts --outdir dist --target bun
bun build src/index.ts --compile --outfile my-app
```
- `--target bun` untuk server Bun; `--target node`/`browser` bila menghasilkan artefak untuk runtime lain (sesuaikan API yang dipakai).
- `bun --compile` menghasilkan executable tunggal — praktis untuk CLI/distribusi, tetapi perhatikan ukuran & proses update.
- Untuk aplikasi HTTP produksi, umumnya lebih sederhana menjalankan `bun src/index.ts` di container dengan source + `bun.lock`, atau build sesuai kebutuhan deploy.
- Pastikan `.env`, kredensial, dan file privat **tidak** ter-embed/bundled ke artefak klien (bila `bun build` untuk browser, hanya `Bun.env` yang dipakai saat build boleh masuk, dan itu pun bukan rahasia).

## Struktur Proyek

```
src/
├── index.ts          # entrypoint: env, server, signal handler
├── app.ts            # handler/routing murni, mudah diuji tanpa listen
├── config/env.ts     # validasi Bun.env
├── db/               # inisialisasi bun:sqlite / migrasi / query
├── services/         # logika bisnis
└── lib/              # utilitas, logger, errors
test/
└── *.test.ts
bunfig.toml
bun.lock
```
Pisahkan *entrypoint* dari *app logic* agar `bun:test` dapat menguji handler lewat `server.fetch(...)` atau fungsi langsung tanpa binding port.
