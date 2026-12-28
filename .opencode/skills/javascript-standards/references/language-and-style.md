# Bahasa, Gaya & Modul

## Deklarasi & Nilai

```js
const items = Object.freeze([1, 2, 3]);
let count = 0;

const { name, role = "guest" } = user ?? {};
const label = config.label ?? "Default"; // bukan || bila "" / 0 valid
const city = user?.address?.city;
```

- `const` untuk hampir semua binding; `let` hanya bila nilainya benar-benar berubah (loop counter, accumulator). **Dilarang `var`** (function-scoped, hoisting menyesatkan).
- `===`/`!==` selalu. `Object.is(a, b)` bila perlu membedakan `NaN` atau `+0`/`-0`.
- `??` untuk default `null`/`undefined`; `||` hanya bila semua nilai falsy memang harus diganti.
- Gunakan `Number.isFinite(x)`, `Number.isInteger(x)`, `Array.isArray(x)`, `typeof x === "string"` untuk validasi tipe; `typeof null === "object"` — selalu cek null eksplisit.
- `structuredClone(obj)` untuk salinan dalam objek/array (bukan `JSON.parse(JSON.stringify())` yang kehilangan `Date`, `Map`, `undefined`, dll.).
- Hindari mutasi argumen: kembalikan objek/array baru (`[...arr, item]`, `{ ...obj, key: value }`).

## Koleksi & Fungsi

- `Map` untuk kunci dinamis/objek sebagai kunci & lookup berulang; `Set` untuk keunikan & `has()` cepat. Objek polos rentan tabrakan dengan `__proto__`/`constructor` bila kuncinya dari input pengguna.
- Pilih metode array yang menyatakan maksud: `map`, `filter`, `find`, `some`, `every`, `flatMap`, `reduce` (bila benar-benar akumulasi), `toSorted`/`toReversed` bila tersedia untuk tanpa mutasi.
- Fungsi pendek, satu tanggung jawab, nama `verb + noun` (`formatDate`, `fetchUser`, `isExpired`); predikat diawali `is`/`has`/`can`.
- Hindari callback bersarang dalam; ekstrak fungsi bernama.
- Hindari parameter boolean posisional yang tidak jelas (`create(true, false)`); pakai objek opsi `{ signal, retries }`.

## Modul (ESM)

```js
// user-service.js
export async function getUser(id, { signal } = {}) { /* ... */ }
export class UserNotFoundError extends Error {
  constructor(id) {
    super(`Pengguna tidak ditemukan: ${id}`);
    this.name = "UserNotFoundError";
  }
}

// consumer.js
import { getUser } from "./user-service.js";
```
- Ekstensi `.js` disertakan pada relative import di ESM Node; ikuti konvensi bundler proyek untuk browser/TS.
- Impor di atas file, dikelompokkan: built-in → pihak ketiga → lokal; hindari import melingkar.
- Satu modul = satu tanggung jawab; tidak ada kode yang langsung mengeksekusi I/O atau mendaftarkan listener global saat di-import (kecuali entrypoint yang memang ditujukan).
- Hindari *default export* untuk banyak hal sekaligus; named export lebih mudah direfactoring dan dicari.
- Pisahkan konfigurasi dari logika; baca env di satu titik (lihat `security-and-quality.md`).

## Error & Null

- Lempar `Error` (atau subclass dengan `name` jelas) untuk kondisi tak terduga; kembalikan `null`/hasil kosong untuk kondisi bisnis yang memang normal.
- Sertakan konteks yang aman pada pesan error (mis. ID, HTTP status), **jangan** memasukkan token/kata sandi/Data Pribadi.
- Tangani error di batas sistem (handler HTTP, event handler, UI boundary), bukan di setiap fungsi kecil; biarkan error naik bila pemanggil yang lebih tepat menangani.
- Hindari `try/catch` kosong; bila memang mengabaikan, beri komentar alasan (`// diabaikan: resource sudah dibersihkan`).
- Jangan `return`/`throw` di `finally` — menimpa exception yang sedang aktif.

## Dokumentasi & Tipe

- JSDoc untuk fungsi publik/API bersama bila tidak memakai TypeScript:
  ```js
  /**
   * Menghitung total setelah pajak.
   * @param {number} subtotal
   * @param {number} taxRate - Pajak dalam desimal (0.1 = 10%).
   * @returns {number}
   */
  ```
- Gunakan `//` untuk komentar penjelasan *why*, bukan *what*; hapus kode yang dikomentari (riwayat ada di git).
- Hindari `* eslint-disable` tanpa alasan; bila wajib, sertakan alasan specific dan sesempit mungkin.

## Formatting

- Ikuti ESLint + Prettier proyek (indentasi, semicolon, quote, baris maksimal). Bila belum ada, tetapkan satu konvensi lalu konsisten di seluruh repo.
- Urutan pernyataan: impor → konstanta → fungsi/klas → eksekusi entrypoint.
