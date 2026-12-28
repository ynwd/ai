# State, Custom Hook & Context Bertipe

## `useState` & `useReducer`

```tsx
import { useReducer, useState } from "react";

type User = { id: string; name: string };
const [user, setUser] = useState<User | null>(null); // generic wajib bila awal null

type FetchAction<T> =
  | { type: "loading" }
  | { type: "success"; data: T }
  | { type: "error"; message: string };

type FetchState<T> =
  | { status: "idle" }
  | { status: "loading" }
  | { status: "success"; data: T }
  | { status: "error"; message: string };

function reducer<T>(state: FetchState<T>, action: FetchAction<T>): FetchState<T> {
  switch (action.type) {
    case "loading": return { status: "loading" };
    case "success": return { status: "success", data: action.data };
    case "error": return { status: "error", message: action.message };
    default: return state; // atau assertNever(action) untuk exhaustiveness
  }
}
```
- `useState<T | null>(null)` (atau `useState<User>()` lalu narrow) — jangan `useState(null)` yang membuat tipe `null` selamanya bila diubah tanpa generic.
- Updater fungsional `setCount((c) => c + 1)`; jangan mutasi objek/array state.
- `useReducer` dengan *discriminated union* mencegah action dengan kombinasi field mustahil.

## Custom Hook Generik

```tsx
import { useEffect, useState } from "react";

export type UseResourceResult<T> =
  | { status: "loading" }
  | { status: "success"; data: T }
  | { status: "error"; error: Error };

export function useResource<T>(
  load: (signal: AbortSignal) => Promise<T>,
  deps: readonly unknown[],
): UseResourceResult<T> {
  const [state, setState] = useState<UseResourceResult<T>>({ status: "loading" });

  useEffect(() => {
    const controller = new AbortController();
    load(controller.signal)
      .then((data) => setState({ status: "success", data }))
      .catch((err: unknown) => {
        if (controller.signal.aborted) return;
        setState({ status: "error", error: err instanceof Error ? err : new Error(String(err)) });
      });
    return () => controller.abort();
    // eslint-disable-next-line react-hooks/exhaustive-deps -- deps disediakan pemanggil
  }, deps);

  return state;
}
```
- Ekspor **return type** hook publik (`UseResourceResult<T>`) agar perubahan internal tidak memecah konsumen tanpa disadari.
- Hindari menekan `exhaustive-deps` secara rutin; bila pola `deps` eksplisit dipakai, dokumentasikan kontraknya dan pertimbangkan TanStack Query/SWR.
- Generic pada hook sebaiknya dipakai bila pemanggil memang perlu menentukan `T`; bila nilai selalu berasal dari skema tertentu, kembalikan tipe konkret (`User[]`) lebih sederhana.

## Context yang Aman

```tsx
import { createContext, useContext } from "react";

type Theme = "light" | "dark";
type ThemeContextValue = { theme: Theme; toggle: () => void };

const ThemeContext = createContext<ThemeContextValue | null>(null);

export function useTheme(): ThemeContextValue {
  const value = useContext(ThemeContext);
  if (!value) throw new Error("useTheme harus dipakai di dalam ThemeProvider");
  return value;
}
```
- **Dilarang** `createContext({} as ThemeContextValue)` / `createContext(null as any)`: nilai awal palsu membuat `useContext` tampak aman padahal bisa `undefined` saat pemanggilan di luar Provider.
- Pisahkan Context bila nilai jarang berubah vs sering berubah; pertimbangkan dua Context (`state` & `actions`) agar konsumen action tidak ikut re-render.
- Beri `displayName` pada Context untuk DevTools bila prosedur proyek mengharuskan.

## `useSyncExternalStore` & Ref Lain

```tsx
const isOnline = useSyncExternalStore(
  subscribeOnline,
  () => navigator.onLine,   // getSnapshot: harus stabil (primitif/objek referensi sama)
  () => true,               // getServerSnapshot untuk SSR
);
```
- `getSnapshot` wajib mengembalikan nilai dengan referensi stabil bila tidak berubah (jangan membuat objek/array baru tiap panggil, jika tidak akan memicu re-render tak berujung).
- `useMemo`/`useCallback` umumnya tidak memerlukan anotasi tipe eksplisit (inferensi sudah cukup), tetapi **sertakan dependensi lengkap** dan hindari menggunakannya tanpa kebutuhan terukur.
