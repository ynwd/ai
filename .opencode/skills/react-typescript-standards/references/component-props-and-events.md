# Props, Event, Ref & Variant Bertipe

## Pola Props Dasar

```tsx
import type { ComponentPropsWithoutRef, PropsWithChildren, ReactNode } from "react";

type CardProps = PropsWithChildren<{
  title: string;
  tone?: "neutral" | "accent";
}>;

type IconButtonProps = Omit<ComponentPropsWithoutRef<"button">, "children"> & {
  label: string; // wajib: tombol ikon butuh nama accessible
  icon: ReactNode;
};
```

- `type Props` di dekat komponen; ekspor bila dikonsumsi paket lain.
- `ComponentPropsWithoutRef<"button">` / `<"a">` / `<"input">` mewarisi atribut HTML, `aria-*`, dan tipe event yang benar; `Omit`/`Pick` bila perlu membatasi (mis. melarang `href` atau mengganti `onChange`).
- `children: ReactNode` untuk teks/fragment/elemen; `ReactElement` bila harus satu elemen; `PropsWithChildren<P>` bila mewarisi tipe yang sudah ada.
- **Hindari `React.FC<Props>`**: menambahkan `children` implisit (di versi lama), melemahkan inferensi generic, dan tidak memberi manfaat nyata. Tulis `export function X({ ... }: Props) { ... }`.
- Hindari `interface Props { style?: any }` atau `Record<string, any>` untuk "fleksibel"; perbaiki kontraknya.

## Event & Ref

```tsx
import { useRef, type ChangeEvent, type FormEvent, type MouseEvent } from "react";

function onEmailChange(e: ChangeEvent<HTMLInputElement>) {
  setEmail(e.currentTarget.value);
}
function onSubmit(e: FormEvent<HTMLFormElement>) {
  e.preventDefault();
}
function onRowClick(e: MouseEvent<HTMLTableRowElement>) { /* ... */ }

const inputRef = useRef<HTMLInputElement>(null);
inputRef.current?.focus();
```

- TS menginfer tipe event pada inline handler JSX (`onChange={(e) => ...}` → `ChangeEvent<HTMLInputElement>`), jadi **tidak perlu** menganotasi setiap inline handler; anotasi diperlukan bila handler didefinisikan sebagai fungsi terpisah/terekspor.
- Pakai `e.currentTarget` (elemen yang memasang handler) daripada `e.target` bila ada child yang bisa memicu event.
- `useRef<HTMLInputElement>(null)` menghasilkan `RefObject<HTMLInputElement | null>` pada `@types/react` 19 → selalu gunakan `?.` saat mengakses `.current`.
- `forwardRef`:
  ```tsx
  import { forwardRef, type ComponentPropsWithRef } from "react";
  export const TextInput = forwardRef<HTMLInputElement, ComponentPropsWithRef<"input">>(
    function TextInput(props, ref) { return <input {...props} ref={ref} />; },
  );
  ```
  Beri nama fungsi dalam `forwardRef` agar DevTools & error stack terbaca.

## Variant Map dengan `satisfies`

```tsx
const BUTTON_VARIANT = {
  primary: "bg-brand-500 text-white",
  ghost: "bg-transparent text-foreground",
} as const satisfies Record<"primary" | "ghost", string>;

type ButtonVariant = keyof typeof BUTTON_VARIANT;
```
- `as const` menjaga literal & `readonly`; `satisfies` memeriksa kelengkapan kunci tanpa melebarkan nilai.
- Bila ditambah variant baru pada tipe, compiler menandai peta yang belum diperbarui.
- Untuk kelas kondisional, tetap pakai `cn()` (`clsx` + `tailwind-merge`) — lihat `tailwind-standards`.

## Komponen Generik & `React.memo`

```tsx
type SelectProps<T extends { id: string; label: string }> = {
  items: readonly T[];
  value: T["id"] | null;
  onSelect: (item: T) => void;
};

export function Select<T extends { id: string; label: string }>({ items, value, onSelect }: SelectProps<T>) {
  return (
    <ul>
      {items.map((item) => (
        <li key={item.id}>
          <button type="button" aria-current={item.id === value} onClick={() => onSelect(item)}>
            {item.label}
          </button>
        </li>
      ))}
    </ul>
  );
}
```
- Batasi parameter generik dengan constraint yang benar-benar dipakai (`T extends { id: string }`).
- `React.memo` melemahkan inferensi generik; bila memang perlu memoisasi komponen generik, bungkus dengan fungsi pembuat bertipe eksplisit, **bukan** `memo(Comp) as typeof Comp` yang menyembunyikan ketidaksesuaian.
- Hindari komponen polimorfik `as` yang kompleks kecuali ada kebutuhan nyata; bila dipakai, batasi tag yang diizinkan (`"button" | "a"`) dan uji tipe dengan `expectTypeOf`.
