# Konfigurasi & Strictness

## `tsconfig.json` yang Direkomendasikan

```jsonc
{
  "compilerOptions": {
    "target": "ES2022",
    "lib": ["ES2022", "DOM", "DOM.Iterable"], // hapus DOM untuk Node murni
    "module": "ESNext",
    "moduleResolution": "Bundler",            // "NodeNext" untuk Node ESM
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "exactOptionalPropertyTypes": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "noUnusedLocals": true,
    "noUnusedParameters": true,
    "noPropertyAccessFromIndexSignature": true,
    "verbatimModuleSyntax": true,
    "isolatedModules": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "noEmit": true
  },
  "include": ["src", "tests"]
}
```

## Arti Flag Penting

| Flag | Manfaat |
| --- | --- |
| `strict` | Mengaktifkan `strictNullChecks`, `noImplicitAny`, `strictFunctionTypes`, `useUnknownInCatchVariables`, dll. |
| `noUncheckedIndexedAccess` | `arr[0]` bertipe `T \| undefined`, mencegah asumsi indeks selalu ada |
| `exactOptionalPropertyTypes` | Membedakan `prop?: string` dari `prop: string \| undefined` |
| `noImplicitOverride` | Wajib `override` saat menimpa method kelas induk |
| `noFallthroughCasesInSwitch` | Mencegah lupa `break`/`return` di `switch` |
| `verbatimModuleSyntax` | Wajib `import type` untuk tipe; menjaga output ESM sesuai sumber |
| `isolatedModules` | Setiap file dapat dikompilasi sendiri (wajib untuk transpiler per-file seperti Babel/esbuild/SWC) |
| `noUnusedLocals` / `noUnusedParameters` | Menangkap kode mati & parameter terlupa (awali `_` bila sengaja tak dipakai) |
| `skipLibCheck` | Melewati cek tipe di `.d.ts` pihak ketiga (kompromi umum; jangan dipakai untuk menyembunyikan error kode sendiri) |

`exactOptionalPropertyTypes` dan `noUncheckedIndexedAccess` bisa terasa ketat saat adopsi bertahap; aktifkan sejak awal untuk proyek baru, atau migrasi bertahap dengan rencana jelas — **jangan** mematikan `strict`.

## Modul & ESM

- Samakan `module`/`moduleResolution` dengan runtime:
  - Node ESM → `"module": "NodeNext"`, `"moduleResolution": "NodeNext"`, impor relatif memakai ekstensi `.js` (mis. `import { x } from "./x.js"` untuk `x.ts`).
  - Bundler (Vite/Next.js/esbuild) → `"module": "ESNext"`, `"moduleResolution": "Bundler"`.
- Hindari `baseUrl`/`paths` yang tidak sinkron dengan resolver runtime; bila memakai alias (`@/...`), konfigurasikan juga di bundler/test runner.
- Jangan mencampur `require()` dan `import` dalam satu file tanpa alasan jelas.

## Proyek Besar & Monorepo

- Pisahkan konfigurasi bersama (`tsconfig.base.json`) + per paket (`tsconfig.json` extends) agar flag strict konsisten.
- Pakai **project references** (`composite: true`, `references`) bila butuh build inkremental lintas paket.
- Definisi ambient (`.d.ts`) hanya untuk modul eksternal tanpa tipe atau global yang benar-benar dibutuhkan; persempit cakupannya dan beri komentar sumbernya. Hindari menimpa tipe pustaka secara sembarangan.

## CI & Scripts

```json
{
  "scripts": {
    "typecheck": "tsc --noEmit",
    "lint": "eslint .",
    "test": "vitest run"
  }
}
```
- Jalankan `typecheck` + `lint` + `test` di CI dan sebelum commit (lihat `git-standards`).
- `tsc --noEmit` wajib lolos tanpa error; jangan mengandalkan bundler yang mentranspile tanpa mengecek tipe (esbuild/SWC/Vite **tidak** melakukan typecheck).
