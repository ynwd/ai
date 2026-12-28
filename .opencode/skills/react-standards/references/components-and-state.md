# Komponen, Server/Client & State

## Desain Komponen

- **Satu tanggung jawab.** Pecah komponen saat bagian memiliki state/perilaku sendiri atau digunakan ulang, bukan sekadar karena file panjang.
- **Komposisi lewat `children`.** Lebih fleksibel daripada banyak prop boolean (`isCompact`, `showIcon`, `withBorder`):
  ```jsx
  <Card>
    <Card.Header>Judul</Card.Header>
    <Card.Body>...</Card.Body>
  </Card>
  ```
- **Props eksplisit & imutabel.** Hindari menyebarkan `{...props}` sembarangan ke DOM (bisa membocorkan atribut tak diinginkan); destructuring dengan default yang jelas.
- **Jangan mendefinisikan komponen di dalam komponen lain** — identitasnya berubah tiap render sehingga children di-remount dan kehilangan state/fokus:
  ```jsx
  // SALAH
  function Page() { const Row = () => <tr>...</tr>; return <Row />; }
  // BENAR: definisikan Row di luar Page
  ```
- Nama komponen & file: `PascalCase` (`UserCard.jsx`), hook: `useX` (`useDebounce.js`), utilitas: `camelCase`.

## Server vs Client Components (RSC)

| Aspek | Server Component | Client Component |
| --- | --- | --- |
| Direktif | Tidak perlu (default di App Router) | `'use client'` di baris pertama |
| Bisa pakai Hook / event handler | Tidak | Ya |
| Akses DB / rahasia / FS server | Ya | **Tidak** |
| Bundle JS ke browser | Tidak | Ya |

Strategi:
- Mulai dari Server Component; turunkan batas `'use client'` sedekap mungkin (mis. hanya `<SearchField>` bukan seluruh `<UsersPage>`).
- Dorong data fetching & transformasi berat ke server; kirim props yang sudah siap pakai dan serializable.
- Hindari mengimpor modul server-only ke Client Component; gunakan `server-only` guard bila didukung framework.
- Bila tidak memakai RSC (Vite/SPA), abaikan batas ini dan fokus pada pemisahan logika vs presentasi.

## State

```jsx
const [count, setCount] = useState(0);
setCount((prev) => prev + 1); // aman bila bergantung nilai sebelumnya

const [state, dispatch] = useReducer(reducer, initialState);
```

- **Minimalkan state**: yang bisa dihitung dari props/state lain → hitung saat render.
  ```jsx
  // SALAH
  const [filtered, setFiltered] = useState([]);
  useEffect(() => setFiltered(items.filter(match)), [items, query]);
  // BENAR
  const filtered = items.filter((item) => match(item, query));
  ```
- **Jangan sinkronkan props ke state** dengan `useEffect`; bila perlu reset saat prop berubah, pertimbangkan `key` pada komponen atau pola *adjust state during render* yang didokumentasikan React (hati-hati agar tetap konvergen).
- `useState` untuk nilai mandiri; `useReducer` bila ada beberapa aksi/transisi yang saling terkait; state global hanya bila memang lintas pohon jauh.
- Hindari menyimpan derived/duplicated data di state (mis. menyimpan `fullName` padahal ada `firstName` + `lastName`).

## Daftar & `key`

```jsx
{users.map((user) => (
  <UserRow key={user.id} user={user} />
))}
```

- `key` harus **stabil, unik dalam satu daftar, dan berasal dari identitas data** (`id`, slug), bukan index bila urutan dapat berubah (sort/filter/insert/hapus) dan bukan `Math.random()`.
- Index boleh dipakai hanya untuk daftar statis yang tidak pernah berubah urutannya dan tidak punya state internal/identitas fokus.
- `key` bukan prop yang bisa dibaca komponen; bila butuh nilai, kirim lewat prop lain.

## Memoization (Gunakan Secukupnya)

- `useMemo` untuk perhitungan benar-benar mahal (mis. filter/sort besar) atau menjaga stabilitas referensi objek yang dipakai sebagai dependensi.
- `useCallback` bila fungsi diteruskan ke komponen yang dimemokan atau dipakai sebagai dependensi effect.
- `React.memo` hanya bila profiling menunjukkan komponen sering re-render dengan props yang sama dan render-nya mahal; pastikan props stabil.
- Selalu cantumkan **semua** nilai reaktif yang dipakai di array dependensi (`eslint-plugin-react-hooks` membantu menegakkan ini).
