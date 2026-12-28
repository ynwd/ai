# Reuse-First, DRY yang Sehat, SSOT & Stdlib-First

## 1. Inventarisasi sebelum membuat sesuatu yang baru

Lakukan pencarian singkat sebelum menambah file atau helper:

```sh
git ls-files 'src/*' 'internal/*' | head -100
grep -Rni "fungsi_yang_dicari\|nama_domain\|format\|parse" src/ internal/ --include='*.ts' --include='*.go' --include='*.py'
```

Urutan keputusan yang benar:

1. **API bawaan bahasa/runtime** sudah menyelesaikannya? → pakai stdlib.
2. **Komponen/utilitas bersama di repo** sudah ada? → pakai langsung atau perluas modul tersebut.
3. **Pustaka yang sudah terpasang** di manifest sudah punya fasilitas itu? → pakai, jangan menambah paket sejenis.
4. **Perlu lapisan baru?** → hanya bila ada tanggung jawab baru yang jelas: validasi, kebijakan keamanan, adaptasi kontrak antar batas, atau titik injeksi untuk pengujian.

### Wrapper boleh vs dilarang

```js
// DILARANG: pass-through murni, hanya mengganti nama
function isArray(value) { return Array.isArray(value); }
const getUserName = (u) => getUserName(u); // tidak menambah apa pun

// BOLEH: menambah kebijakan/batas yang memang tanggung jawab lapisan ini
function parsePositiveInt(raw) {
  const n = Number(raw);
  if (!Number.isSafeInteger(n) || n <= 0) throw new RangeError("harus bilangan bulat positif");
  return n;
}
```

Bila sebuah komponen existing hampir cocok tetapi perlu satu penyesuaian, **perbaiki komponen bersama tersebut** (dengan tes) agar semua pemanggil mendapat manfaat, daripada membuat salinan lokal yang perlahan menyimpang.

## 2. DRY & Single Source of Truth (SSOT)

DRY yang berharga menyatukan **pengetahuan**, bukan sekadar teks yang mirip:

| Pengetahuan | Sumber kebenaran tunggal |
| --- | --- |
| Skema request/response & validasi | Zod/Valibot, OpenAPI, atau struct Go yang dipakai ulang |
| Daftar status/enum | Konstanta/tipe turunan (`as const`, `enum`, union) |
| Token warna/spasi/tipografi | CSS custom properties / `@theme` (`css-standards`, `tailwind-standards`) |
| Pesan error & status code | Satu modul error/response (`api-design-standards`) |
| Format tanggal/uang | Satu fungsi berbasis `Intl` |
| State turunan | Dihitung saat render/hitung, bukan disalin ke state lain (`react-standards`) |

### Tanda *wrong abstraction*

- Helper menerima ≥ 3 boolean/opsi mode untuk membedakan pemanggil.
- Di dalam helper ada `if (mode === "A") ... else if (mode === "B") ...` yang tidak punya logika bersama selain pemanggilan fungsi berbeda.
- Setiap pemanggil baru selalu menambah cabang, bukan memakai ulang perilaku inti.

Solusinya: kembalikan ke fungsi kecil yang spesifik per kasus, dan biarkan duplikasi kecil tetap ada sampai pola bersama yang stabil benar-benar jelas (lihat `simplicity-and-yagni.md`, Rule of Three).

## 3. Stdlib-first per stack

| Kebutuhan | JS / TS / Node / Bun | Go | Python |
| --- | --- | --- | --- |
| URL & query | `URL`, `URLSearchParams` | `net/url` | `urllib.parse` |
| Tanggal & format | `Intl.DateTimeFormat`, `Intl.NumberFormat` | `time`, `fmt` | `datetime`, `zoneinfo` |
| Kloning data | `structuredClone` | copy struct/slice eksplisit | `copy`, `dataclasses.replace` |
| UUID / acak aman | `crypto.randomUUID`, `crypto.randomBytes` | `crypto/rand` | `secrets`, `uuid` hanya bila perlu format RFC khusus |
| filesystem | `node:fs/promises`, `Bun.file` | `os`, `path`, `io` | `pathlib`, `shutil` |
| HTTP + timeout | `fetch` + `AbortSignal.timeout` | `net/http` + `context.WithTimeout` | `urllib`, `http.client` (atau `httpx` bila butuh fitur lanjutan) |
| Koleksi & algoritma | `Array.prototype.*`, `Map`, `Set` | `slices`, `maps`, `cmp`, `sort` | `itertools`, `functools`, `collections` |
| Parsing/validasi | `JSON.parse` + validator skema di batas | `encoding/json` + validasi | `json` + validasi |
| Kompresi/hash | `node:zlib`, `node:crypto` | `compress/*`, `crypto/*` | `zlib`, `hashlib` |

**Pengecualian yang wajar**: Argon2id/bcrypt untuk password, `zod`/`valibot` untuk validasi skema kompleks, `pact`/`openapi` tooling untuk contract test, serta pustaka kriptografi/standar yang diaudit. Bedanya: kebutuhan ini **tidak** diselesaikan memadai oleh stdlib, dan manfaat keamanan/kontraknya lebih besar daripada biaya dependensi.

## 4. Evaluasi dependensi baru

Sebelum menambah paket, jawab:

1. Apakah stdlib/runtime sudah punya API ekuivalen? (Tolak paket mikro: `left-pad`, `is-odd`, `is-number`, `array-flatten`, `clone`, `moment` untuk format dasar.)
2. Berapa transitif dependensi & ukuran bundle-nya? Apakah berjalan di browser/server yang ditargetkan?
3. Lisensi, perawatan (terakhir rilis), dan hasil audit CVE (`npm audit`, `govulncheck`, `pip-audit`) bagaimana?
4. Apakah versi dipin eksak + lockfile di-commit (`appsec-standards`, `devops-standards`)?
5. Bisakah kita menghapus/mengganti paket lama saat menambah yang baru (netral atau negatif jumlah dependensi)?

Catat alasan dependensi baru di PR/commit; bila ragu, pilih stdlib.

## 5. Checklist review reuse

- [ ] Tidak ada helper baru yang merupakan salinan fungsi stdlib/komponen bersama.
- [ ] Tidak ada wrapper pass-through tanpa nilai tambah.
- [ ] Kontrak, enum, token, dan format hanya didefinisikan sekali.
- [ ] Dependensi baru memiliki justifikasi, versi pin, dan lockfile yang diperbarui.
- [ ] Duplikasi ≥ 3 kemunculan sudah diekstrak **atau** alasan tidak mengekstraknya jelas (pola belum stabil).
