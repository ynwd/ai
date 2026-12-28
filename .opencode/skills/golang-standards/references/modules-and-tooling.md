# Modul, Toolchain & Struktur Proyek

## `go.mod` (Baseline Go 1.27)

```go
module example.com/my-service

go 1.27

require (
    github.com/jackc/pgx/v5 v5.7.2
    golang.org/x/sync v0.13.0
)

require (
    // dependensi tidak langsung dipertahankan go mod tidy
)
```

- Directive `go` menentukan versi bahasa & perilaku toolchain; untuk proyek baru gunakan `go 1.27`. Sejak Go 1.27, `go mod tidy` mengonsolidasikan `require` menjadi paling banyak dua blok (langsung & tidak langsung) dan `go test` menjalankan vet `stdversion` secara default — memakai symbol stdlib yang lebih baru dari directive `go` akan dilaporkan.
- Jangan menurunkan directive `go` hanya agar kode lama tetap kompilasi bila proyek sudah berjalan di Go 1.27; tingkatkan secara terencana.
- `GODEBUG`/`godebug` di `go.mod` atau `//go:debug` hanya untuk migrasi sementara; Go 1.27 menolak nilai lama dari setting yang sudah dihapus permanen (mis. `asynctimerchan`).
- Commit `go.sum`; gunakan `go mod tidy` setelah mengubah import; gunakan `go work` hanya untuk monorepo multi-modul yang memang membutuhkannya.
- Hindari `replace` mengarah ke path lokal di commit produksi kecuali memang workspace yang terdokumentasi.

## Tool Directive & Alat Bantu (Go 1.24+)

```go
tool golang.org/x/tools/cmd/stringer

require (
    golang.org/x/tools v0.36.0
)
```
```sh
go tool stringer
```
- `tool` directive mengunci versi alat di `go.mod`/`go.sum` sehingga semua pengembang & CI memakai versi sama (menggantikan `go install` manual yang tidak terkunci).
- Alat yang direkomendasikan: `gofmt`/`goimports`, `go vet`, `golangci-lint` (dengan `govet`, `staticcheck`, `errcheck`, `ineffassign`, `unused`), `govulncheck`, `golang.org/x/tools/gopls`.
- `go fix` di 1.27 menyediakan modernizer (`atomictypes`, `embedlit`, `slicesbackward`, `unsafefuncs`, `waitgroupgo`) — jalankan dengan hati-hati per paket lalu review diff.

## Formatting & Analisis Statis

```sh
gofmt -l -w .
go vet ./...
golangci-lint run ./...
govulncheck ./...
```
- `gofmt` **wajib** tanpa diskusi; `goimports` untuk mengelompokkan impor (stdlib → pihak ketiga → lokal).
- `go vet` menangkap bug nyata (printf, `%w` pada pointer `*E`, lock copy, unreachable code, dll.); jangan mematikan analyzer kecuali ada alasan tertulis.
- `govulncheck` melaporkan kerentanan yang **benar-benar dapat dipanggil** dari kode Anda, lebih relevan daripada `go list -m -json all` mentah.
- `staticcheck` / `golangci-lint` melengkapi vet untuk error yang tidak dicek, kode mati, dan pola usang (`ioutil`, `math/rand` untuk rahasia).

## Struktur Direktori

```
cmd/<app>/main.go     # entrypoint: config, wiring, signal, shutdown
internal/             # kode privat modul (dijamin tidak bisa diimpor luar)
  config/
  httpapi/            # handler, middleware, router
  service/            # logika bisnis (tidak bergantung transport)
  store/              # adapter DB & query
pkg/                  # hanya bila dipakai lintas modul/repo lain
api/                  # OpenAPI / proto / skema publik
test/ / testdata/     # fixture & tes integrasi
```

- Mulai dengan struktur sederhana; jangan membuat `pkg/`, `utils/`, `helpers/`, `common/` sebagai tempat sampah. Nama package pendek, lowercase, deskriptif, **tanpa underscore** (kecuali wajib untuk file `_test.go`/build tag).
- Pisahkan *transport* (HTTP/gRPC/CLI) dari *domain* agar mudah diuji tanpa server/DB nyata; terapkan *dependency inversion* lewat interface kecil di sisi konsumen, bukan interface besar di sisi implementasi.
- `main.go` sebaiknya tipis: baca & validasi konfigurasi, inisialisasi dependensi, pasang signal handler, jalankan server, dan lakukan shutdown tertib.

## Dependensi

- Utamakan stdlib: `log/slog`, `slices`, `maps`, `cmp`, `iter`, `math/rand/v2`, `encoding/json/v2`, `uuid` (Go 1.27), `net/http`, `database/sql`, `os/exec`, `context`, `errors`.
- Sebelum menambah modul: evaluasi kebutuhan, lisensi, aktivitas pemeliharaan, ukuran dependensi transitif, dan apakah mendukung versi Go target.
- Pin versi seminimal mungkin yang aman; perbarui secara berkala dan jalankan `govulncheck` di CI.
- Hindari cgo bila tidak perlu (mempersulit cross-compile & static binary); bila wajib, dokumentasikan `CGO_ENABLED` pada build.

## CI Minimum

```sh
go mod tidy -diff
gofmt -l .
go vet ./...
go test -race -cover ./...
govulncheck ./...
```
Simpan perintah ini dalam `Makefile`/workflow CI dan jalankan sebelum commit sesuai `git-standards`.
