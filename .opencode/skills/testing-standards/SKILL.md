---
name: testing-standards
description: Standar strategi pengujian dan QA lintas stack — piramida tes & quality gate, batas unit/integrasi/E2E, contract testing, determinisme dengan fake clock, isolasi data & cleanup, uji kasus tepi/konkurensi/shutdown, serta coverage bermakna. Gunakan saat menulis, meninjau, atau memperbaiki tes, fixture, dan pipeline pengujian.
---

# Testing Standards & Best Practices

Standar pengujian yang berlaku untuk JS/TS (Vitest/Jest/`node:test`/Bun), Go (`testing`/`testify`), dan Python (`pytest`). Tujuan utamanya: tes yang **deterministik, cepat, terisolasi, dan benar-benar membuktikan perilaku**, bukan sekadar mengejar angka coverage.

## Prinsip Inti

1. **Piramida tes & quality gate.** Mayoritas tes adalah unit cepat, diikuti integrasi pada batas nyata (HTTP/DB/queue), lalu sedikit E2E untuk alur kritis; quality gate CI menjalankan lint, tes deterministik, race/sanitizer, dan audit keamanan sebelum merge.
2. **Tes sesuai level & batasnya.** Unit menguji satu unit logika murni dengan cepat; integrasi menguji sambungan antar komponen (mock hanya dependensi eksternal); E2E menjalankan sistem penuh untuk alur pengguna utama, bukan menguji detail implementasi.
3. **Kontrak konsumen–produsen.** Untuk API/gRPC/event antar layanan, validasi skema/openapi dan contract test (mis. Pact) agar perubahan produsen tidak memecah konsumen tanpa terdeteksi.
4. **Deterministik mutlak.** Dilarang tidur nyata (`time.Sleep`, `setTimeout` untuk sinkronisasi), `Math.random()`/`Date.now()` tanpa fake clock, atau bergantung pada jam/waktu/urutan jaringan; pakai fake clock, *eventually/await condition*, dan injeksi dependensi.
5. **Isolasi data & cleanup resource.** Setiap tes menyiapkan data sendiri, memakai DB/in-memory atau container sementara, dan menutup server, pool, file, timer, serta proses di `afterEach`/`t.Cleanup`/`defer`; tes tidak boleh saling memengaruhi atau bergantung pada urutan eksekusi.
6. **Uji jalur sulit, bukan hanya happy path.** Sertakan kasus tepi (`null`, kosong, batas panjang), error, timeout/abort, `graceful shutdown`, retry/idempotensi, konkurensi, dan otorisasi negatif; jalankan `-race`/sanitizer bila tersedia.
7. **Coverage bermakna & rahasia terlindungi.** Ukur cabang bisnis dan skenario risiko, bukan sekadar persentase; tidak ada `.only`/`.skip` tertinggal tanpa alasan tertulis; kredensial asli tidak pernah masuk fixture, snapshot, atau log tes.

## Workflow Standar

### 1. Inspeksi dulu
Baca konfigurasi test runner, script CI, fixture, dan utilitas Mock/clock yang sudah ada. Jalankan suite penuh sekali untuk memastikan baseline (termasuk tes yang di-skip).

### 2. Susun piramida & quality gate
```sh
# Contoh quality gate lintas stack (sesuaikan dengan proyek)
npm run lint && npm test && npm run test:integration
go test -race ./...
pytest -q
```
- Unit: cepat (< ms per kasus), tanpa I/O jaringan/DB nyata, bisa dijalankan paralel.
- Integrasi: HTTP pada port ephemeral + DB sementara/Testcontainers; uji batas serialisasi, status code, transaksi, dan error.
- E2E: jumlah kecil, alur kritis (login → transaksi → konfirmasi), data seed terisolasi, dan timeout jelas.
- Cadangkan *contract test*/validasi OpenAPI untuk setiap perubahan skema yang dikonsumsi layanan lain.

### 3. Tulis tes deterministik
```ts
import { describe, it, expect, vi, afterEach } from "vitest";

afterEach(() => vi.useRealTimers());

it("mengembalikan total", async () => {
  await expect(calc(1)).resolves.toBe(1);
});

it("menghitung kedaluwarsa dengan fake clock", () => {
  vi.useFakeTimers();
  vi.setSystemTime(new Date("2026-01-01T00:00:00Z"));
  expect(isExpired("2026-01-02T00:00:00Z")).toBe(true);
});
```
- Go: injeksi `clock` / `context.WithTimeout`, hindari `time.Sleep`; pakai channel & `select` dengan batas waktu atau assertion eventually yang polling kondisi.
- Python: `freezegun`/`pytest` fixture `monkeypatch` untuk waktu & RNG, `tmp_path` untuk file sementara.
- Tunggu **kondisi** (`await expect(...).resolves`, polling dengan deadline), bukan durasi tetap; jangan memakai `setTimeout` atau `time.Sleep` sebagai sinkronisasi.
- Deterministikkan RNG/UUID lewat injeksi atau stub; jangan `Math.random()`/`Date.now()` langsung di tes.

### 4. Isolasi data & cleanup yang dijamin
```go
func TestRepo(t *testing.T) {
    db := newTestDB(t) // t.Cleanup(func(){ db.Close() })
    // ...
}
```
- Setiap tes membuat data sendiri (ID unik dari counter/fixture tetap), menghapus/meng-rollback setelah selesai, dan tidak bergantung pada state global atau tes sebelumnya.
- Tutup `server`, pool DB, koneksi Redis, stream, file sementara, serta timer/interval di cleanup; dalam Go gunakan `t.Cleanup`/`defer`, di JS `afterEach`, di pytest fixture `yield`.
- Bila memakai shared container, pastikan tes bisa berjalan paralel tanpa tabrakan (schema/table per tes atau transaksi yang di-rollback).

### 5. Cakup kasus tepi, error & konkurensi
- Tabel kasus: input kosong, `null`/`undefined`, batas minimum/maksimum, karakter Unicode, format salah, dan nilai negatif.
- Uji jalur gagal: error jaringan, timeout/abort, retry idempotensi, konflik konkurensi, dan `SIGTERM`/graceful shutdown (in-flight selesai, resource tertutup).
- Uji keamanan dasar: otorisasi lintas pengguna/tenant, validasi input berbahaya, dan tidak ada rahasia di log/error.
- Jalankan `go test -race ./...`, sanitizer/ASAN bila tersedia, serta tes paralel (`vitest --pool`, `pytest -n`) untuk mendeteksi race dan kebocoran state.

### 6. Coverage bermakna & kebersihan suite
- Tetapkan threshold pada jalur bisnis kritis (bukan angka global yang dipaksakan); tinjau baris yang tidak tercakup dan hapus kode mati atau tambahkan tes yang relevan.
- Sebelum merge: pastikan tidak ada `.only`, `fit`, `fdescribe`, `time.Sleep`, `catch {}` kosong, atau `.skip`/`t.Skip` tanpa komentar alasan (mis. `// alasan: fitur eksternal belum tersedia di CI` + tiket).
- Rahasia untuk tes memakai dummy yang jelas tidak valid atau di-injeksi dari secret store CI; **jangan** menaruh API key asli di fixture/snapshot.

### 7. Verifikasi
```sh
sh .opencode/skills/testing-standards/scripts/check-testing.sh tests/
```
Semua ERROR wajib diperbaiki; WARNING ditinjau dan dibenarkan bila memang diperlukan.

### 8. Laporkan hasil
Sampaikan jumlah & level tes yang dijalankan, kasus tepi/konkurensi yang diuji, hasil race/coverage, serta alasan untuk tes yang dilewati.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Logika murni / utilitas | Unit test, tanpa I/O, paralel aman |
| HTTP + DB / queue | Integration test dengan port ephemeral & DB sementara |
| Alur pengguna lintas layanan | E2E terbatas pada jalur kritis |
| Perubahan skema antar layanan | Contract test (Pact) + validasi OpenAPI/JSON Schema |
| Menunggu hasil async | `await expect(...)` / polling kondisi ber-deadline |
| Waktu & timer | Fake clock (`vi.useFakeTimers`, `clock`, `freezegun`) |
| Random/UUID deterministik | Injeksi RNG atau stub yang dapat diprediksi |
| File & direktori uji | `tmp_path` / `t.TempDir()` + cleanup otomatis |
| Deteksi race Go | `go test -race ./...` |
| Melewati tes sementara | `.skip`/`t.Skip` **dengan komentar alasan & tiket** |
| Data sensitif di tes | Dummy/fake yang tidak valid; injeksi dari secret CI |

## Larangan Keras

- `it.only`, `test.only`, `describe.only`, `fit`, `fdescribe`, atau pengunci suite lain yang tertinggal di kode yang di-commit.
- `time.Sleep(` di tes Go, `await new Promise(r => setTimeout(r, N))` untuk sinkronisasi, atau tidur nyata untuk menunggu efek async.
- `catch {}` kosong atau `except: pass` yang menelan kegagalan tanpa pernyataan/assert.
- `Math.random()` atau `Date.now()` langsung sebagai penentu perilaku yang diuji tanpa fake clock/injeksi.
- `.skip`/`xit`/`xtest`/`t.Skip` tanpa komentar alasan tertulis; menonaktifkan tes untuk membuat CI hijau.
- Kredensial asli (`AKIA...`, `ghp_...`, `sk-...`, `xox...`, PEM, `password: "..."`), PII produksi, atau dump DB produksi di fixture/snapshot.
- Tes yang bergantung pada urutan eksekusi, state global, jam sistem, jaringan publik, atau port tetap yang bentrok.
- `console.log` sebagai pengganti assertion; mengejar coverage angka dengan tes tanpa assert yang bermakna.

## Referensi

- `references/pyramid-and-contracts.md` — piramida tes, quality gate CI, batas unit/integrasi/E2E, contract testing.
- `references/determinism-and-isolation.md` — fake clock, RNG, determinisme, isolasi data, cleanup resource, sanitizer.
- `references/edge-cases-and-quality-gate.md` — kasus tepi/error/timeout/shutdown/konkurensi, coverage bermakna, rahasia di tes.
- `scripts/check-testing.sh` — pengecekan statis read-only (butuh `python3`).
