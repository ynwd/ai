---
name: engineering-principles-standards
description: Prinsip dasar software engineering lintas stack — KISS, YAGNI, DRY (+ batas wrong abstraction), stdlib-first & dependensi minimal, reuse sebelum membuat lapisan/helper baru, SSOT, kohesi/SRP, komposisi, fail-fast, keterbacaan, dan optimasi berbasis ukuran. Gunakan saat merancang, menulis, merefactor, atau mereview kode agar solusi tetap sederhana, minimal, dan mudah dipelihara.
---

# Engineering Principles Standards & Best Practices

Prinsip fondasi yang berlaku untuk **semua** bahasa, runtime, dan lapisan (frontend, backend, data, infra). Skill ini dipakai sebagai **kacamata pertama** sebelum skill spesifik stack: sebelum menambah file, fungsi, dependensi, atau abstraksi, pastikan ia benar-benar diperlukan dan belum tersedia. Tujuannya bukan kode paling pendek, melainkan kode yang **sederhana, jujur, mudah diubah, dan murah dipelihara**.

## Prinsip Inti

1. **KISS — solusi paling sederhana yang benar.** Pilih struktur data dan alur kontrol yang paling mudah dibaca; gunakan early return daripada nested `if`, fungsi polos daripada kelas/framework untuk satu tugas, dan hindari "kode pintar" yang menyembunyikan maksud. Kompleksitas harus dibayar dengan manfaat yang terbukti, bukan kebanggaan arsitektur.
2. **YAGNI — bangun hanya yang dibutuhkan sekarang.** Jangan menambahkan fitur, opsi, flag, hook ekstensibilitas, adapter, atau konfigurasi untuk skenario hipotetis ("nanti mungkin..."). Hapus kode mati, parameter yang tidak dipakai, dan `TODO` spekulatif. Abstraksi diperkenalkan saat kebutuhan kedua/ketiga benar-benar muncul, bukan saat membayangkannya.
3. **DRY yang sehat + SSOT + Rule of Three.** Satu sumber kebenaran untuk kontrak, tipe/DTO, validasi, konstanta, token desain, dan pesan error; state turunan dihitung, bukan disalin. Namun **abstraksi yang salah lebih mahal dari duplikasi kecil**: tarik kesamaan hanya bila pola muncul ≥ 3 kali dan kontraknya stabil; jangan memaksa satu helper generik dengan banyak `if`/opsi hanya untuk menyatukan dua baris yang kebetulan mirip.
4. **Stdlib-first & dependensi minimal.** Sebelum `npm install` / `go get` / `pip install`, cek API bawaan bahasa & runtime (`URL`, `Intl`, `AbortSignal`, `node:fs/promises`, `crypto.randomUUID`, `slices`, `maps`, `errors`, `pathlib`, `itertools`, `sqlite3`, `fetch`). Tambah dependensi hanya bila stdlib tidak memadai, ada kebutuhan keamanan/standar (mis. Argon2id, validator skema, OAuth), atau total biaya pemeliharaan lebih rendah. Setiap dependensi baru wajib dipin versinya, diaudit CVE-nya, dan disebut alasannya.
5. **Reuse dulu — jangan buat lapisan/helper baru kalau sudah ada.** Inventarisasi utilitas, komponen UI, token, skema, endpoint, dan modul bersama yang sudah ada di repo sebelum menulis yang baru. Pakai komponen bersama; bila perlu membungkus, wrapper harus **menambah nilai nyata** (validasi, keamanan, adaptasi kontrak, batas untuk pengujian), bukan sekadar meneruskan argumen (`pass-through`). Hindari *not-invented-here* dan lapisan tipis yang hanya mengganti nama fungsi yang sudah ada.
6. **Kohesi tinggi, coupling rendah (SRP & komposisi).** Satu modul/fungsi punya satu tanggung jawab dan satu alasan berubah; pisahkan batas validasi, logika bisnis, dan I/O. Lebihkan komposisi (props, opsi, fungsi kecil, pipeline) daripada pewarisan berlapis; antarmuka/abstraksi dibuat kecil sesuai konsumen (ISP) dan hanya di batas yang memang perlu diganti atau diuji (DIP proporsional, bukan DI container berat).
7. **Fail fast & eksplisit.** Validasi di batas masuk (body, query, env, pesan queue, `JSON.parse`), periksa error dan bungkus dengan konteks (`%w`, `cause`), serta kembalikan tipe yang jelas. Dilarang menelan kegagalan (`catch {}` kosong, `except: pass`), memakai `any`/`@ts-ignore`, atau menyimpan state global tersembunyi; injeksi dependensi (clock, RNG, klien) agar perilaku dapat diprediksi dan diuji.
8. **Inkremen, terukur, dan mudah dipelihara.** Kirim perubahan kecil yang dapat diuji dan di-rollback (slice vertikal end-to-end), bukan *big-bang refactor* tanpa jaminan. Utamakan keterbacaan (nama domain yang jelas, fungsi pendek, komentar yang menjelaskan *mengapa*), jalankan lint/checker/test sebagai bagian dari definisi selesai, dan optimasi hanya setelah ada pengukuran/profiling. Aspek keamanan, aksesibilitas, dan observabilitas mengikuti skill khusus (`appsec-standards`, `i18n-design-system-standards`, `observability-standards`), bukan diulang di sini.

## Workflow Standar

### 1. Inspeksi & inventarisasi dulu
```sh
git status --short --branch
```
Baca struktur `src/`/`internal/`, manifest (`package.json`, `go.mod`, `bun.lock`, `pyproject.toml`), komponen bersama, utilitas existing, dan konversi proyek. Sebelum menulis apa pun, jawab: **"Sudah ada tidak yang melakukan ini?"** dan **"Apa yang sudah disediakan runtime/stdlib?"**

### 2. Tegaskan kebutuhan & non-goal (YAGNI)
Tuliskan perilaku yang diminta sekarang dan kriteria penerimaannya. Coret opsi, flag, mode, dan ekstensibilitas yang belum dipakai. Bila kontraknya belum jelas, tanyakan alih-alih menebak lalu membangun lapisan adaptif "buat jaga-jaga".

### 3. Pilih stdlib & komponen yang sudah ada (Stdlib-first + Reuse)
| Kebutuhan | Cek dulu | Keputusan |
| --- | --- | --- |
| Manipulasi string/URL/tanggal | `Intl`, `URL`, `String`, `datetime`, `pathlib` | Pakai stdlib |
| HTTP & timeout | `fetch` + `AbortSignal`, `net/http` + `context` | Pakai stdlib |
| UUID/kriptografi dasar | `crypto.randomUUID`, `crypto/rand`, `secrets` | Pakai stdlib |
| Validasi/Auth/kriptografi lanjutan | Pustaka teruji di ekosistem | Dependensi beralasan + pin versi |
| UI/helper/domain di repo | Modul & komponen bersama existing | Reuse / perluas yang ada, jangan duplikat |

Bila membungkus komponen existing, pastikan wrapper menambah tanggung jawab yang jelas; kalau tidak, panggil langsung komponennya.

### 4. Rancang data & kontrak tunggal (SSOT & KISS)
```ts
// SATU definisi dipakai di validasi, tipe, dan dokumentasi
export const Status = ["baru", "proses", "selesai"] as const;
export type Status = (typeof Status)[number];
export const formatTotal = (cents: number) => new Intl.NumberFormat("id-ID", {
  style: "currency", currency: "IDR",
}).format(cents / 100); // turunan dihitung, bukan disimpan
```
Pilih bentuk data yang benar sebelum memilih algoritma; struktur data yang tepat sering menghilangkan banyak cabang khusus.

### 5. Implementasi terkecil (KISS, SRP, komposisi)
- Fungsi melakukan satu hal, parameter ≤ 5, cabinet kontrol dangkal (early return).
- Batas I/O dan efek samping disuntikkan agar inti logika murni & mudah diuji.
- Tidak ada `class Base*`/`Abstract*` atau pabrik generik sebelum ada ≥ 2 implementasi nyata.
- Contoh **jangan** membuat wrapper pass-through:
  ```js
  // SALAH: lapisan baru tanpa nilai tambah
  const formatDate = (d) => new Intl.DateTimeFormat("id-ID").format(d); // bila hanya dipakai sekali
  function isArray(value) { return Array.isArray(value); }
  // BENAR: panggil stdlib/komponen bersama langsung
  const arr = Array.isArray(value);
  ```

### 6. Tarik kesamaan secara hati-hati (DRY + Rule of Three)
Duplikasi dua kali dengan konteks berbeda masih boleh; pada kemunculan ketiga dengan kontrak stabil, ekstrak satu fungsi/komponen bersama dan uji sekali. Hindari helper "serbaguna" yang menerima banyak boolean/opsi — itu biasanya menandakan dua tanggung jawab yang sebaiknya dipisah.

### 7. Verifikasi & ukur
```sh
sh .opencode/skills/engineering-principles-standards/scripts/check-engineering-principles.sh src/
sh .opencode/scripts/check-all.sh   # seluruh checker + lint/test proyek
```
Semua ERROR wajib diperbaiki. Jalankan lint/typecheck/test relevan; bila ada keluhan performa, lakukan profiling dulu sebelum mengubah struktur. Hapus kode mati dan komentar yang sudah kedaluwarsa.

### 8. Laporkan trade-off
Sebutkan komponen/stdlib yang dipakai ulang, dependensi baru beserta alasannya, abstraksi yang **sengaja ditunda** (YAGNI), dan bukti verifikasi aktual.

## Keputusan Cepat

| Kebutuhan | Prinsip & Tindakan |
| --- | --- |
| Fitur/config/hook "nanti mungkin dipakai" | **YAGNI** — jangan buat sampai ada kebutuhan nyata |
| Ada helper/komponen serupa di repo | **Reuse** — pakai/perluas yang ada, jangan buat lapisan baru |
| Wrapper hanya `return fn(...args)` | **KISS/Reuse** — hapus wrapper, panggil `fn` langsung |
| Fungsi stdlib dibungkus ulang tanpa tambahan | **Stdlib-first** — pakai API bawaan langsung |
| Ingin tambah paket kecil (pad/UUID/deep-clone) | **Stdlib-first** — evaluasi `String.padStart`, `crypto.randomUUID`, `structuredClone` dulu |
| Dua blok kode hampir sama | **Rule of Three** — ekstrak bila pola muncul ≥ 3 kali & stabil |
| Kontrak/tipe/token muncul di banyak tempat | **SSOT** — satu definisi, turunkan sisanya |
| State turunan (total, status, formatted date) | **SSOT/KISS** — hitung saat render, jangan simpan duplikat |
| Banyak `if` bersarang | **KISS** — early return / guard clause |
| Banyak `boolean` option/flag | **YAGNI/SRP** — kemungkinan ada > 1 tanggung jawab |
| Butuh mock clock/RNG/klien di tes | **Fail-fast/Testability** — injeksi di batas, bukan global |
| Error ditangkap tapi tidak ditindaklanjuti | **Fail fast** — bungkus dengan konteks atau propagasikan |
| Ingin optimasi tanpa data | **Ukur dulu** — profiling/benchmark, hindari optimasi dini |
| Perubahan besar lintas modul | **Inkremen** — pecah menjadi slice vertikal yang teruji |

## Larangan Keras

- Membuat lapisan, adapter, atau helper **pass-through** yang hanya meneruskan argumen ke fungsi/komponen yang sudah ada tanpa validasi, transformasi, atau isolating boundary.
- Membuat ulang utilitas stdlib (mis. `isArray`, `padStart`, `deepClone`, `uuid`) atau menambah paket mikro untuk fungsi yang sudah ada di runtime.
- Menambah flag, opsi, abstract class, factory, atau konfigurasi untuk kebutuhan spekulatif; menyisakan `if (false)`, kode mati, atau `TODO`/`FIXME` tanpa alasan & tiket.
- Menyalin blok logika/kontrak yang identik (≥ 6 baris) atau menyimpan literal bisnis yang sama berulang kali alih-alih satu konstanta/token (SSOT).
- Menelan error (`catch {}` kosong, `except: pass`) atau memakai jalan pintas verifikasi (`@ts-ignore`, `@ts-nocheck`, `any`).
- State global yang ditulis diam-diam (`globalThis.x =`, `window.x =`, `global x`) atau *side effect* tersembunyi di modul yang tampak murni.
- Fungsi/god module dengan banyak tanggung jawab, > 5 parameter, atau nesting berlapis yang mengaburkan alur utama.
- Optimasi dini yang mengorbankan keterbacaan tanpa profil/benchmark; refactor besar tanpa tes dan jalur rollback.

## Referensi

- `references/simplicity-and-yagni.md` — KISS, YAGNI, rule of three, inkrementasi & contoh sebelum/sesudah.
- `references/reuse-dry-and-stdlib.md` — inventarisasi reuse, DRY vs *wrong abstraction*, SSOT, stdlib per stack & evaluasi dependensi.
- `references/design-for-change-and-quality.md` — kohesi/SRP, komposisi vs pewarisan, fail fast, keterbacaan, testability & optimasi terukur.
- `scripts/check-engineering-principles.sh` — pengecekan statis read-only (butuh `python3`).
