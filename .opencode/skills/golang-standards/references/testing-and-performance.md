# Pengujian, Benchmark & Profiling

## Table-Driven Tests

```go
func TestFormatPrice(t *testing.T) {
    t.Parallel()
    tests := []struct {
        name    string
        amount  int64
        want    string
        wantErr bool
    }{
        {name: "nol", amount: 0, want: "Rp0"},
        {name: "negatif", amount: -1, wantErr: true},
    }
    for _, tc := range tests {
        t.Run(tc.name, func(t *testing.T) {
            t.Parallel()
            got, err := FormatPrice(tc.amount)
            if tc.wantErr {
                if err == nil { t.Fatal("mengharapkan error") }
                return
            }
            if err != nil { t.Fatalf("error tak terduga: %v", err) }
            if got != tc.want { t.Errorf("got %q, want %q", got, tc.want) }
        })
    }
}
```

- Gunakan `t.Run` + nama kasus deskriptif, `t.Helper()` untuk helper, `t.TempDir()` untuk file sementara, `t.Cleanup()` untuk resource, dan `t.Context()` (Go 1.24+) bila tes butuh `context.Context`.
- Uji perilaku & kontrak (termasuk error, `errors.Is`, batas input, pembatalan ctx), bukan detail implementasi; hindari `time.Sleep` untuk sinkronisasi.
- `testing/synctest` (stabil sejak Go 1.25; `synctest.Sleep` ditambahkan di Go 1.27) menjalankan goroutine dalam *bubble* dengan waktu palsu dan deterministik — ideal untuk timer, timeout, dan goroutine yang menunggu:
  ```go
  synctest.Run(func() {
      done := make(chan struct{})
      go func() { defer close(done); doWork() }()
      synctest.Wait() // tunggu semua goroutine dalam bubble menganggur
  })
  ```
- `httptest.NewServer` untuk integrasi HTTP; Go 1.27 menambah `httptest.NewTestServer` dengan jaringan palsu untuk dipakai bersama `testing/synctest`.
- Untuk DB/eksternal, pakai dependency kecil lewat interface + fake in-memory pada unit test, dan kontainer sementara (Testcontainers) pada integration test yang ditandai jelas.
- Perintah wajib: `go test -race -cover ./...`; untuk kode konkuren jangan melewatkan `-race`.

## Benchmark

```go
func BenchmarkParse(b *testing.B) {
    data := []byte(`{"id":"123"}`)
    b.ReportAllocs()
    b.ResetTimer()
    for b.Loop() { // Go 1.24+: lebih akurat daripada `for i := 0; i < b.N; i++`
        if _, err := Parse(data); err != nil { b.Fatal(err) }
    }
}
```
- `b.Loop()` (Go 1.24+) menghindari jebakan optimasi compiler pada loop benchmark lama; sertakan `b.ReportAllocs()` bila alokasi relevan.
- Bandingkan sebelum/sesudah pada mesin yang sama (`go test -bench=. -benchmem -count=5`), jangan mengoptimasi berdasarkan satu angka.

## Profiling & Diagnosis

```sh
go test -cpuprofile=cpu.out -memprofile=mem.out -bench=. ./...
go tool pprof -http=:0 cpu.out

# Di server (listener internal!):
# import _ "net/http/pprof"
# /debug/pprof/profile?seconds=30
# /debug/pprof/heap
# /debug/pprof/goroutineleak   (Go 1.27+)
```
- Urutan diagnosis: ukur latensi p95/p99 & error rate → CPU profile → heap/alloc profile → goroutine/goroutineleak profile → trace (`go tool trace`) bila ada masalah scheduling/lock.
- Optimasi yang paling sering berdampak: kurangi alokasi di hot path, hindari `fmt.Sprintf` berulang (pakai `strconv`/`strings.Builder`), reuse `http.Client`/DB pool, batch I/O, dan batasi konkurensi agar tidak over-subscription.
- `runtime/pprof.SetGoroutineLabels(ctx, ...)` (Go 1.26+) dan traceback labels di Go 1.27 membantu mengaitkan goroutine ke request — **jangan** menaruh data sensitif di label karena muncul di traceback.
- Hindari `runtime.GC()`/`debug.SetGCPercent()` di kode aplikasi kecuali ada hasil profiling yang jelas dan terdokumentasi.

## Checklist Review Testing

- [ ] `go test -race -cover ./...` lolos; tes deterministik (tanpa `time.Sleep` / dependensi jam nyata).
- [ ] Kasus error, pembatalan `ctx`, input invalid, dan batas ukuran diuji.
- [ ] `gofmt -l .`, `go vet ./...`, `govulncheck ./...` bersih.
- [ ] Benchmark memakai `b.Loop()` & `b.ReportAllocs()`; optimasi didasarkan pada profil, bukan firasat.
