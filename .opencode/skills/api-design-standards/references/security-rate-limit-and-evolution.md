# Keamanan, Rate Limit & Evolusi API

## HTTPS, Autentikasi & Otorisasi

- Semua `servers` produksi memakai `https://` (TLS 1.2+; utamakan 1.3); redirect `http -> https` hanya di edge, bukan mengizinkan endpoint plaintext aktif.
- Deklarasikan `security` di level root dan/atau operasi pada OpenAPI, dengan `components.securitySchemes` yang jelas (`bearerAuth`, `apiKey`, `oauth2`).
- Validasi token di server: signature, `iss`, `aud`, `exp`, dan izin (scope/role) per operasi; **jangan** hanya mengecek keberadaan header.
- API key/token dikirim melalui header `Authorization` atau `X-API-Key`, bukan query string (query mudah bocor ke log akses & referrer).
- Untuk cookie sesi: `HttpOnly`, `Secure`, `SameSite`, plus CSRF protection; CORS memakai allowlist origin eksplisit, bukan `*` bersama kredensial.
- Batasi ukuran body, jumlah header, dan kedalaman/ukuran payload JSON/graphql; kembalikan `413`/`400` sebelum memproses.

## Rate Limit & Timeout

```yaml
components:
  headers:
    RateLimit-Limit:
      description: Kuota permintaan per jendela waktu
      schema: { type: integer }
    Retry-After:
      description: Detik sebelum klien boleh mencoba ulang
      schema: { type: integer }
```

- Terapkan rate limit per token/tenant/IP di edge atau middleware: token bucket dengan burst & jendela waktu, lebih ketat pada login, upload, dan endpoint publik.
- Respons `429 Too Many Requests` wajib menyertakan `Retry-After` (atau `RateLimit-Reset`) dan tidak membocorkan info internal; gunakan kode error stabil `RATE_LIMIT_EXCEEDED`.
- Tetapkan timeout di dua sisi: server (`ReadHeaderTimeout`, `ReadTimeout`, `WriteTimeout`, `IdleTimeout`) dan klien (`AbortSignal.timeout`, `http.Client{Timeout}`), lebih pendek dari timeout gateway/upstream.
- Untuk retry klien: hanya retry operasi idempoten atau dengan `Idempotency-Key`, pakai exponential backoff + jitter, dan hormati `Retry-After`.
- Lindungi upstream dengan circuit breaker/concurrency limit agar lonjakan traffic tidak memicu cascading failure.

## Kompatibilitas Backward (Aturan Praktis)

| Perubahan | Kompatibel? | Tindakan |
| --- | --- | --- |
| Tambah field opsional di respons | Ya | Umumkan, perbarui contoh & SDK |
| Tambah query parameter opsional | Ya | Tetapkan default yang stabil |
| Tambah enum value pada respons | Ya (jika klien toleran) | Dokumentasikan fallback |
| Tambah field wajib di request | Tidak | Rilis versi baru atau default yang aman |
| Ubah tipe field / hapus field | Tidak | Versi baru + `reserved` (proto) + depresiasi |
| Ubah status code sukses | Tidak | Versi baru |
| Perketat validasi input yang sebelumnya longgar | Hati-hati | Rilis sebagai breaking bila klien nyata terkena |

Prinsip *Postel's law* di sisi server: terima input yang masih masuk akal, tetapi keluarkan respons yang ketat dan terdokumentasi. Gunakan `additionalProperties: false` pada skema request untuk menolak field yang salah ketik, namun pertimbangkan masukan field tak dikenal pada versi lama bila memang diperlukan kompatibilitas.

Contoh header respons rate limit dan error yang konsisten:

```http
HTTP/1.1 429 Too Many Requests
Retry-After: 30
RateLimit-Limit: 100
RateLimit-Remaining: 0
Content-Type: application/json

{"error":"Terlalu banyak permintaan","code":"RATE_LIMIT_EXCEEDED","requestId":"01J9X8Z2Q7R4M1K6T3V5W9Y0AB"}
```

Contoh idempotency retry yang aman:

```http
POST /v1/payments HTTP/1.1
Authorization: Bearer <token>
Idempotency-Key: 6f8d2c1e-4b7a-4c9e-9a3f-1b2c3d4e5f60
Content-Type: application/json

{"orderId":"ord_123","amountCents":25000}
```

Permintaan ulang dengan kunci & payload yang sama harus mengembalikan `201`/`200` beserta representasi pembayaran yang sama, bukan membuat transaksi kedua. Simpan hash payload untuk mendeteksi penyalahgunaan kunci yang sama dengan isi berbeda (`409`).

## Siklus Depresiasi

| Fase | Aksi | Komunikasi |
| --- | --- | --- |
| 1. Pengumuman | `deprecated: true`, `Deprecation: true`, `Sunset: <tanggal>` | Changelog, email konsumen, dashboard usage |
| 2. Migrasi | Sediakan versi baru + panduan & contoh perbandingan | Dukungan & monitoring traffic versi lama |
| 3. Peringatan | Log/header peringatan bila traffic lama masih ada | Notifikasi ke pemilik konsumen |
| 4. Penghapusan | Nonaktifkan setelah EOL & traffic nol | Catat di release notes & runbook rollback |

Simpan metrik per versi (`api_version`, `operationId`, `status_code`) dengan kardinalitas rendah tanpa PII; jadikan sisa traffic pada versi terdepresiasi sebagai kriteria *go/no-go* penghapusan.

## Checklist Sebelum Rilis Kontrak

- [ ] `servers` HTTPS, `info.version` SemVer, `security` dideklarasikan.
- [ ] Semua respons punya `description`; error memakai `{ error, code, requestId }`.
- [ ] `GET`/`DELETE` tanpa `requestBody`; `POST` kritis punya idempotency key.
- [ ] Pagination punya batas `limit` & cursor; rate limit & timeout terdokumentasi.
- [ ] Lint, breaking-change check, dan uji kontrak lolos; tidak ada rahasia/PII di contoh.
