# Proyek, Modul & Konfigurasi

## ESM sebagai Default

```js
// src/users/service.js
import { readFile } from "node:fs/promises";
import { z } from "zod";
import { UserRepository } from "./repository.js"; // ekstensi .js wajib di Node ESM

export async function getUser(id) { /* ... */ }
```

- `"type": "module"` di `package.json`; relative import menyertakan ekstensi `.js` (file `.js` bukan `.ts` bila dikompilasi).
- Awali modul bawaan dengan `node:` (`node:fs/promises`, `node:crypto`, `node:path`, `node:test`) agar jelas tidak tertimpa paket npm dan memudahkan analisis dependensi.
- **Jangan** mencampur `require()`/`module.exports` dengan `import`/`export` dalam satu paket; bila harus memakai CJS, isolasi di file `.cjs` dengan alasan jelas.
- Hindari *side effect* saat import (membuka koneksi DB, `app.listen`, mendaftarkan timer) — lakukan di entrypoint `server.js`/`index.js` agar modul dapat diuji.

## `package.json`, Runtime & Tooling

```json
{
  "name": "orders-api",
  "version": "1.0.0",
  "private": true,
  "type": "module",
  "engines": { "node": ">=22" },
  "scripts": {
    "dev": "node --watch --env-file=.env src/server.js",
    "start": "node src/server.js",
    "test": "node --test",
    "test:watch": "node --test --watch",
    "lint": "eslint src"
  }
}
```
- Pin major/minor runtime lewat `.nvmrc` + `engines`; jangan mengandalkan fitur yang belum ada di LTS target.
- Node v22+ mendukung `--env-file` untuk memuat `.env` saat dev; di produksi gunakan secret manager / env yang disuntikkan orchestrator, **bukan** file `.env` di image.
- Commit lockfile (`package-lock.json`/`pnpm-lock.yaml`/`yarn.lock`) dan jalankan `npm ci` di CI (bukan `npm install` yang bisa mengubah resolusi).
- TypeScript di Node: gunakan `"module": "NodeNext"`, `"moduleResolution": "NodeNext"` atau kompilasi ke JS dengan `tsc`; bila memanfaatkan *type stripping* native Node, tetap jalankan `tsc --noEmit` untuk pemeriksaan tipe penuh (lihat `typescript-standards`).

## Validasi Konfigurasi

```js
// src/config/env.js
import { z } from "zod";

const EnvSchema = z.object({
  NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
  PORT: z.coerce.number().int().min(1).max(65535).default(3000),
  DATABASE_URL: z.string().url(),
  LOG_LEVEL: z.enum(["debug", "info", "warn", "error"]).default("info"),
});

export const env = EnvSchema.parse(process.env);
```
- Satu titik baca `process.env`, divalidasi sekali saat startup; **fail fast** bila variabel wajib hilang atau format salah.
- Ekspor objek `env` bertipe jelas, bukan `process.env.FOO` yang tersebar di seluruh file (sulit diaudit & rawan typo).
- Sediakan `.env.example` berisi **nama** variabel dengan placeholder aman, tanpa nilai asli.
- Pisahkan konfigurasi publik vs rahasia; jangan pernah mengembalikan objek `env` penuh ke API/respons/log.

## Struktur Direktori

```
src/
├── server.js          # entrypoint: baca env, start app, pasang signal handler
├── app.js             # middleware + routing (tanpa listen, mudah diuji)
├── config/            # env, feature flags, konstanta
├── routes/ / controllers/
├── services/          # logika bisnis (tidak bergantung HTTP)
├── repositories/      # akses DB / external adapter
├── lib/               # utilitas murni, logger, errors
└── jobs/ / workers/   # background job & worker_threads
test/
├── unit/
└── integration/
```
- Pisahkan *transport* (HTTP/CLI/queue) dari *domain* agar logika bisnis dapat diuji tanpa server.
- Nama file `kebab-case.js`, ekspor named yang jelas; hindari barrel file yang memicu import melingkar.

## Dependensi

- Sebelum menambah paket: cek apakah built-in Node sudah cukup (`node:fs`, `node:fetch`, `node:test`, `node:crypto`, `node:sqlite` untuk kasus sesuai), lisensi, ukuran, dan status pemeliharaan.
- Audit berkala: `npm audit --omit=dev`, perbarui patch keamanan, hindari dependensi dengan skrip `postinstall` tak dikenal.
- Kunci versi di lockfile; hindari rentang versi liar (`*`, `latest`) pada dependensi produksi.
