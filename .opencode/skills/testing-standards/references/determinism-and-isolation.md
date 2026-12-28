# Determinisme, Fake Clock, Isolasi Data & Cleanup

## Mengapa Determinisme Wajib

Tes yang bergantung pada jam sistem, RNG, urutan goroutine, atau latensi jaringan akan *flaky*: lolos di lokal, gagal di CI, lalu melemahkan kepercayaan tim. Setiap sumber nondeterminisme harus dikendalikan secara eksplisit lewat injeksi atau test double.

### Dilarang: tidur nyata sebagai sinkronisasi

```ts
// SALAH: menunggu durasi tetap, lambat & masih bisa gagal di mesin sibuk
await new Promise((r) => setTimeout(r, 500));
expect(await repo.get(id)).toBe("selesai");
```
```go
// SALAH
time.Sleep(200 * time.Millisecond)
```
```ts
// BENAR: tunggu kondisi dengan deadline, atau pakai event/await yang tepat
await vi.waitFor(async () => {
  expect(await repo.get(id)).toBe("selesai");
}, { timeout: 1000 });
```
- Bila sistem memakai *event/queue*, konsumsi event atau gunakan hook/await dari proses yang diuji, bukan menebak durasi.
- Bila polling tak terelakkan, gunakan helper *eventually* dengan interval kecil dan deadline jelas — bukan `time.Sleep` satu kali yang rawan race.
- `setTimeout` boleh dipakai **hanya** untuk memverifikasi perilaku timer yang memang diuji, dengan fake timer — bukan untuk sinkronisasi.

### Fake Clock & RNG

```ts
import { afterEach, vi } from "vitest";
afterEach(() => vi.useRealTimers());

it("menolak token kedaluwarsa", () => {
  vi.useFakeTimers();
  vi.setSystemTime(new Date("2026-06-01T00:00:00Z"));
  expect(verifyToken("expired-token")).toBe(false);
});
```
```go
// Injeksi clock agar produksi & tes memakai antarmuka yang sama
type Clock interface { Now() time.Time }
func IsExpired(c Clock, exp time.Time) bool { return !c.Now().Before(exp) }
```
- Python: `freezegun.freeze_time("2026-06-01")` atau fixture `monkeypatch` pada penyedia waktu.
- Injeksi generator ID/UUID/RNG (`crypto.randomUUID` dibungkus interface) bila tes membutuhkan nilai tetap; jangan memanggil `Math.random()`/`Date.now()` langsung di assertion.
- Kembalikan timer asli di cleanup (`vi.useRealTimers()`) agar tes lain tidak terpengaruh.

## Isolasi Data

- **Satu tes = satu dunia**: buat data dengan fixture/factory per tes, jangan mengandalkan seed global yang dimodifikasi bersama.
- Gunakan **DB sementara** (SQLite in-memory yang kompatibel, database per tes, atau Testcontainers) dan migrasi skema yang sama dengan produksi; hindari DB bersama tanpa isolasi transaksi/schema.
- Untuk DB bersama, bungkus tiap tes dalam transaksi yang di-rollback, atau beri prefix/schema unik per worker; pastikan seed tidak bocor antar tes paralel.
- Port: gunakan `listen(0)` / port ephemeral, bukan port tetap yang bisa bentrok saat suite paralel.
- Hindari dependensi pada jam, zona waktu lokal, locale OS, atau variabel lingkungan mesin; set `TZ=UTC` dan locale eksplisit di konfigurasi tes bila diperlukan.

## Cleanup Resource yang Dijamin

```go
func TestServer(t *testing.T) {
    srv := newTestServer(t)
    t.Cleanup(func() { _ = srv.Close() })
    // req := httptest.NewRequest(...) ...
}
```
```ts
let server: Server;
let pool: Pool;
beforeEach(async () => { ({ server, pool } = await startTestStack()); });
afterEach(async () => {
  await server.close();
  await pool.end();
  vi.useRealTimers();
  vi.restoreAllMocks();
});
```
- Yang **wajib** ditutup: HTTP server, koneksi/pool DB & Redis, consumer/queue, file sementara, watcher, interval/cron, timer, dan child process.
- Python: `tmp_path` dan fixture `yield` menjamin pembersihan; Go: `t.TempDir()`, `t.Cleanup`, `defer`; JS/TS: `afterEach`/`afterAll` + `try/finally`.
- Cleanup harus tetap berjalan bila assertion gagal; jangan menaruh pembersihan setelah `expect(...)` tanpa `finally`/hook.
- Pastikan tidak ada goroutine/promise yang masih berjalan setelah tes selesai (bocor resource menyebabkan suite lambat atau hang).

## Sanitizer & Race Detector

- Go: jalankan `go test -race -count=1 ./...`; hindari cache saat memverifikasi perbaikan race.
- C/C++ atau native: aktifkan ASan/UBSan/TSan bila toolchain mendukung.
- JS/TS: jalankan suite dengan mode paralel untuk menyingkap state bersama; periksa `unhandledRejection` dan timer yang tidak dibersihkan.
- Bila ditemukan race, perbaiki sinkronisasi (mutex/channel/transaksi DB), **jangan** menambah `time.Sleep` atau menonaktifkan tes.

## Checklist Review

- [ ] Tidak ada `time.Sleep`, `setTimeout` sinkronisasi, atau penantian durasi tetap.
- [ ] Waktu & RNG dikendalikan dengan fake clock/injeksi; timer dikembalikan di cleanup.
- [ ] Tiap tes membuat & membersihkan datanya sendiri; bisa paralel & urutan acak.
- [ ] Server, pool, file, timer, dan proses ditutup di `t.Cleanup`/`afterEach`/`yield`.
- [ ] `-race`/sanitizer dijalankan di CI dan bersih.
