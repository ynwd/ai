---
name: react-typescript-standards
description: Standar kombinasi React + TypeScript — pengetikan props/event/ref, state & custom hook generik, Context aman, form & Server Action bertipe, batas serialisasi RSC, serta jebakan umum React×TS. Gunakan saat menulis atau mereview komponen .tsx, hook .ts, props, form, context, atau integrasi tipe antara React dan API.
---

# React + TypeScript Standards

Skill ini mengatur **zona gabungan** React × TypeScript. Untuk dasar masing-masing, muat juga `react-standards` dan `typescript-standards`; skill ini tidak mengulang aturan umum hooks, aksesibilitas, atau tsconfig.

## Prinsip Inti

1. **Kontrak komponen eksplisit & turunan.** Definisikan `type Props`, turunkan atribut DOM dengan `ComponentPropsWithoutRef<"button">` + `Omit`, dan pakai `ReactNode`/`PropsWithChildren` untuk konten. **Tanpa `React.FC`, `any`, atau `as Props`**.
2. **Event & ref mengikuti elemen DOM nyata.** `React.ChangeEvent<HTMLInputElement>`, `React.FormEvent<HTMLFormElement>`, `useRef<HTMLInputElement>(null)` — jangan `Event`/`any` generik.
3. **State yang tidak valid tak dapat dibuat.** `useState<User | null>(null)` (dengan generic eksplisit), `useReducer` dengan *discriminated union* untuk action, dan custom hook generik yang mengembalikan tipe konkret.
4. **Context selalu punya guard.** `createContext<T | null>(null)` + hook `useX()` yang melempar bila di luar Provider; dilarang `createContext({} as T)` yang berbohong pada compiler.
5. **Validasi di batas React ↔ dunia luar.** `FormData.get()` dan `res.json()` bertipe `unknown`/`FormDataEntryValue | null`; validasi dengan Zod/Valibot sebelum dipakai sebagai tipe domain (lihat `typescript-standards`).
6. **Batas Server/Client (RSC) aman secara tipe.** Props dari Server ke Client Component harus serializable oleh Flight; kirim DTO tervalidasi, bukan instance kelas, fungsi, atau objek dengan metode/closure. Definisikan kontrak API di satu tempat (Zod/OpenAPI/generator), bukan duplikat manual.
7. **Pemeriksaan tipe + lint berjalan bersama.** `tsc --noEmit` + `eslint-plugin-react-hooks` + `typescript-eslint` type-checked + tes perilaku/type test.

## Workflow Standar

### 1. Inspeksi dulu
Cek `tsconfig.json` (`jsx: "react-jsx"`, `strict`, `verbatimModuleSyntax`), versi `@types/react`, konvensi `type` vs `interface`, dan apakah proyek memakai RSC/Next.js atau SPA/Vite. Muat `react-standards` & `typescript-standards` bila belum.

### 2. Ketik kontrak komponen
```tsx
import type { ComponentPropsWithoutRef, ReactNode } from "react";

type ButtonProps = Omit<ComponentPropsWithoutRef<"button">, "className"> & {
  variant?: "primary" | "ghost";
  children: ReactNode;
};

const VARIANT_CLASS = {
  primary: "bg-brand-500 text-white",
  ghost: "bg-transparent text-foreground",
} as const satisfies Record<ButtonProps["variant"] & string, string>;

export function Button({ variant = "primary", children, ...rest }: ButtonProps) {
  return <button {...rest} className={VARIANT_CLASS[variant]}>{children}</button>;
}
```
- `type Props` (atau `interface Props` bila konsisten dengan proyek); gunakan `readonly` untuk data yang tidak dimutasi.
- `ComponentPropsWithoutRef<"button">` mewarisi atribut DOM + aksesibilitas tanpa `onChange` / `ref` yang keliru; `ComponentPropsWithRef` untuk `forwardRef`.
- `children: ReactNode` bila menerima teks/elemen/fragment; `ReactElement` bila harus tepat satu elemen React; `PropsWithChildren<Props>` bila memanjangkan tipe existing.

Detail: `references/component-props-and-events.md`.

### 3. Ketik state, hook & Context
```tsx
import { createContext, useContext, useState, type ReactNode } from "react";

type Session = { userId: string; role: "admin" | "member" };
type SessionContextValue = { session: Session | null; signIn: (s: Session) => void };

const SessionContext = createContext<SessionContextValue | null>(null);

export function SessionProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  return (
    <SessionContext.Provider value={{ session, signIn: setSession }}>
      {children}
    </SessionContext.Provider>
  );
}

export function useSession(): SessionContextValue {
  const ctx = useContext(SessionContext);
  if (!ctx) throw new Error("useSession harus dipakai di dalam SessionProvider");
  return ctx;
}
```
- `useState<T | null>(null)` agar tipe tidak menyempit menjadi `null`; `useRef<HTMLInputElement>(null)` untuk ref DOM.
- Custom hook publik diberi **return type eksplisit** (atau tipe turunan yang jelas) dan generic dengan constraint yang dibutuhkan.
- `useReducer` dengan `type Action = { type: "set"; value: T } | { type: "reset" }` + *exhaustiveness check* di reducer.

Detail: `references/state-hooks-and-context.md`.

### 4. Ketik form, action & batas data
```tsx
import { useActionState, type FormEvent } from "react";
import { z } from "zod";

const LoginSchema = z.object({ email: z.string().email(), password: z.string().min(8) });
type LoginInput = z.infer<typeof LoginSchema>;
type FormState = { error?: string; fieldErrors?: Partial<Record<keyof LoginInput, string>> };

async function login(_prev: FormState, formData: FormData): Promise<FormState> {
  const parsed = LoginSchema.safeParse(Object.fromEntries(formData));
  if (!parsed.success) return { fieldErrors: parsed.error.flatten().fieldErrors as FormState["fieldErrors"] };
  // ...kirim parsed.data ke server
  return {};
}

export function LoginForm() {
  const [state, formAction, isPending] = useActionState<FormState, FormData>(login, {});
  return (
    <form action={formAction}>
      <label htmlFor="email">Email</label>
      <input id="email" name="email" type="email" aria-invalid={!!state.fieldErrors?.email} />
      {state.fieldErrors?.email && <p role="alert">{state.fieldErrors.email}</p>}
      <button type="submit" disabled={isPending}>Masuk</button>
    </form>
  );
}
```
- `FormData.get()` mengembalikan `FormDataEntryValue | null` — **jangan** `as string`; validasi skema lalu pakai hasil `parsed.data`.
- `useActionState<State, Payload>` ketik state & payload secara eksplisit; `useTransition` / `useOptimistic` mengikuti tipe data server.
- Fetch klien: `async function getUser(id: string, signal?: AbortSignal): Promise<User>`, validasi `res.json()` dengan skema; untuk cache pakai TanStack Query dengan `queryOptions`/generic TData yang jelas.
- RSC → Client: kirim DTO siap pakai & serializable; jangan mengirim fungsi, instance kelas, atau objek DB mentah.

Detail: `references/forms-rsc-and-testing.md`.

### 5. Verifikasi
```sh
sh .opencode/skills/react-typescript-standards/scripts/check-react-ts.sh src/
npx tsc --noEmit && npm run lint && npm test   # bila tersedia
```
Periksa juga `eslint-plugin-react-hooks` (termasuk `exhaustive-deps`) dan type test (`expectTypeOf`) untuk hook/utilitas publik.

### 6. Laporkan hasil
Ringkas kontrak props/tipe yang berubah, batas validasi yang ditambah, hasil `tsc --noEmit`/lint/test, serta catalog peringatan yang sengaja ditunda.

## Keputusan Cepat

| Kebutuhan | Pola |
| --- | --- |
| Props tombol/link dengan atribut DOM | `ComponentPropsWithoutRef<"button">` + `Omit` + tipe tambahan |
| Anak komponen fleksibel | `children: ReactNode` / `PropsWithChildren<Props>` |
| Handler perubahan input | `React.ChangeEvent<HTMLInputElement>` |
| Ref ke elemen DOM | `useRef<HTMLInputElement>(null)` |
| Ref forward ke komponen | `forwardRef<HTMLInputElement, Props>(...)` + `ComponentPropsWithRef` |
| Nilai state awal `null` | `useState<User \| null>(null)` |
| State multi-aksi | `useReducer` + discriminated union `Action` |
| Context yang aman | `createContext<T \| null>(null)` + hook guard |
| Peta variant className | `as const satisfies Record<Variant, string>` |
| Form + error per field | Zod `safeParse` + `useActionState<State, FormData>` |
| Data dari API/FormData/storage | Validasi skema → `z.infer<typeof Schema>` |
| Hook generik | `function useResource<T>(...): UseResourceResult<T>` dengan `T extends ...` bila perlu |
| Tipe hasil async | `Awaited<ReturnType<typeof fn>>` |

## Larangan Keras

- `React.FC`, `any` (`props: any`, `children: any`, `as any`), `as Props`, atau `createContext({} as T)`.
- Event/ref bertipe longgar (`any`, `Event` generik untuk event React) saat target elemen diketahui.
- `useState(null)` tanpa generic, `useRef(null)` tanpa parameter tipe untuk ref DOM, atau `FormData.get(...)` dipakai langsung sebagai `string`.
- Mempercayai `res.json()`/`JSON.parse`/`localStorage`/`process.env` tanpa validasi runtime di komponen/hook.
- Mengirim fungsi, instance kelas, atau objek dengan metode/closure sebagai props dari Server ke Client Component.
- `@ts-ignore`, `@ts-nocheck`, `@ts-expect-error` tanpa alasan; `// @ts-expect-error` untuk menutupi props yang salah.
- `JSX.Element` (usang di `@types/react` 19; pakai `React.JSX.Element` atau `ReactNode`).
- Mendefinisikan komponen di dalam komponen lain (identitas tipe & remount berubah tiap render).
- Mengabaikan `exhaustive-deps` atau mengetik `useEffect`/`useMemo`/`useCallback` tanpa dependensi (lihat `react-standards`).

## Referensi

- `references/component-props-and-events.md` — pola Props, atribut DOM, `children`, event/ref, `forwardRef`, variant map, `memo` + generik.
- `references/state-hooks-and-context.md` — `useState<T>`, `useReducer` action union, custom hook generik, Context aman, `useSyncExternalStore`.
- `references/forms-rsc-and-testing.md` — form/action bertipe, validasi Zod, batas RSC↔Client, TanStack Query, type test & tooling.
- `scripts/check-react-ts.sh` — pengecekan statis read-only khusus jebakan React×TS (butuh `python3`).
