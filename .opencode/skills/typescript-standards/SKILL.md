---
name: typescript-standards
description: Standar TypeScript modern — konfigurasi strict, type vs interface, union & narrowing, generic & satisfies, validasi data runtime, error bertipe, import type, dan pengujian tipe. Gunakan saat menulis atau mereview file .ts/.tsx, konfigurasi tsconfig, definisi tipe/API, atau memperbaiki error kompilasi TypeScript.
---

# TypeScript Standards & Best Practices

Standar untuk TypeScript 5.x (ESM, strict-first). Melengkapi `javascript-standards` dan `react-standards`: TypeScript menambahkan keamanan tipe **saat kompilasi**, bukan validasi runtime.

## Prinsip Inti

1. **Strict tanpa kompromi.** Aktifkan `strict` + flag tambahan (`noUncheckedIndexedAccess`, `exactOptionalPropertyTypes`, `noImplicitOverride`, `noFallthroughCasesInSwitch`). Jangan melemahkan tsconfig untuk "membuat error hilang".
2. **Tipe adalah desain, bukan dekorasi.** Modelkan domain dengan tipe yang membuat state tidak valid **tidak dapat diekspresikan** (discriminated unions, `readonly`, parameter/return type yang jelas).
3. **Nol `any`.** Pakai `unknown` + *narrowing* atau validasi skema (Zod/Valibot/Ajv) di batas sistem. `any` mematikan pemeriksaan dan menular ke kode lain.
4. **Tipe tidak ada saat runtime.** Setiap data dari luar (API, `JSON.parse`, form, `localStorage`, `process.env`, `event`, `catch`) wajib divalidasi sebelum dipercaya sebagai tipe tertentu.
5. **Aman pada efek & pembatalan.** Fungsi `async` mengembalikan `Promise<T>` yang jelas; tangani `catch` sebagai `unknown` dan gunakan `AbortSignal` bila operasi bisa dibatalkan.
6. **Perbaiki akar error, bukan matikan pemeriksaan.** Dilarang `@ts-ignore`/`@ts-nocheck`; `@ts-expect-error` hanya untuk kasus luar biasa dengan alasan tertulis dan cakupan sesempit mungkin.

## Workflow Standar

### 1. Inspeksi dulu
Baca `tsconfig.json`, `package.json` (scripts `typecheck`/`build`/`test`), konfigurasi ESLint (`typescript-eslint`), dan pola tipe yang sudah dipakai. Jalankan `npx tsc --noEmit` untuk mengetahui kondisi awal sebelum mengubah kode.

### 2. Pastikan konfigurasi ketat
```jsonc
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "exactOptionalPropertyTypes": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "noUnusedLocals": true,
    "noUnusedParameters": true,
    "verbatimModuleSyntax": true,
    "isolatedModules": true,
    "skipLibCheck": true
  }
}
```
Sesuaikan `module`/`moduleResolution` dengan runtime (`NodeNext` untuk Node ESM, `Bundler` untuk Vite/Next.js). Detail: `references/config-and-strictness.md`.

### 3. Modelkan tipe domain
```ts
export type User = {
  readonly id: string;
  readonly email: string;
  readonly role: "admin" | "member";
};

export type LoadState<T> =
  | { status: "idle" }
  | { status: "loading" }
  | { status: "success"; data: T }
  | { status: "error"; error: string };

export const ROLES = ["admin", "member"] as const;
export type Role = (typeof ROLES)[number];
```
- `type` untuk union, intersection, mapped/conditional type, dan tuple; `interface` untuk kontrak objek yang mungkin di-*extend* atau di-*augment* (mis. deklarasi modul). Konsisten dalam satu proyek.
- Gunakan `satisfies` untuk memvalidasi literal tanpa melebarkan tipenya: `const config = { port: 3000 } satisfies ServerConfig`.
- Hindari `enum` (pakai union literal atau `as const` object); hindari `namespace` di modul ESM.

Detail: `references/types-and-narrowing.md`.

### 4. Validasi di batas runtime & tangani error dengan aman
```ts
import { z } from "zod";

const UserSchema = z.object({ id: z.string().uuid(), email: z.string().email() });

export async function fetchUser(id: string, signal?: AbortSignal): Promise<User> {
  const res = await fetch(`/api/users/${encodeURIComponent(id)}`, { signal });
  if (!res.ok) throw new Error(`Gagal memuat pengguna: HTTP ${res.status}`);
  return UserSchema.parse(await res.json()); // validasi sebelum dipercaya
}

try {
  const user = await fetchUser(id);
} catch (err: unknown) {
  if (err instanceof Error) reportError(err.message);
  else reportError("Terjadi kesalahan tak dikenal");
}
```
- `catch` bertipe `unknown` — narrow dengan `instanceof Error` / predikat tipe sebelum mengakses properti.
- Pertimbangkan *result type* (`{ ok: true; data } | { ok: false; error }`) untuk error bisnis yang diharapkan di UI; lempar `Error` untuk kondisi luar biasa.
- Ekspor fungsi/API publik dengan return type eksplisit agar perubahan implementasi tidak diam-diam mengubah kontrak.

Detail: `references/boundaries-async-and-testing.md`.

### 5. Impor & tipe utilitas
```ts
import type { User, Role } from "./types.js";
import { createUser } from "./users.js";
```
- Pakai `import type` / `export type` untuk tipe murni (wajib bila `verbatimModuleSyntax: true`) agar tidak menghasilkan impor runtime yang tidak perlu.
- Utamakan `readonly`, `ReadonlyArray<T>`, `Record<K, V>`, `Pick`, `Omit`, `Partial`, `Awaited<T>`, `ReturnType<T>` sesuai kebutuhan; hindari typed `any`.

### 6. Verifikasi
```sh
sh .opencode/skills/typescript-standards/scripts/check-typescript.sh src/
npx tsc --noEmit && npm run lint && npm test   # bila tersedia
```
Skrip read-only mendeteksi `any`, `@ts-ignore`/`@ts-nocheck`, non-null assertion `!`, cast `as` tanpa validasi, `enum`, `throw` literal, dan `@ts-expect-error` tanpa alasan. Lalu jalankan typecheck penuh, lint berbasis tipe, dan tes (termasuk *type test* untuk utilitas/publik API).

### 7. Laporkan hasil
Ringkas tipe/kontrak yang berubah, hasil `tsc --noEmit`/lint/test, dan bila ada pengecualian bertipe (`@ts-expect-error`) sertakan alasan serta rencana penghapusannya.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Union / mapped / utility type | `type` |
| Kontrak objek yang di-extend / di-augment | `interface` |
| Nilai konstan +/- tipe literal | `as const` + `(typeof X)[number]` |
| Validasi literal tanpa melebarkan tipe | `satisfies` |
| Kunci objek dinamis | `Record<K, V>`, `Map<K, V>` (bila kunci bukan string sederhana) |
| Tipe nilai yang belum dikenal | `unknown` + narrowing/validator |
| State saling eksklusif | Discriminated union (`{ status: ... }`) |
| Kunci tahu pasti ada setelah cek | Narrowing (`in`, `typeof`, `Array.isArray`, type guard), bukan `!` |
| Error di `catch` | `unknown` + `instanceof Error` / guard |
| Impor hanya tipe | `import type` |
| Kasus tak terjangkau | `never` + *exhaustiveness check* (`const _exhaustive: never = value`) |
| Data dari API/storage/env | Validasi runtime (Zod/Valibot/skema) |

## Larangan Keras

- `any` eksplisit (`any`, `as any`, `Array<any>`, `Record<string, any>`, `<T = any>`), kecuali integrasi pihak ketiga yang benar-benar tak bertipe dan sudah diisolasi dengan komentar alasan + validator.
- `@ts-ignore`, `@ts-nocheck`, atau menonaktifkan `strict` untuk menghilangkan error.
- `@ts-expect-error` tanpa komentar alasan pada baris sebelumnya.
- Non-null assertion `!` (`user!.name`) sebagai pengganti narrowing; assertion `as T` pada data tak tervalidasi.
- Mempercayai `JSON.parse`, `res.json()`, `localStorage`, `process.env`, atau input form tanpa validasi runtime.
- Mengakses `err.message` / properti lain dari `catch` tanpa mengecek tipe `Error`.
- `throw "pesan"` atau melempar objek bukan `Error`.
- `enum` / `namespace` di kode aplikasi modern; `I` prefix pada nama interface.
- Menambah `// eslint-disable` / `@ts-expect-error` menyeluruh satu file atau blok besar.
- Memakai generik tanpa constraint yang seharusnya dibatasi (`<T extends string>` bila hanya menerima string).

## Referensi

- `references/config-and-strictness.md` — opsi tsconfig ketat, modul/ESM, project references, CI typecheck.
- `references/types-and-narrowing.md` — type vs interface, union, `satisfies`, generics, narrowing, `unknown`/`never`, utility types.
- `references/boundaries-async-and-testing.md` — validasi runtime, error bertipe, async, integrasi React/Node, type test & lint.
- `scripts/check-typescript.sh` — pengecekan statis read-only (butuh `python3`).
