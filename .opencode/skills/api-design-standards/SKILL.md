---
name: api-design-standards
description: Standar desain API — contract-first OpenAPI 3.1 / protobuf, versioning, kompatibilitas backward, format error konsisten, idempotency, pagination, rate limit & depresiasi bertahap. Gunakan saat merancang, menulis, atau mereview spesifikasi OpenAPI/proto, handler HTTP/gRPC, klien API, atau perubahan kontrak publik.
---

# API Design Standards & Best Practices

Standar untuk API publik dan internal (HTTP/REST dengan OpenAPI 3.1 serta gRPC dengan Protocol Buffers 3): kontrak ditulis lebih dulu, stabil untuk konsumen, aman secara default, dan dapat di-evolusi tanpa memutus klien. Melengkapi `nodejs-standards`, `golang-standards`, dan `database-standards`.

## Prinsip Inti

1. **Contract-first, bukan code-first.** Tulis `openapi.yaml` atau `.proto` lebih dulu, review bersama konsumen, lalu generate server/client/stub dan uji kontrak di CI agar implementasi tidak menyimpang.
2. **Versioning eksplisit & kompatibilitas backward.** Versi mayor di path (`/v1`) atau header (`X-API-Version`) dengan transisi terdokumentasi; perubahan mayor selalu rilis versi baru, perubahan minor hanya menambah field/endpoint opsional.
3. **Status HTTP & format error konsisten.** Gunakan status semantik (`200`, `201`, `202`, `204`, `400`, `401`, `403`, `404`, `409`, `422`, `429`, `500`, `503`) dan satu bentuk error `{ error, code, requestId }` tanpa `err.stack` atau detail internal.
4. **Aman terhadap penyalahgunaan & kebocoran.** HTTPS/TLS wajib, autentikasi & otorisasi per operasi di kontrak, validasi skema input, batas ukuran body, rate limit, timeout, serta redaction data sensitif di log/respons.
5. **Operasi yang dapat diulang dengan aman.** `GET`/`PUT`/`DELETE` idempoten; `POST` yang berdampak ganda memakai `Idempotency-Key` + penyimpanan hasil yang atomik; hindari `requestBody` pada `GET`/`DELETE`.
6. **Pagination & batas hasil yang jelas.** Kembalikan `items`, `nextCursor`/`page` pada daftar besar, batasi `limit` dengan nilai maksimum, dan sertakan `description` pada setiap respons (termasuk `default`).
7. **Depresiasi bertahap & terukur.** Tandai field/endpoint dengan `deprecated: true`, umumkan tanggal akhir, pantau pemakaian versi lama, dan baru hapus setelah periode migrasi plus notifikasi konsumen.

## Workflow Standar

### 1. Inspeksi & tetapkan kontrak
Cari spesifikasi yang sudah ada (`api/*.yaml`, `proto/*.proto`), daftar konsumen, dan kebijakan versi/depresiasi. Tentukan resource, metode, status code, dan batasan sebelum mengubah kode.

### 2. Tulis OpenAPI 3.1 (contract-first)
```yaml
openapi: 3.1.0
info:
  title: Layanan Inventori
  version: 1.0.0
servers:
  - url: https://api.example.com/v1
security:
  - bearerAuth: []
paths:
  /v1/items:
    get:
      operationId: listItems
      parameters:
        - name: limit
          in: query
          schema: { type: integer, minimum: 1, maximum: 100, default: 20 }
      responses:
        '200':
          description: Daftar item berhasil diambil
        '401':
          description: Autentikasi diperlukan
        default:
          description: Error tak tertangani
    post:
      operationId: createItem
      parameters:
        - name: Idempotency-Key
          in: header
          required: true
          schema: { type: string, format: uuid }
      responses:
        '201':
          description: Item dibuat
  /v1/items/{itemId}:
    delete:
      operationId: deleteItem
      parameters:
        - name: itemId
          in: path
          required: true
          schema: { type: string, format: uuid }
      responses:
        '204':
          description: Item dihapus
```
- Setiap operasi punya `operationId` unik, `description` pada **semua** respons (`2xx`, `4xx`, `default`), `servers` dengan `https://`, serta skema request/response eksplisit (`additionalProperties: false` untuk input ketat).
- `GET` dan `DELETE` **tidak** memiliki `requestBody`; kirim filter lewat query/path.
- Format error tunggal di komponen:
  ```json
  { "error": "Item tidak ditemukan", "code": "ITEM_NOT_FOUND", "requestId": "01J..." }
  ```

Detail: `references/openapi-and-versioning.md`.

### 3. Tulis kontrak gRPC / protobuf bila layanan internal
```proto
syntax = "proto3";

package inventory.v1;

option go_package = "example.com/inventory/gen/inventory/v1;inventoryv1";

service InventoryService {
  rpc GetItem(GetItemRequest) returns (GetItemResponse);
}

message GetItemRequest {
  string item_id = 1;
}

message GetItemResponse {
  string id = 1;
  string name = 2;
}
```
- Wajib `syntax = "proto3"` dan `package <layanan>.<versi>`; gunakan nomor field monoton, **jangan pernah** reuse nomor field yang sudah dirilis.
- Tambah field baru opsional; hapus field hanya lewat `reserved` setelah depresiasi; gunakan `google.rpc.Status` untuk error konsisten dan deadline pada tiap panggilan.

Detail: `references/grpc-and-contract-testing.md`.

### 4. Terapkan di implementasi
```ts
app.get("/v1/items", async (req, res) => {
  const limit = Math.min(Number(req.query.limit ?? 20), 100);
  res.setHeader("Cache-Control", "no-store");
  res.json({ items: await store.list(limit), nextCursor: null });
});
```
- Validasi body/query/path/header terhadap skema kontrak; kembalikan `400`/`422` untuk input invalid, `401`/`403` auth, `404` tidak ada, `409` konflik, `429` rate limit, `500` internal.
- **Jangan** mengirim `err.stack`, query SQL, atau konfigurasi internal ke respons; log di server dengan `requestId` yang sama seperti di respons error.
- Idempotency key disimpan atomik bersama hasil operasi; TTL dan konflik kunci (payload berbeda, key sama) menghasilkan `409`.
- Terapkan rate limit per klien/token, `Retry-After` pada `429`, timeout server & klien, serta HTTPS/TLS + header keamanan.

### 5. Evolusi & depresiasi
- Perubahan minor: tambah endpoint/field opsional, tambah enum value (klien harus menoleransi nilai tak dikenal), perbaiki deskripsi.
- Perubahan mayor: ubah tipe/hapus field, ubah semantik, atau ubah status code → rilis `/v2` atau `inventory.v2`, pertahankan versi lama hingga tanggal EOL yang diumumkan.
- Tandai `deprecated: true`, kirim header `Deprecation`/`Sunset`, pantau traffic per versi, dan dokumentasikan panduan migrasi.

### 6. Verifikasi
```sh
sh .opencode/skills/api-design-standards/scripts/check-api-design.sh api/ proto/ src/
```
- Validasi spesifikasi (`spectral lint`, `buf lint`, `buf breaking`) dan uji kontrak (OpenAPI schema validation / `buf mock` / consumer-driven contract) di CI.
- Uji status error, idempotency (retry yang sama dua kali), pagination cursor, rate limit, dan kompatibilitas terhadap versi sebelumnya sebelum rilis.

### 7. Laporkan hasil
Ringkas perubahan kontrak (perubahan minor/major), dampak kompatibilitas konsumen, jadwal depresiasi, serta hasil lint/breaking-change/contract test.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Spesifikasi HTTP publik | OpenAPI 3.1 (`openapi: 3.1.0`) |
| Kontrak internal berkinerja tinggi | `proto3` + `package <service>.v1` |
| Versi API | `/v1/...` di URL atau `X-API-Version` (pilih satu, konsisten) |
| Input invalid | `400`/`422` + `{ error, code, requestId }` |
| Operasi duplikat yang aman | `Idempotency-Key` (POST) / `PUT` idempoten |
| Daftar besar | Cursor/keyset + `limit` dengan batas maksimum |
| Operasi tanpa body | `GET`/`DELETE` (parameter di query/path) |
| Gagal sementara / pembatasan beban | `429` + `Retry-After`, timeout & circuit breaker |
| Klien lama tetap jalan | Expand-contract kontrak + `deprecated: true` + `Sunset` |
| Autentikasi | HTTPS + OAuth2/bearer/API key, `security` di kontrak |
| Error gRPC | `google.rpc.Status` + kode `INVALID_ARGUMENT`/`NOT_FOUND` |
| Cegah breaking change | `buf breaking` / diff OpenAPI terhadap versi rilis sebelumnya |

## Larangan Keras

- `servers` dengan `http://` pada API produksi, atau endpoint tanpa autentikasi/otorisasi yang jelas.
- `requestBody` pada operasi `GET`/`DELETE`; respons `2xx`/`default` tanpa `description`; `operationId` duplikat/kosong.
- Mengembalikan `err.stack`, stack trace, detail SQL, atau konfigurasi internal pada respons error; format error yang berbeda-beda antar endpoint.
- Path tanpa versi (atau perubahan breaking tanpa versi baru) pada API yang sudah dikonsumsi pihak luar.
- Reuse nomor field protobuf, mengubah tipe field yang sudah rilis, atau menghapus field tanpa `reserved` & periode depresiasi.
- Mengabaikan validasi input, batas body, timeout, dan rate limit pada endpoint publik.
- Menghapus endpoint/versi lama secara mendadak tanpa `deprecated: true`, pengumuman, dan pemantauan traffic.
- Membocorkan token, kredensial, atau PII ke kontrak contoh, log, atau pesan error.

## Referensi

- `references/openapi-and-versioning.md` — OpenAPI 3.1, versioning, status code, format error, idempotency, pagination & depresiasi.
- `references/grpc-and-contract-testing.md` — protobuf `proto3`, kompatibilitas biner, error gRPC, `buf`, dan uji kontrak di CI.
- `references/security-rate-limit-and-evolution.md` — HTTPS/auth, rate limit/timeout, backward compatibility & jadwal depresiasi.
- `scripts/check-api-design.sh` — pengecekan statis read-only (butuh `python3`).
