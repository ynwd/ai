# HTTP, Concurrency, Logging & Keamanan

## `net/http` Server & Client

```go
srv := &http.Server{
    Addr:                ":" + cfg.Port,
    Handler:             app,
    ReadHeaderTimeout:   5 * time.Second,
    ReadTimeout:         15 * time.Second,
    WriteTimeout:        30 * time.Second,
    IdleTimeout:         60 * time.Second,
    MaxHeaderBytes:      1 << 20, // 1 MiB
    MaxHeaderValueCount: 100,     // Go 1.27+
}

func withBodyLimit(next http.Handler, max int64) http.Handler {
    return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        r.Body = http.MaxBytesReader(w, r.Body, max)
        next.ServeHTTP(w, r)
    })
}
```

- **Wajib** `ReadHeaderTimeout` (minimal) untuk mencegah Slowloris; set `ReadTimeout`/`WriteTimeout`/`IdleTimeout` sesuai kebutuhan (hati-hati untuk streaming/SSE: `WriteTimeout` dapat memotong stream panjang, setidaknya atur per handler).
- `MaxHeaderBytes` + `MaxHeaderValueCount` (Go 1.27) membatasi penyalahgunaan header.
- Batasi body upload dengan `http.MaxBytesReader` sebelum `io.ReadAll`/`json.Decode`; kembalikan `413 Request Entity Too Large`.
- Selalu `defer r.Body.Close()` bila tidak diproses otomatis oleh server; untuk response klien, `defer resp.Body.Close()` dan baca/sisipkan sisa body bila ingin reuse koneksi.
- `http.Client` **selalu** dengan `Timeout` dan `Transport` yang dikonfigurasi (`MaxIdleConns`, `MaxIdleConnsPerHost`, `IdleConnTimeout`, `TLSHandshakeTimeout`), jangan memakai `http.DefaultClient` di jalur produksi.
- Status code & error respons konsisten: `400` input invalid, `401`/`403` auth, `404` tidak ada, `409` konflik, `429` rate limit, `500` internal; **jangan** mengembalikan `err.Error()`/`err.stack` detail internal ke klien.
- Graceful shutdown dengan `signal.NotifyContext` + `srv.Shutdown(ctx)` + menutup DB/pool/queue; gunakan batas waktu paksa bila perlu.

## Logging & Observabilitas

```go
logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{Level: slog.LevelInfo}))
logger.InfoContext(ctx, "request selesai",
    "method", r.Method, "path", r.URL.Path, "status", status, "duration_ms", elapsed.Milliseconds())
```

- Gunakan `log/slog` dengan atribut terstruktur & `...Context` agar `requestID`/trace ID dapat dibawa.
- Jangan log token, kata sandi, header `Authorization`/`Cookie`, nomor kartu, atau PII; terapkan *redaction* di handler/middleware.
- `net/http/pprof`: daftarkan pada **listener internal terpisah** (mis. `127.0.0.1:6060`) atau di balik autentikasi, **bukan** pada listener publik. Sejak Go 1.27 tersedia endpoint `/debug/pprof/goroutineleak` untuk mendeteksi goroutine yang benar-benar bocor.

## Keamanan Input & Kriptografi

| Area | Praktik aman |
| --- | --- |
| SQL | Query parameterized (`db.QueryContext(ctx, "... WHERE id = $1", id)`), **bukan** `fmt.Sprintf` dengan input |
| Shell | `exec.CommandContext(ctx, "git", "status", safePath)` (array argumen); hindari `sh -c` + input pengguna |
| Path | `filepath.Clean`/`filepath.Abs` + cek hasil tetap di dalam base (`strings.HasPrefix(clean, base+string(os.PathSeparator))`); waspadai symlink (`filepath.EvalSymlinks`) |
| Token/ID | `crypto/rand` atau paket `uuid` (Go 1.27) untuk UUID; **bukan** `math/rand`/`math/rand/v2` |
| Password | `golang.org/x/crypto/bcrypt`/`argon2` + salt, verifikasi dengan `CompareHashAndPassword` |
| Perbandingan rahasia | `crypto/subtle.ConstantTimeCompare` untuk token/HMAC (cegah timing attack) |
| TLS | `tls.Config{MinVersion: tls.VersionTLS12}` (utamakan TLS 1.3); sertifikat dari source tepercaya, jangan `InsecureSkipVerify: true` di produksi |
| Post-quantum (opsional) | Go 1.27 menambah `crypto/mldsa` (FIPS 204) & dukungan ML-DSA/ML-KEM di `crypto/tls` bila kebijakan keamanan mewajibkannya |
| Rahasia | Dari env/secret manager tervalidasi saat startup; tidak di source, log, pesan error, atau artefak build; rotasi bila terekspos (lihat `git-standards`) |
| CSRF/CORS | Origin allowlist eksplisit, CSRF token untuk cookie sesi, `SameSite` cookie, `HttpOnly`, `Secure` |
| Rate limit | Terapkan di edge/middleware untuk endpoint login, upload, dan API publik |

## Concurrency di Handler

- Setiap handler yang memulai banyak goroutine harus memakai `errgroup.WithContext(r.Context())` agar pembatalan klien menghentikan pekerjaan turunan.
- Jangan memulai goroutine yang menulis ke `http.ResponseWriter` setelah handler kembali; selesaikan semua penulisan sebelum return.
- Gunakan `sync.Pool` hanya bila profiling membuktikan tekanan alokasi yang signifikan; objek di `Pool` harus di-reset sebelum dikembalikan.
- Lindungi map/state global dengan mutex atau `sync.Map` bila sesuai (bukan keduanya secara acak); hindari lock yang dipegang saat I/O lambat.
- `runtime/pprof` `goroutineleak` (GA sejak Go 1.27) membantu menemukan goroutine yang menunggu selamanya pada channel/mutex yang sudah tak terjangkau — jadikan bagian dari diagnosis kebocoran.

## Checklist Keamanan Before Deploy

- [ ] `ReadHeaderTimeout` & body/header limit aktif; `http.Client` punya timeout.
- [ ] Semua query SQL parameterized; eksekusi proses pakai array argumen; path pengguna dicek prefix-nya.
- [ ] Rahasia tidak di kode/log/respons; `pprof` tidak terekspos publik.
- [ ] TLS min 1.2+, `InsecureSkipVerify=false`, cookie `HttpOnly/Secure/SameSite`.
- [ ] `govulncheck` bersih; `go test -race` lolos; shutdown menutup resource dengan tertib.
