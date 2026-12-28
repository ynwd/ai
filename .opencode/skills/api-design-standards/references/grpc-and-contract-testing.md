# gRPC / Protobuf & Uji Kontrak

## Kontrak `proto3` yang Stabil

```proto
syntax = "proto3";

package catalog.v1;

option go_package = "example.com/catalog/gen/catalog/v1;catalogv1";
option java_multiple_files = true;

service CatalogService {
  rpc GetProduct(GetProductRequest) returns (GetProductResponse);
  rpc ListProducts(ListProductsRequest) returns (ListProductsResponse);
}

message GetProductRequest {
  string product_id = 1;
}

message GetProductResponse {
  string id = 1;
  string name = 2;
  int64 price_cents = 3;
}

message ListProductsRequest {
  int32 page_size = 1;   // 1..100, default 20
  string page_token = 2; // cursor opasque
}

message ListProductsResponse {
  repeated Product items = 1;
  string next_page_token = 2;
}

message Product {
  string id = 1;
  string name = 2;
}
```

Aturan wajib:

- Selalu `syntax = "proto3";` dan `package <domain>.<versi>;` (mis. `catalog.v1`); versi mayor menaikkan segmen `v2`, bukan mengubah message yang ada.
- **Nomor field tidak pernah di-reuse.** Hapus field lama dengan `reserved 4, 7;` dan `reserved "old_field";` agar tidak dipakai ulang secara tidak sengaja.
- Perubahan kompatibel: tambah field baru (opsional di `proto3`), tambah RPC baru, tambah enum value (klien perlu default `UNSPECIFIED = 0` dan menangani nilai tak dikenal).
- Perubahan breaking: mengubah tipe/nomor field, menghapus field tanpa `reserved`, mengubah nama package/service/metode yang dipakai klien → rilis `catalog.v2` dengan layanan & gateway versi lama tetap hidup.
- Gunakan tipe yang jelas (`google.protobuf.Timestamp`, `google.protobuf.Duration`, `int64` untuk uang dalam satuan terkecil, bukan `float` untuk nilai finansial).

## Error & Metadata gRPC

```go
import (
    "google.golang.org/grpc/codes"
    "google.golang.org/grpc/status"
)

func (s *Server) GetProduct(ctx context.Context, req *catalogv1.GetProductRequest) (*catalogv1.GetProductResponse, error) {
    if req.GetProductId() == "" {
        return nil, status.Error(codes.InvalidArgument, "product_id wajib diisi")
    }
    p, err := s.store.Find(ctx, req.GetProductId())
    if errors.Is(err, ErrNotFound) {
        return nil, status.Error(codes.NotFound, "produk tidak ditemukan")
    }
    if err != nil {
        return nil, status.Error(codes.Internal, "kesalahan internal")
    }
    return &catalogv1.GetProductResponse{Id: p.ID, Name: p.Name, PriceCents: p.PriceCents}, nil
}
```

- Petakan error ke `codes.InvalidArgument`, `Unauthenticated`, `PermissionDenied`, `NotFound`, `AlreadyExists`/`Aborted` (idempotency/konflik), `ResourceExhausted` (rate limit), `Internal`, `Unavailable`; lampirkan detail terstruktur via `google.rpc.Status` bila klien butuh `code` stabil.
- **Jangan** memasukkan `err.Error()` mentah, stack trace, atau detail DB ke `status.Error` yang dikirim ke klien.
- Terapkan deadline (`context.WithTimeout`) di klien dan server, batas ukuran pesan (`grpc.MaxRecvMsgSize`), serta TLS + mTLS/token untuk autentikasi.
- Idempotency untuk RPC penulisan: klien mengirim `Idempotency-Key` di metadata; server menyimpan hasilnya atomik.

## Uji Kontrak di CI

```sh
buf lint proto/
buf breaking proto/ --against '.git#branch=main,subdir=proto'
buf generate proto/
```

| Lapisan | Alat / Teknik | Yang dicegah |
| --- | --- | --- |
| Lint skema | `buf lint`, Spectral (`spectral lint openapi.yaml`) | `operationId` hilang, respons tanpa `description`, `http://`, path tanpa versi |
| Breaking change | `buf breaking`, `oasdiff` / OpenAPI diff | Perubahan tipe/field yang memutus klien lama |
| Generate | `buf generate`, `openapi-generator` | Implementasi & kontrak menyimpang (generated code tidak diedit manual) |
| Consumer-driven | Pact / schemathesis / fixture kontrak yang dijalankan di CI | Server mengembalikan bentuk yang tidak diharapkan konsumen |
| Runtime | Validasi request/response terhadap skema di integration test | Status code & format error tidak konsisten |

Checklist PR kontrak:

- [ ] Spesifikasi diperbarui **sebelum** implementasi; generated code tidak di-edit manual.
- [ ] Lint & breaking-change check lolos terhadap rilis/branch utama.
- [ ] Perubahan mayor dibuat di versi baru; versi lama tetap kompatibel sampai EOL.
- [ ] Tes mencakup error `{ error, code, requestId }` / `google.rpc.Status`, idempotency, pagination, dan batas input.
- [ ] Changelog & catatan migrasi konsumen disertakan bila ada depresiasi.
