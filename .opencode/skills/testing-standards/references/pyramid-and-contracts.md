# Piramida Tes, Quality Gate & Contract Testing

## Piramida Tes

| Level | Cakupan | Kecepatan | Dependensi | Contoh alat |
| --- | --- | --- | --- | --- |
| **Unit** (basis, ~70%) | Fungsi/metode murni, skema, kalkulasi, aturan bisnis | Milidetik, paralel | Tidak ada I/O nyata | `node:test`, Vitest, Jest, `go test`, `pytest` |
| **Integrasi** (~20%) | Batas HTTP/DB/queue/cache, transaksi, serialisasi | Detik | DB sementara / Testcontainers, port ephemeral | Supertest, `httptest`, `pytest` + container |
| **E2E** (~10%) | Alur kritis lintas layanan/UI, perdagangan/otentikasi | Puluhan detik | Sistem berjalan penuh | Playwright, Cypress, Cucumber |

Aturan praktis:
- **Jangan menduplikasi assertions di semua level**: logika bisnis diuji sekali di unit; integrasi membuktikan wiring (route → service → DB → serialisasi); E2E membuktikan alur pengguna, bukan detail internal.
- Unit test memakai *test double* hanya pada batas eksternal (jam, RNG, klien HTTP), bukan men-stub semua modul internal sampai tidak ada perilaku nyata yang diuji.
- E2E mahal dan rapuh: pilih sedikit skenario bernilai tinggi, beri timeout jelas, dan jalankan pada data seed yang terisolasi per run.
- Tambahkan uji *smoke* pasca-deploy untuk memastikan konfigurasi produksi (env, migrasi, koneksi) benar.

## Quality Gate CI

```sh
# Contoh urutan cepat → lambat agar kegagalan langsung terlihat
npm run lint && npm test && npm run test:integration
go test -race -count=1 ./...
pytest -q
sh .opencode/skills/testing-standards/scripts/check-testing.sh .
```
- **Fail fast**: jalankan lint & unit lebih dulu; integrasi/E2E menyusul. Jangan mengabaikan kegagalan tes demi pipeline hijau.
- **Hermetik**: tidak bergantung pada layanan publik, tanggal hari ini, atau data produksi; cache CI hanya untuk dependensi yang di-pin.
- **Paralel aman**: suite harus lolos bila tiap file/tes berjalan paralel dan dalam urutan acak (`--randomize`, `go test -shuffle=on`).
- **Artifact**: simpan laporan JUnit, coverage, dan log kegagalan agar insiden mudah direproduksi; hasilkan SBOM/audit sesuai `appsec-standards`.
- **Branch protection**: wajib lolos gate sebelum merge ke `main`; perubahan skema/API wajib melalui pengecekan kompatibilitas & contract test.

## Contract Testing Konsumen–Produsen

Kontrak mendefinisikan ekspektasi konsumen (request, response, status, skema) dan diverifikasi terhadap produsen secara otomatis agar perubahan tidak memecah layanan lain.

```ts
// Konsumen (Pact/Vitest): tentukan interaksi yang diharapkan
await provider.addInteraction({
  state: "pesanan dengan id ord_1 tersedia",
  uponReceiving: "permintaan detail pesanan",
  withRequest: { method: "GET", path: "/orders/ord_1" },
  willRespondWith: {
    status: 200,
    headers: { "Content-Type": "application/json" },
    body: { id: "ord_1", total: 15000, currency: "IDR" },
  },
});
```
Alur yang direkomendasikan:
1. Konsumen menerbitkan kontrak (Pact broker / artifact versi) dari test suite-nya.
2. Produsen menjalankan *verification* terhadap kontrak terbaru di CI sebelum deploy (`can-i-deploy`).
3. Perubahan yang *breaking* (hapus field, ubah tipe, persempit enum) ditolak; perubahan kompatibel (tambah field opsional) diizinkan dengan versi/versioning yang jelas (lihat `api-design-standards`).
4. Untuk event async (Kafka/SQS), validasi skema Avro/JSON Schema dengan *schema registry* dan uji kompatibilitas backward/forward.
5. Lengkapi dengan validasi OpenAPI di runtime/CI untuk memastikan implementasi sesuai dokumentasi.

## Memilih Level yang Tepat

| Pertanyaan | Level |
| --- | --- |
| Apakah rumus diskon benar untuk batas nilai? | Unit |
| Apakah route mengembalikan 400 untuk payload invalid? | Integrasi |
| Apakah transaksi rollback saat stok habis? | Integrasi (DB nyata) |
| Apakah perubahan field `total` memecah layanan invoice? | Contract |
| Apakah pengguna bisa checkout dari browser hingga lunas? | E2E |

## Contoh Tes Integrasi HTTP + DB

```ts
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { startTestApp } from "../test/helpers.js";

let app: Awaited<ReturnType<typeof startTestApp>>;
beforeEach(async () => { app = await startTestApp(); });   // port ephemeral + DB sementara
afterEach(async () => { await app.close(); });             // server + pool tertutup

describe("POST /orders", () => {
  it("menolak jumlah nol dengan 400", async () => {
    const res = await app.request("/orders", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ qty: 0 }),
    });
    expect(res.status).toBe(400);
  });

  it("membuat pesanan lalu rollback saat stok kurang", async () => {
    await expect(app.createOrder({ qty: 999 })).rejects.toThrow(/stok/);
    expect(await app.countOrders()).toBe(0);
  });
});
```
- Helper `startTestApp` menjalankan migrasi yang sama dengan produksi, membuat schema/DB baru per suite atau per tes, dan mengembalikan `close()` yang menutup server, pool, serta timer.
- Hindari menguji ulang aturan validasi yang sudah diuji di unit pada tiap endpoint; cukup buktikan bahwa batas HTTP terpasang (status `400`, `Content-Type`, body error) dan transaksi berperilaku benar.
- Untuk Go, gunakan `httptest.NewServer` + `t.Cleanup(srv.Close)` dan `context.WithTimeout` pada tiap request agar tes integrasi tidak pernah menggantung.

## Checklist Review

- [ ] Piramida terimbang: unit cepat dominan, integrasi di batas nyata, E2E terbatas & stabil.
- [ ] Quality gate menjalankan lint, unit, integrasi, race/sanitizer, dan pemeriksaan statis.
- [ ] Semua tes lulus baca paralel & urutan acak; tidak ada dependensi jaringan publik.
- [ ] Kontrak konsumen–produsen terverifikasi untuk API/event lintas layanan.
- [ ] Kegagalan CI tidak pernah "dilewati" dengan menonaktifkan tes.
