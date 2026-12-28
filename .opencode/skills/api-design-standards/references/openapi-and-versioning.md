# OpenAPI 3.1, Versioning & Kontrak HTTP

## Struktur Minimal yang Valid

```yaml
openapi: 3.1.0
info:
  title: Layanan Pesanan
  version: 1.0.0
  description: API pesanan untuk klien web & mobile.
servers:
  - url: https://api.example.com/v1
security:
  - bearerAuth: []
paths:
  /v1/orders:
    get:
      operationId: listOrders
      parameters:
        - name: cursor
          in: query
          schema: { type: string }
        - name: limit
          in: query
          schema: { type: integer, minimum: 1, maximum: 100, default: 20 }
      responses:
        '200':
          description: Daftar pesanan
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/OrderList'
        default:
          description: Error tak tertangani
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/Error'
components:
  securitySchemes:
    bearerAuth:
      type: http
      scheme: bearer
      bearerFormat: JWT
  schemas:
    Error:
      type: object
      required: [error, code, requestId]
      additionalProperties: false
      properties:
        error: { type: string }
        code: { type: string }
        requestId: { type: string }
```

Aturan wajib:

- `openapi: 3.1.0` (atau `swagger: '2.0'` bila legacy), `info.version` mengikuti SemVer, `servers` hanya `https://` untuk produksi.
- Setiap operasi memiliki `operationId` unik (camelCase) untuk generate SDK, dan `description` pada **setiap** respons termasuk `default`.
- `GET` dan `DELETE` **dilarang** memiliki `requestBody`; gunakan path/query parameter.
- Skema input ketat (`required`, `additionalProperties: false`, `min/max`, `format`), contoh tidak mengandung token/PII asli.

## Status Code Semantik

| Kode | Pemakaian |
| --- | --- |
| `200` | Baca/update berhasil dengan body |
| `201` | Resource baru dibuat (sertakan `Location`) |
| `202` | Diterima untuk pemrosesan asinkron (sertakan status URL/job ID) |
| `204` | Berhasil tanpa body (mis. `DELETE`) |
| `400` | Input tidak dapat diparsing / melanggar format |
| `401` | Tidak/autentikasi invalid |
| `403` | Autentikasi valid tapi tidak berizin |
| `404` | Resource tidak ada (atau disembunyikan untuk menghindari enumerasi) |
| `409` | Konflik state / idempotency key dipakai payload lain |
| `422` | Input valid secara sintaksis tapi gagal aturan domain |
| `429` | Rate limit terlampaui (sertakan `Retry-After`) |
| `500` | Error internal (pesan generik + `requestId`) |
| `503` | Layanan tidak tersedia / overload (boleh `Retry-After`) |

## Format Error Konsisten

```json
{
  "error": "Pesanan tidak ditemukan",
  "code": "ORDER_NOT_FOUND",
  "requestId": "01J9X8Z2Q7R4M1K6T3V5W9Y0AB"
}
```

- `error`: pesan ramah manusia, aman ditampilkan ke pengguna akhir, **tanpa** `err.stack`, query SQL, atau path server.
- `code`: identifier stabil (UPPER_SNAKE_CASE) yang dipakai klien untuk logika/terjemahan.
- `requestId`: sama dengan ID di log server untuk korelasi; tambahkan `details` terstruktur opsional untuk error validasi, tanpa data sensitif.

## Versioning

Pilih satu strategi utama dan dokumentasikan:

| Strategi | Contoh | Catatan |
| --- | --- | --- |
| URL path (umum) | `/v1/orders`, `/v2/orders` | Mudah di-routing, cache, dan observabilitas |
| Header | `X-API-Version: 2026-01-01` | Path bersih, butuh negosiasi & default yang jelas |

- **Minor (kompatibel):** tambah endpoint, tambah field opsional pada respons, tambah query parameter opsional, tambah enum value (klien wajib toleran terhadap nilai baru).
- **Mayor (breaking):** hapus/ubah nama field, perubahan tipe, perubahan makna status code, kewajiban header/parameter baru → rilis versi baru, pertahankan versi lama.
- Simpan histori spesifikasi per versi (`api/v1/openapi.yaml`, `api/v2/openapi.yaml`) dan jalankan diff/breaking-change check pada CI.

## Idempotency & Pagination

```yaml
parameters:
  - name: Idempotency-Key
    in: header
    required: true
    schema: { type: string, format: uuid }
```

- Klien mengirim kunci unik per intent bisnis (mis. pembayaran); server menyimpan `{key, requestHash, statusCode, responseBody}` secara atomik (transaksi/DB) dengan TTL.
- Permintaan ulang dengan kunci & hash sama mengembalikan respons tersimpan; kunci sama dengan hash berbeda → `409 IDEMPOTENCY_KEY_CONFLICT`.
- Pagination keyset: `limit` dengan batas maksimum + `nextCursor` opasque berbasis `(created_at, id)`; hindari `offset` besar. Sertakan `hasMore` bila membantu klien.

## Depresiasi Bertahap

1. Tandai operasi/field dengan `deprecated: true` + keterangan alternatif & tanggal EOL.
2. Kirim header `Deprecation: true` dan `Sunset: <RFC 7231 date>` bila memungkinkan.
3. Pantau pemakaian per versi/field; hubungi konsumen yang masih aktif sebelum EOL.
4. Hapus hanya setelah periode migrasi berakhir dan traffic lama nol; catat di changelog.
