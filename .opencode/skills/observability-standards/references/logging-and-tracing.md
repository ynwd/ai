# Structured Logging, Redaction & Distributed Tracing

## Log Terstruktur (JSON)

Satu kejadian = satu objek JSON satu baris (NDJSON) agar mudah diindeks dan dikorelasi:

```ts
logger.info({
  timestamp: new Date().toISOString(),
  level: "info",
  service: "orders-api",
  requestId: req.id,
  traceId: context.traceId,
  http: { request: { method: "POST" }, response: { status_code: 201 } },
  durationMs: 42,
  msg: "pesanan dibuat",
});
```

- Gunakan satu logger aplikasi (Pino, winston, `log/slog`, `tracing` Rust) dengan level konfigurabel; hapus `console.log`/`console.debug` dari jalur aplikasi (tes boleh memakainya).
- Field konsisten di seluruh layanan memudahkan filter lintas service saat insiden. Jangan mengirim stack trace mentah ke klien (lihat `nodejs-standards`).
- Level: `error` untuk failure yang memengaruhi request/SLO, `warn` untuk retry/degradasi, `info` untuk lifecycle & request ringkas, `debug` only saat investigasi (non-produksi).
- Hindari `level: "debug"` pada konfigurasi produksi: volume log meledak dan berisiko membocorkan payload sensitif.

## Redaksi PII & Rahasia

Konfigurasi redaction harus berada di logger, bukan bergantung pada disiplin tiap pemanggil:

```ts
const logger = pino({
  redact: {
    paths: [
      "req.headers.authorization",
      "req.headers.cookie",
      "*.password",
      "*.token",
      "*.apiKey",
      "*.secret",
      "user.email",
    ],
    censor: "[REDACTED]",
  },
});
```

- Daftar sensitif minimal: `password`, `passwd`, `token`, `authorization`, `secret`, `apiKey`/`api_key`, cookie, nomor kartu, NIK, dan data pribadi lain sesuai kebijakan privasi.
- Jangan pernah membangun objek log dengan field sensitif lalu mengandalkan filter downstream: log bisa masuk buffer/stdout sebelum filter berjalan.
- Terapkan redaction juga pada atribut span, pesan error eksternal, dan payload antrean yang di-log saat retry gagal.
- Bila rahasia terekspos di log/artifact, rotasi kredensial terlebih dahulu (lihat `git-standards/references/safety-recovery.md`).

## Korelasi `requestId` & `traceId`

1. Entry point (HTTP/middleware/queue consumer) membaca `traceparent` (W3C) bila ada, atau membuat `traceId` baru dari OTel SDK / `crypto.randomUUID()`.
2. Simpan konteks di storage asinkron: `AsyncLocalStorage` (Node/Bun) atau `context.Context` (Go); jangan meneruskan ID sebagai parameter manual ke seluruh fungsi bila konteks tersedia.
3. Sertakan `requestId`/`traceId` di setiap log baris, span, dan (untuk diagnosis) header respons `X-Request-Id`.
4. Teruskan konteks pada panggilan keluar: HTTP client, gRPC, SQL driver, dan producer antrean (inject `traceparent` ke header/metadata).
5. Pekerja latar belakang / retry harus mewarisi `traceId` atau membuat span child yang merujuk ID asal.

```go
func handler(w http.ResponseWriter, r *http.Request) {
    ctx := r.Context()
    traceID := trace.SpanContextFromContext(ctx).TraceID().String()
    slog.InfoContext(ctx, "request selesai", "trace_id", traceID, "route", r.URL.Path)
}
```

## OpenTelemetry Semantic Conventions

Gunakan nama atribut standar agar kueri dan dashboard tidak berbeda antar bahasa:

| Konsep | Atribut OTel |
| --- | --- |
| Layanan | `service.name`, `service.version`, `deployment.environment` |
| HTTP | `http.request.method`, `http.response.status_code`, `url.path` (ternormalisasi) |
| RPC/DB | `rpc.system`, `db.system`, `db.operation`, `db.response.status_code` |
| Span | `span.kind` (`server`/`client`/`internal`), `error` (boolean), `exception.message` |
| Messaging | `messaging.system`, `messaging.operation`, `messaging.destination.name` |

- Jangan membuat atribut bebas seperti `user.email` atau `card.number` pada span; simpan `user.id` hanya bila memang diperlukan dan diizinkan (kardinalitas trace lebih longgar dari metrik, tetapi tetap hindari PII).
- Tandai error dengan `span.RecordError(err)` + `span.SetStatus(codes.Error, ...)`, bukan hanya log terpisah tanpa kaitan span.

## Sampling & Biaya

- **Head-based sampling** (mis. 10% + 100% error): sederhana, deterministik, cocok untuk volume besar.
- **Tail-based sampling** (collector): simpan jejak dengan error atau latensi di atas p95, buang jejak normal; membutuhkan buffer & resource collector.
- Semua error yang memicu page sebaiknya tetap tersimpan; turunkan sampling bila kuota exporter terlampaui, dan catat persentase sampling di dashboard agar interpretasi data tidak menyesatkan.
- Batasi jumlah atribut span dan ukuran body yang di-log (truncation) agar satu payload besar tidak mengganggu pipeline telemetri.
