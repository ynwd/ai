---
name: golang-standards
description: Standar Go modern (baseline Go 1.27) — struktur modul & toolchain, idiom bahasa & error handling, context & concurrency, HTTP/keamanan, pengujian (race/synctest), profiling & go vet. Gunakan saat menulis atau mereview kode .go, go.mod, API, worker, CLI, atau memperbaiki bug/performa Go.
---

# Go Standards & Best Practices (Go 1.27+)

Standar untuk Go modern (baseline **Go 1.27**, rilis Agustus 2026; patch terbaru 1.27.x) berbasis *Effective Go*, Go 1 compatibility, dan fitur standar terbaru: `encoding/json/v2`, `uuid`, generic methods, `testing/synctest`, `runtime/pprof` `goroutineleak`, serta `net/http.Server.MaxHeaderValueCount`.

## Prinsip Inti

1. **Sederhana & eksplisit.** Pilih solusi paling langsung yang jelas; hindari abstraksi berlebih, *clever code*, dan framework yang menyembunyikan alur kontrol. `gofmt` adalah satu-satunya gaya formatting yang diterima.
2. **Error adalah nilai, bukan kejutan.** Selalu periksa error; bungkus dengan `fmt.Errorf("konteks: %w", err)` agar `errors.Is`/`errors.As` bekerja. Jangan `panic` di library untuk error yang bisa dikembalikan; jangan menelan error dengan `_ =` tanpa alasan tertulis.
3. **Context untuk pembatalan & deadline.** `context.Context` adalah parameter pertama fungsi yang melakukan I/O / panggilan lintas batas; teruskan, jangan menyimpannya di struct, jangan mengganti dengan `context.Background()` di tengah handler yang sudah punya `ctx`.
4. **Kepemilikan goroutine jelas.** Setiap goroutine punya jalur berhenti (`ctx.Done()` / `WaitGroup` / `errgroup`), tidak ada kebocoran; lindungi data bersama dengan mutex/atomic atau komunikasi channel, bukan keduanya tanpa alasan.
5. **Batas & keamanan di perbatasan.** Validasi input (body, path, query, env), tetapkan timeout pada `http.Server`/`http.Client`, batasi ukuran body/header, gunakan query SQL parameterized, dan `crypto/rand` untuk nilai sensitif.
6. **Stdlib dulu, dependensi secukupnya.** Manfaatkan `log/slog`, `slices`, `maps`, `cmp`, `iter`, `math/rand/v2`, `uuid` (Go 1.27), `encoding/json/v2` bila sesuai; tambah modul eksternal hanya bila benar-benar memberi nilai.
7. **Uji, vet, dan ukur.** `go test -race -cover ./...`, `go vet ./...`, `govulncheck ./...`, dan profiling (`pprof`, `goroutineleak`) sebelum optimasi.

## Workflow Standar

### 1. Inspeksi dulu
Baca `go.mod` (directive `go`, dependensi, `tool`), struktur `cmd/`/`internal/`, dan `Makefile`/CI. Jalankan `gofmt -l .`, `go vet ./...`, `go test ./...` untuk kondisi awal.

### 2. Modul & struktur proyek
```go
module example.com/orders

go 1.27
```
```
cmd/orders/main.go        # entrypoint: konfigurasi, wiring, lifecycle
internal/orders/          # domain & service (tidak bisa diimpor luar modul)
internal/httpapi/         # handler, middleware, router
internal/store/           # DB & query
internal/config/          # validasi env saat startup
api/                      # spesifikasi OpenAPI/proto (bila ada)
```
- gunakan `internal/` untuk kode privat; ekspor hanya package di `pkg/` bila memang dipakai lintas modul.
- `go mod tidy` menjaga dua blok `require` (langsung & tidak langsung pada `go 1.27+`); commit `go.sum`; gunakan `tool` directive (Go 1.24+) untuk mengunci versi alat seperti `golangci-lint`.
- Format dengan `gofmt` + `goimports`; `go vet` dan `stdversion` (aktif default di `go test` sejak 1.27) menjaga kompatibilitas dengan directive `go` di `go.mod`.

Detail: `references/modules-and-tooling.md`.

### 3. Tulis idiom Go yang aman
```go
func LoadUser(ctx context.Context, store Store, id string) (User, error) {
    if id == "" {
        return User{}, fmt.Errorf("load user: %w", ErrInvalidID)
    }
    u, err := store.FindByID(ctx, id)
    if err != nil {
        if errors.Is(err, sql.ErrNoRows) {
            return User{}, fmt.Errorf("load user %s: %w", id, ErrNotFound)
        }
        return User{}, fmt.Errorf("load user %s: %w", id, err)
    }
    return u, nil
}
```
- Error sentinel (`var ErrNotFound = errors.New("not found")`) + wrap `%w`; cek dengan `errors.Is`/`errors.As`, bukan perbandingan string.
- `defer` untuk menutup file/baris/response body segera setelah error dicek; **jangan** `defer` di dalam loop tanpa membatasi jumlah iterasi.
- Manfaatkan `slices`/`maps`/`cmp`, `min`/`max`/`clear`, `iter.Seq` (range-over-func), dan generic methods (Go 1.27) bila memang menyederhanakan API; gunakan `encoding/json/v2` bila butuh default lebih ketat (menolak UTF-8 invalid & duplikat kunci) — lihat catatan migrasi di referensi.
- `uuid` bawaan (Go 1.27) untuk UUID, `crypto/rand` untuk rahasia/token.

Detail: `references/language-and-idioms.md`.

### 4. Context, concurrency & HTTP yang tangguh
```go
srv := &http.Server{
    Addr:              ":" + cfg.Port,
    Handler:           router,
    ReadHeaderTimeout: 5 * time.Second,
    ReadTimeout:       15 * time.Second,
    WriteTimeout:      30 * time.Second,
    IdleTimeout:       60 * time.Second,
    MaxHeaderBytes:    1 << 20,
    MaxHeaderValueCount: 100, // Go 1.27+
}

go func() {
    if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
        logger.Error("server gagal", "err", err)
    }
}()

// pada SIGTERM:
ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
defer cancel()
_ = srv.Shutdown(ctx)
```
- Selalu atur timeout `http.Server` (minimal `ReadHeaderTimeout`), batas body dengan `http.MaxBytesReader`, `http.Client{Timeout: ...}` + `Transport` pool, dan `Shutdown(ctx)` saat `SIGTERM`.
- Gunakan `errgroup.WithContext` untuk goroutine yang saling terkait; batasi konkurensi dengan `semaphore.Weighted` / worker pool.
- `log/slog` dengan atribut terstruktur; **jangan** log token, password, atau PII; ekspos `net/http/pprof` hanya di listener internal/privat (`goroutineleak` tersedia sejak 1.27).

Detail: `references/concurrency-http-and-security.md`.

### 5. Uji & verifikasi
```sh
gofmt -l .
go vet ./...
go test -race -cover ./...
govulncheck ./...
sh .opencode/skills/golang-standards/scripts/check-golang.sh .
```
- *Table-driven tests* dengan `t.Run`, `t.Context()` (Go 1.24+), `t.TempDir()`, `t.Cleanup()`; hindari `time.Sleep` di tes — pakai `testing/synctest` (`synctest.Run`, `synctest.Wait`, `synctest.Sleep` di 1.27) untuk waktu & goroutine deterministik, `httptest.NewTestServer` (1.27) bila cocok.
- Uji jalur error, pembatalan `ctx`, batas input, dan concurrency dengan `-race`; benchmark memakai `b.Loop` (Go 1.24+) + `b.ReportAllocs()`.
- Optimasi hanya setelah profiling (`go tool pprof`, `/debug/pprof/goroutineleak`) menunjukkan bottleneck nyata.

Detail: `references/testing-and-performance.md`.

### 6. Laporkan hasil
Ringkas perubahan (API/kontrak/perilaku), hasil `go test -race`, `go vet`, `govulncheck`, dan catatan operasional (env baru, migrasi, risiko concurrency).

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Bungkus error dengan konteks | `fmt.Errorf("...: %w", err)` + `errors.Is`/`errors.As` |
| Parameter pembatalan/deadline | `ctx context.Context` (parameter pertama) |
| Timeout operasi | `context.WithTimeout(ctx, d)` |
| Jalankan banyak goroutine terkait | `golang.org/x/sync/errgroup` + `WithContext` |
| Batasi konkurensi | `semaphore.Weighted` / buffered channel / worker pool |
| Data bersama sederhana | `sync.Mutex` / `sync.RWMutex` atau `sync/atomic` tipe |
| Iterasi lazy | `iter.Seq[T]` + `for x := range seq` (Go 1.23+) |
| Slice/map/perbandingan | `slices`, `maps`, `cmp` |
| JSON ketat / streaming | `encoding/json/v2`, `encoding/json/jsontext` (Go 1.27) |
| UUID | paket `uuid` bawaan (Go 1.27) |
| Token/ID acak aman | `crypto/rand` (bukan `math/rand`) |
| Hash password | `golang.org/x/crypto/bcrypt` / `argon2` |
| Logging terstruktur | `log/slog` |
| Tes waktu/konkurensi deterministik | `testing/synctest` |
| Tes goroutine bocor | `go test -race` + `/debug/pprof/goroutineleak` |
| Cek kerentanan dependensi | `govulncheck ./...` |
| Graceful shutdown | `http.Server.Shutdown(ctx)` + `signal.NotifyContext` |

## Larangan Keras

- Mengabaikan error tanpa alasan (`_ = err` tanpa komentar), membandingkan error dengan string, atau `fmt.Errorf("...: %v", err)` saat bungkus error yang perlu `errors.Is`/`errors.As` (gunakan `%w`).
- `%w` pada pointer ke tipe yang sudah mengimplementasi `error` (`*E`): ini bug laten yang terdeteksi vet Go 1.27 dan memecah `errors.Is`.
- `panic` di library/_handler untuk error bisnis yang seharusnya dikembalikan; `recover` untuk mengendalikan alur normal.
- `go func()` tanpa jalur berhenti / tanpa penanganan panic pada batas yang tepat; `defer` dalam loop tanpa batas; channel tanpa pemilik penutup yang jelas.
- Menyimpan `context.Context` di struct, atau memakai `context.Background()` di dalam handler/ fungsi yang menerima `ctx`.
- `http.Server`/`http.Client` tanpa timeout; `http.ListenAndServe()` polos di produksi; `io.ReadAll(r.Body)` tanpa `http.MaxBytesReader`.
- Query SQL dengan konkatenasi/fmt.Sprintf input pengguna; `exec.Command("sh", "-c", input)`; `filepath.Join(base, userInput)` tanpa cek prefix; PID/token dari `math/rand`.
- Menaruh rahasia di kode, log, pesan error publik, atau membuka `pprof` di interface publik.
- `time.Sleep` di tes untuk sinkronisasi; `go test` tanpa `-race` untuk kode konkuren; mengabaikan `go vet`/`govulncheck`.
- Mengandalkan `GODEBUG` legacy untuk perilaku lama (Go 1.27 menolak nilai lama yang sudah dihapus seperti `asynctimerchan`).

## Referensi

- `references/modules-and-tooling.md` — `go.mod`, `tool`, `gofmt`, `vet`/`stdversion`, layout, dependensi & `govulncheck`.
- `references/language-and-idioms.md` — error, context, concurrency, `iter.Seq`, `slices`/`maps`, `encoding/json/v2`, `uuid`.
- `references/concurrency-http-and-security.md` — HTTP timeout/shutdown, SQL/proses/path, kriptografi, `slog`, pprof.
- `references/testing-and-performance.md` — table-driven, `synctest`, `-race`, benchmark `b.Loop`, profiling & `goroutineleak`.
- `scripts/check-golang.sh` — pengecekan statis read-only (butuh `python3`).
