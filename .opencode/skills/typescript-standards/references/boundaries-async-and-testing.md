# Batas Runtime, Async, Integrasi & Pengujian

## Validasi Data dari Luar

Tipe TypeScript **dihapus saat kompilasi**; `as User` tidak mengubah isi JSON. Validasi semua data yang masuk dari luar:

```ts
import { z } from "zod";

const EnvSchema = z.object({
  DATABASE_URL: z.string().url(),
  PORT: z.coerce.number().int().positive().default(3000),
});
export const env = EnvSchema.parse(process.env);

const UserSchema = z.object({ id: z.string().uuid(), email: z.string().email() });
export async function getUser(id: string): Promise<User> {
  const res = await fetch(`/api/users/${encodeURIComponent(id)}`);
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return UserSchema.parse(await res.json());
}
```

Sumber yang wajib divalidasi: response API/`fetch`, `JSON.parse`, `localStorage`/`sessionStorage`, query/params URL, body form, `postMessage`, `process.env`, dan hasil query DB mentah bila tidak ada generator tipe tepercaya. Gunakan satu skema per batas dan turunkan tipe TS dari skema (`z.infer<typeof UserSchema>`) agar tidak ada duplikasi definisi.

## Error Bertipe

- Di `try/catch`, variabel error bertipe `unknown` (dengan `strict`). Narrow sebelum memakai:
  ```ts
  catch (err: unknown) {
    if (err instanceof Error) logger.error(err.message, { stack: err.stack });
    else logger.error("Error tak dikenal", { err });
  }
  ```
- Definisikan kelas error domain (`class NotFoundError extends Error { name = "NotFoundError" }`) bila pemanggil perlu membedakan jenis kegagalan; hindari melempar string/objek polos.
- Untuk error bisnis yang diharapkan UI, pertimbangkan *result union* `{ ok: true; data: T } | { ok: false; error: AppError }`; untuk kegagalan sistem, lempar `Error` dan tangani di batas aplikasi.
- Jangan menelan error dengan `catch {}` kosong; bila memang diabaikan, beri komentar alasan.

## Async & Konkurensi

- Beri return type eksplisit pada fungsi/API publik: `async function loadUsers(): Promise<User[]>` agar kontrak tetap stabil.
- `Promise.all` untuk tugas independen; `Promise.allSettled` bila sebagian gagal boleh ditoleransi (narrow `r.status === "fulfilled"`).
- Teruskan `signal?: AbortSignal` ke `fetch`/operasi panjang dan tangani `AbortError` sebagai alur normal.
- Gunakan `Awaited<ReturnType<typeof fn>>` bila butuh tipe hasil async tanpa mengulang definisi.
- Hindari `await` di `for` untuk operasi independen; batasi konkurensi bila jumlah besar.

## Impor Tipe & Integrasi

- `import type { Foo }` / `export type { Foo }` untuk tipe murni (diwajibkan `verbatimModuleSyntax`), mencegah impor runtime yang tidak perlu dan memutus siklus dependensi tipe.
- React: ketik props/state secara eksplisit (`type Props = { children: ReactNode }`), hindari `React.FC` bila tidak perlu, gunakan `satisfies` untuk konfigurasi event/map, dan hindari `any` pada handler:
  ```ts
  function onEmailChange(e: React.ChangeEvent<HTMLInputElement>) { ... }
  ```
- Node/DB: manfaatkan generator tipe (Prisma, Drizzle, kysely, OpenAPI/tsr) agar tipe mengikuti skema nyata, bukan ditulis manual dan menjadi basi.
- Ekspor tipe publik dari modul/entrypoint agar konsumen tidak mengimpor jalur internal.

## Pengujian Tipe & Kualitas

- **Type test** untuk utilitas/kontrak publik dengan `tsd`, `expectTypeOf` (Vitest), atau `@ts-expect-error` terarah:
  ```ts
  expectTypeOf(result).toEqualTypeOf<User[]>();
  // @ts-expect-error role hanya menerima "admin" | "member"
  const bad: Role = "superuser";
  ```
  Setiap `@ts-expect-error` **wajib** disertai alasan singkat; bila kompiler tidak lagi mengeluarkan error, TS akan menandai komentar itu sebagai error sehingga ia tidak menjadi utang teknis diam-diam.
- **Dilarang** `@ts-ignore` dan `@ts-nocheck`: gunakan `@ts-expect-error` dengan alasan atau perbaiki tipe/validasinya.
- Aktifkan `typescript-eslint` recommended-type-checked (`no-explicit-any`, `no-unsafe-*`, `no-floating-promises`, `no-misused-promises`, `consistent-type-imports`) agar error tipe yang tidak tertangkap `tsc` tetap terlihat.
- Jalankan `tsc --noEmit` + lint + unit test di CI; pastikan bundler tidak menggantikan typecheck.
