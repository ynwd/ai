# Kasus Tepi, Error, Konkurensi & Kebersihan Suite

## Kasus Tepi & Error yang Wajib Diuji

Gunakan *table-driven test* agar cakupan batas mudah dibaca dan diperluas:

```ts
const cases = [
  { name: "kosong", input: "", ok: false },
  { name: "batas bawah", input: "a", ok: true },
  { name: "batas atas", input: "a".repeat(80), ok: true },
  { name: "melebihi batas", input: "a".repeat(81), ok: false },
  { name: "karakter Unicode", input: "Äж🚀", ok: true },
];
it.each(cases)("$name", ({ input, ok }) => {
  expect(validate(input)).toBe(ok);
});
```
Kategori yang sering terlewat:
- **Null/undefined/empty**, nilai nol/negatif, overflow integer, presisi desimal & mata uang.
- **Batas panjang** string/array/body, pagination `limit=0` atau sangat besar, Unicode/normalisasi & timezone.
- **Error eksternal**: upstream 500, timeout/abort, koneksi DB putus, payload tak valid, webhook tanda tangan salah.
- **Idempotensi & retry**: permintaan yang diulang tidak membuat duplikat (idempotency key), retry tidak melempar error bertingkat tanpa batas.
- **Handler error**: `catch` wajib melakukan sesuatu (assert/mencatat/mengembalikan respons); `catch {}` kosong dilarang karena menyembunyikan bug.
- **Keamanan dasar**: otorisasi lintas pengguna/tenant ditolak (`403`/`404`), input injeksi ditolak, token/rahasia tidak muncul di log/error.

## Timeout, Shutdown & Konkurensi

```go
func TestGracefulShutdown(t *testing.T) {
    ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
    defer cancel()
    srv := newTestServer(t)
    // kirim request in-flight, lalu minta shutdown
    if err := srv.Shutdown(ctx); err != nil { t.Fatalf("shutdown gagal: %v", err) }
    // pastikan in-flight selesai & pool tertutup
}
```
- Uji **timeout** dengan batas kecil + fake clock/injeksi, bukan menunggu timeout produksi yang panjang.
- Uji **graceful shutdown** (`SIGTERM`/`server.close`): berhenti menerima request baru, in-flight selesai, resource tertutup, dan ada batas waktu paksa agar proses tidak menggantung.
- Uji **konkurensi**: beberapa goroutine/promise melakukan update pada resource yang sama, dua permintaan dengan idempotency key identik, atau duatransaksi yang bertabrakan; pastikan tidak ada *lost update*, duplikat, atau data korup.
- Uji **cancellation**: membatalkan `AbortController`/`context` menghentikan kerja & membersihkan resource.

## Coverage Bermakna

- **Ukur perilaku, bukan baris**: 100% baris dengan assertion dangkal tidak bernilai; dari laporan coverage, tanyakan *"cabang bisnis / jalur error mana yang belum dibuktikan?"*.
- Tetapkan *threshold* pada paket/modul kritis (mis. 80% cabang untuk domain inti), bukan angka tunggal yang memaksa tes kosong pada kode GENERATED/ui trivial.
- Kecualikan kode yang memang tidak perlu diuji (generated, migration, entrypoint tipis) secara eksplisit & terdokumentasi, bukan dengan menonaktifkan pelaporan seluruhnya.
- Tinjau mutasi kecil secara manual: bila mengubah operator/ kondisi tidak membuat tes gagal, tambahkan assertion yang lebih tajam (*mutation testing* bila tersedia).

## Kebersihan Suite & Rahasia

| Aturan | Alasan | Tindakan |
| --- | --- | --- |
| Tanpa `.only` / `fit` / `fdescribe` | Mengunci suite & menyembunyikan kegagalan | Hapus sebelum commit; gate CI menolak |
| `.skip` / `xit` / `t.Skip` hanya dengan alasan | Menyembunyikan regresi | Tambahkan komentar alasan + nomor tiket + tanggal tinjau |
| Tanpa `console.log` | Bukan assertion, membocorkan data ke log CI | Pakai `expect`/`assert`; hapus debug |
| Tanpa kredensial asli | Fixture/snapshot ikut ter-commit & terbocor | Pakai dummy jelas palsu atau injeksi secret CI; rotasi dulu bila bocor |
| Tanpa PII produksi | Pelanggaran privasi & data uji tidak realistis | Buat data sintetis dengan generator deterministik |

Contoh skip yang dapat diterima:
```ts
// alasan: butuh kredensial sandbox payment gateway yang hanya tersedia di job nightly (TICKET-1234)
it.skip("refund lintas provider", async () => { /* ... */ });
```
Sebelum merge, jalankan pemeriksaan statis:
```sh
sh .opencode/skills/testing-standards/scripts/check-testing.sh tests/
```
dan pastikan `Ringkasan: 0 error` (warning ditinjau satu per satu).

## Contoh Uji Konkurensi & Idempotensi

```ts
it("idempotency key yang sama tidak membuat duplikat", async () => {
  const req = () => client.post("/payments", { amount: 100 }, { headers: { "Idempotency-Key": "k-1" } });
  const [a, b] = await Promise.all([req(), req()]);
  expect(a.data.id).toBe(b.data.id);
  expect(await repo.countByKey("k-1")).toBe(1);
});
```
```go
func TestConcurrentTransfer(t *testing.T) {
    var wg sync.WaitGroup
    for i := 0; i < 10; i++ {
        wg.Add(1)
        go func() { defer wg.Done(); _ = transfer(ctx, from, to, 1) }()
    }
    wg.Wait()
    // pastikan saldo akhir konsisten & tidak ada lost update
}
```
- Uji konkurensi dengan jumlah goroutine/promise yang cukup untuk memicu interleaving, lalu **assert state akhir** (saldo, jumlah baris, versi optimis), bukan hanya "tidak error".
- Bila sistem memakai *lock* atau transaksi dengan isolasi tertentu, uji juga jalur konflik (mis. `409 Conflict`) dan retry yang tetap aman.
- Jalankan uji ini dengan `-race`/mode paralel di CI; bila gagal hanya saat paralel, perbaiki sinkronisasi atau isolasi data, jangan menonaktifkan paralelisme.

## Checklist Review

- [ ] Kasus tepi, error, timeout/abort, shutdown, dan konkurensi diuji pada jalur kritis.
- [ ] Tidak ada `catch {}` kosong; kegagalan selalu diverifikasi atau diteruskan.
- [ ] Coverage dibaca sebagai bukti perilaku, bukan sekadar angka.
- [ ] Tidak ada `.only` tertinggal; `.skip`/`t.Skip` memiliki komentar alasan & tiket.
- [ ] Fixture/snapshot bebas rahasia asli, token, dan PII produksi.
