# Sistem Tipe, Union & Narrowing

## `type` vs `interface`

| Gunakan `type` untuk | Gunakan `interface` untuk |
| --- | --- |
| Union (`A \| B`), intersection (`A & B`) | Kontrak objek yang akan di-`extends` |
| Mapped / conditional / template literal type | Deklarasi modul / *declaration merging* pihak ketiga |
| Tuple, fungsi, `as const` turunan | Objek publik stabil di library |

```ts
export type Role = "admin" | "member";
export type Result<T> = { ok: true; data: T } | { ok: false; error: string };

export interface Repository<T> {
  findById(id: string): Promise<T | null>;
  save(entity: T): Promise<void>;
}
```
Nama `PascalCase` tanpa prefiks `I`; pilih satu gaya dominan dan konsisten.

## Membuat State Invalid Tak Terrepresentasikan

```ts
type FormState =
  | { step: "idle" }
  | { step: "editing"; values: FormValues }
  | { step: "submitting"; values: FormValues }
  | { step: "error"; values: FormValues; message: string };
```
Dibandingkan `isLoading: boolean; error?: string; data?: T` yang memungkinkan kombinasi mustahil (`isLoading && error`). Pakai *discriminated union* untuk state yang saling eksklusif, dan `switch (state.step)` dengan *exhaustiveness check*:
```ts
function assertNever(value: never): never {
  throw new Error(`Kasus tak tertangani: ${JSON.stringify(value)}`);
}
```

## Literal, `as const` & `satisfies`

```ts
const ROLES = ["admin", "member"] as const;
type Role = (typeof ROLES)[number]; // "admin" | "member"

const limits = { maxItems: 50, retry: 3 } satisfies Record<string, number>;
// tipe tetap { maxItems: 50; retry: 3 }, bukan Record<string, number> yang melebar
```
- `as const` membekukan nilai literal & `readonly`; cocok untuk konstanta, peta label, dan daftar opsi.
- `satisfies` **memeriksa** nilai terhadap tipe tanpa mengubah tipe hasilnya — lebih baik daripada `: T` bila Anda ingin mempertahankan literal/kunci spesifik, atau `as T` yang menimpa pemeriksaan.

## Generics & Constraint

```ts
export function groupBy<T, K extends PropertyKey>(
  items: readonly T[],
  getKey: (item: T) => K,
): Map<K, T[]> {
  const result = new Map<K, T[]>();
  for (const item of items) {
    const key = getKey(item);
    const list = result.get(key) ?? [];
    list.push(item);
    result.set(key, list);
  }
  return result;
}
```
- Batasi generik dengan `extends` bila ada operasi/property yang diasumsikan (`K extends PropertyKey`, `T extends { id: string }`).
- Gunakan `readonly T[]` untuk input yang tidak dimutasi; kembalikan tipe konkret, bukan `any`.
- Hindari generik berlapis/conditional type yang berlebihan bila union sederhana sudah cukup — tipe yang sulit dibaca sulit dipelihara.
- Hindari `<T = any>`; bila perlu default, pakai `<T = unknown>`.

## Narrowing & `unknown`

```ts
function isUser(value: unknown): value is User {
  return typeof value === "object" && value !== null
    && "id" in value && typeof value.id === "string"
    && "email" in value && typeof value.email === "string";
}
```
- `unknown` untuk nilai yang belum dipercaya; lakukan *narrowing* dengan `typeof`, `in`, `instanceof`, `Array.isArray`, `Number.isFinite`, predikat tipe (`value is T`), atau skema validator (Zod/Valibot) sebelum mengakses properti.
- **Jangan** memakai `!` non-null assertion (`user!.email`) atau `as User` tanpa bukti/validasi — itu hanya membungkam compiler, bukan menambah keamanan.
- Manfaatkan `noUncheckedIndexedAccess`: cek `const first = arr[0]; if (!first) return;` sebelum memakainya.
- `never` menandakan cabang yang tak mungkin tercapai; pakai untuk *exhaustiveness check* pada `switch`.

## Utility Types & Konvensi

| Utility | Pemakaian |
| --- | --- |
| `Partial<T>` / `Required<T>` | Patch/update opsional atau wajib |
| `Pick<T, K>` / `Omit<T, K>` | Turunkan tampilan/form dari entitas |
| `Record<K, V>` | Peta dengan kunci terbatas (`Record<Role, string>`) |
| `Readonly<T>` / `ReadonlyArray<T>` | Cegah mutasi data bersama |
| `Awaited<T>` | Tipe hasil `Promise<T>` |
| `ReturnType<F>` / `Parameters<F>` | Turunkan kontrak dari fungsi existing |
| `NonNullable<T>` | Hilangkan `null`/`undefined` setelah validasi |

- **Hindari `enum`**: gunakan union literal (`type Role = "admin" | "member"`) atau `as const` object; `enum` numerik tidak type-safe, `const enum` bermasalah dengan `isolatedModules`, dan `enum` string menambah runtime code.
- **Hindari `namespace`** di modul ESM; pakai `import`/`export` biasa.
- Jangan menulis `IUser`/`IUserService`; gunakan `User`/`UserService`.
