# Form, Server Actions, RSC & Pengujian Tipe

## Form Bertipe dengan Zod + `useActionState`

```tsx
import { useActionState } from "react";
import { z } from "zod";

const ProfileSchema = z.object({
  name: z.string().trim().min(1, "Nama wajib diisi"),
  email: z.string().email("Email tidak valid"),
});
type ProfileInput = z.infer<typeof ProfileSchema>;
type FieldErrors = Partial<Record<keyof ProfileInput, string>>;
type ActionState = { fieldErrors?: FieldErrors; formError?: string; ok?: boolean };

async function saveProfile(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = ProfileSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) {
    const flat = parsed.error.flatten().fieldErrors;
    return {
      fieldErrors: {
        name: flat.name?.[0],
        email: flat.email?.[0],
      },
    };
  }
  const data: ProfileInput = parsed.data; // tipe aman, tervalidasi
  try {
    await api.updateProfile(data);
    return { ok: true };
  } catch (err: unknown) {
    return { formError: err instanceof Error ? err.message : "Gagal menyimpan profil" };
  }
}

export function ProfileForm({ initial }: { initial: ProfileInput }) {
  const [state, action, isPending] = useActionState<ActionState, FormData>(saveProfile, {});
  return (
    <form action={action}>
      <label htmlFor="name">Nama</label>
      <input id="name" name="name" defaultValue={initial.name} aria-invalid={!!state.fieldErrors?.name}
             aria-describedby={state.fieldErrors?.name ? "name-err" : undefined} />
      {state.fieldErrors?.name && <p id="name-err" role="alert">{state.fieldErrors.name}</p>}
      <button type="submit" disabled={isPending}>Simpan</button>
    </form>
  );
}
```

Aturan:
- `formData.get("x")` bertipe `FormDataEntryValue | null` (bisa `File`); **jangan** `as string`. Konversi & validasi lewat skema.
- `useActionState<State, Payload>`: ketik state dan payload; hindari state yang menyimpan data sensitif (password/token) lebih lama dari perlu.
- Hubungkan error per field dengan `aria-invalid` + `aria-describedby` + `role="alert"` (lihat `html-standards`/`react-standards`).
- Untuk form terkontrol tanpa action, anotasi handler terpisah dengan `React.ChangeEvent<HTMLInputElement>` / `React.FormEvent<HTMLFormElement>`.

## Batas Serialisasi Server → Client (RSC)

```tsx
// app/users/page.tsx (Server Component)
import { getUsers } from "@/server/users";

export default async function UsersPage() {
  const rows = await getUsers();            // query server
  const users = UsersDtoSchema.parse(rows);  // validasi & bentuk DTO
  return <UsersTable users={users} />;       // props serializable
}
```

- Props yang melintas dari Server ke Client harus dapat diserialisasi oleh React Flight: primitif, array/objek polos, `Date`, `Map`/`Set`, dll. yang didukung; **jangan** mengirim fungsi, instance kelas dengan metode, closure, simbol, atau objek DB/ORM mentah.
- Satukan kontrak API: turunkan tipe dari Zod (`z.infer`), OpenAPI, atau generator (Prisma/Drizzle) — hindari mendefinisikan `interface User` dua kali di server & klien yang perlahan menyimpang.
- Rahasia hanya di Server Component / Server Action; jangan menaruhnya di props Client, `NEXT_PUBLIC_*`, atau state awal yang di-serialize ke HTML.
- Server Action yang diekspor ke klien juga merupakan batas publik: validasi **semua** argumen di server, jangan percaya tipe TS klien.

## Data Fetching Klien Bertipe

```ts
import { queryOptions, useQuery } from "@tanstack/react-query";
import { z } from "zod";

const UserSchema = z.object({ id: z.string(), email: z.string().email() });
export type User = z.infer<typeof UserSchema>;

export const userQuery = (id: string) => queryOptions({
  queryKey: ["user", id],
  queryFn: async ({ signal }): Promise<User> => {
    const res = await fetch(`/api/users/${encodeURIComponent(id)}`, { signal });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return UserSchema.parse(await res.json());
  },
});

export function useUser(id: string) {
  return useQuery(userQuery(id)); // data: User | undefined, error: Error | null
}
```
- `queryKey` konsisten & hierarkis; gunakan `queryOptions` agar tipe tidak diduplikasi antara hook, prefetch, dan mutation.
- Tangani `AbortSignal` dan validasi respons; gunakan `Awaited<ReturnType<...>>` bila perlu menurunkan tipe dari fungsi yang sudah ada.

## Pengujian Perilaku & Tipe

- **React Testing Library** untuk perilaku: `render(<ProfileForm initial={...} />)`, `userEvent`, `getByRole`/`getByLabelText`; mock batas jaringan (MSW), bukan modul internal.
- **Type test** untuk kontrak komponen/hook dengan Vitest `expectTypeOf` atau `tsd`:
  ```ts
  expectTypeOf<ButtonProps["variant"]>().toEqualTypeOf<"primary" | "ghost" | undefined>();
  // @ts-expect-error -- variant hanya "primary" | "ghost"
  const invalid: ButtonProps = { variant: "danger", children: "X" };
  ```
  Setiap `@ts-expect-error` wajib beralasan agar tidak menjadi utang teknis.
- Jalankan `tsc --noEmit` + `eslint` (react-hooks + typescript-eslint type-checked) + `vitest run` di CI; bundler/Vite **tidak** melakukan typecheck.

## Konfigurasi Pendukung

```jsonc
{
  "compilerOptions": {
    "jsx": "react-jsx",
    "strict": true,
    "verbatimModuleSyntax": true,
    "noUncheckedIndexedAccess": true
  }
}
```
- Pakai `import type` untuk `Props`, `ReactNode`, `ChangeEvent`, dll. bila `verbatimModuleSyntax` aktif.
- `@types/react` versi terbaru: `useRef<T>(null)` menghasilkan `RefObject<T | null>`, `JSX.Element` digantikan `React.JSX.Element`; jangan memakai cast untuk memaksa `.current` selalu ada.
