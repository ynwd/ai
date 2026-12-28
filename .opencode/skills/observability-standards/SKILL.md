---
name: observability-standards
description: Standar observabilitas layanan modern — structured logging, metrik berkardinalitas rendah, distributed tracing OTel, SLI/SLO/error budget, alerting berbasis SLO, serta health probe dan runbook. Gunakan saat menulis atau mereview instrumentasi aplikasi, konfigurasi monitoring, dashboard, dan alert produksi.
---

# Observability Standards & Best Practices

Standar instrumentasi yang membuat perilaku layanan dapat dipahami saat insiden tanpa membocorkan data sensitif: tiga pilar telemetri (log, metrik, trace) yang saling terhubung, SLI/SLO yang menggerakkan alert, serta probe health yang jujur. Melengkapi `nodejs-standards`, `golang-standards`, dan `devops-standards`.

## Prinsip Inti

1. **Tiga pilar yang saling melengkapi.** Log terstruktur (JSON) untuk detail kejadian, metrik agregat untuk tren & SLO, dan distributed trace untuk perjalanan request lintas layanan; korelasikan dengan `requestId`/`traceId`.
2. **Satu Konvensi Semantik (OpenTelemetry).** Pakai atribut standar OTel (`http.request.method`, `http.response.status_code`, `service.name`, `span.kind`) agar dashboard dan backend telemetri tetap konsisten lintas stack.
3. **Kardinalitas label rendah.** Label metrik hanya untuk dimensi terbatas (`method`, `status`, `route` yang sudah dinormalisasi); **jangan** memakai `user_id`, `email`, `request_id`, atau `session_id` sebagai label (ledakan seri time-series).
4. **Naming metrik yang konsisten.** Counter berakhir `_total`, histogram/ringkasan durasi memakai `_seconds` (dan `_bucket` pada series histogram); hindari nama ambigu seperti `requests`.
5. **SLO menggerakkan alert.** Definisikan SLI terukur, target SLO, dan *error budget*; alert berbasis *burn rate* dan gejala pengguna, bukan ambang CPU/memori yang berisik (*noise*).
6. **Privasi & biaya terkendali.** Redaksi PII/rahasia sebelum log diekspor, sampling trace adaptif (head/tail), dan batasi ukuran/volume log serta atribut span.
7. **Probe jujur & runbook siap.** Liveness, readiness, dan startup probe memisahkan "proses hidup" dari "siap melayani"; setiap alert penting memiliki dashboard dan runbook yang bisa dijalankan on-call.

## Workflow Standar

### 1. Inspeksi dulu
Periksa instrumentasi yang sudah ada (logger, exporter OTel, Prometheus, dashboard, alert rule, SLO doc) dan endpoint `/health*`. Jalankan checker:

```sh
sh .opencode/skills/observability-standards/scripts/check-observability.sh src/ config/
```

### 2. Terapkan structured logging yang aman
```ts
const logger = pino({ level: process.env.LOG_LEVEL ?? "info", redact: ["req.headers.authorization", "*.password", "*.token"] });
logger.info({ requestId, traceId, route, statusCode, durationMs }, "request selesai");
```
- Satu baris JSON per kejadian dengan field konsisten: `timestamp`, `level`, `service`, `requestId`, `traceId`, `message`.
- **Jangan** `console.log`/`console.debug` di kode aplikasi; **jangan** mencatat `password`, `token`, `authorization`, `secret`, `apiKey`, atau PII lain.
- Gunakan level yang tepat: `error` untuk kegagalan yang butuh tindakan, `warn` untuk degradasi, `info` untuk peristiwa bisnis/permintaan, `debug` hanya saat investigasi non-produksi.
- Teruskan `requestId` / `traceId` lintas batas (HTTP header `traceparent`, queue message, background job) dengan `AsyncLocalStorage` / `context.Context` (lihat `nodejs-standards`, `golang-standards`).

Detail: `references/logging-and-tracing.md`.

### 3. Definisikan metrik dengan kardinalitas rendah
```ts
const httpRequestsTotal = new Counter({
  name: "http_requests_total",
  help: "Total permintaan HTTP",
  labelNames: ["method", "route", "status"],
});
const httpRequestDurationSeconds = new Histogram({
  name: "http_request_duration_seconds",
  help: "Durasi permintaan HTTP dalam detik",
  labelNames: ["method", "route", "status"],
  buckets: [0.005, 0.025, 0.1, 0.25, 1, 5],
});
```
- Counter `_total` (monoton naik), gauge untuk nilai saat ini, histogram `_seconds`/`_bucket` untuk distribusi latensi; gunakan `_created` bila OTel membutuhkannya.
- Normalisasi route (`/users/:id`, bukan `/users/12345`); jangan memasukkan ID pengguna, email, IP, atau `request_id` ke label.
- Eksport `/metrics` dengan scraping yang diautentikasi/terisolasi dari traffic publik.

### 4. Instrumen trace OpenTelemetry & sampling
```ts
const tracer = trace.getTracer("orders-api");
await tracer.startActiveSpan("orders.create", (span) => {
  span.setAttribute("http.request.method", "POST"); // semantic conventions OTel
  return handleOrder(ctx).finally(() => span.end());
});
```
- Propagasi `traceparent`/`tracestate` (W3C) pada HTTP, gRPC, dan pesan antrean; gunakan ID dari `crypto.randomUUID()` / generator OTel, **bukan** `Math.random()`.
- Sampling: head-based untuk volume stabil, tail-based untuk mempertahankan span error/latensi tinggi; turunkan sampling di produksi bila biaya exporter naik.
- Redact atribut span yang mengandung PII/rahasia dan atur batas panjang atribut.

Detail: `references/logging-and-tracing.md`.

### 5. Tetapkan SLI/SLO, alert, dashboard & runbook
```yaml
service: checkout-api
sli:
  availability: "successful_requests / total_requests"
  latency_p95: "histogram_quantile(0.95, http_request_duration_seconds_bucket)"
slo:
  target: 0.999
  window: 30d
error_budget:
  burn_rate_alerts:
    - { short: 1h, burn_rate: 14.4, severity: page }
    - { long: 6h, burn_rate: 6, severity: ticket }
```
- SLI mengukur pengalaman pengguna (availability, latency, freshness), SLO adalah targetnya; SLA adalah konsekuensi kontrak di luar SLO.
- Alert berbasis *error budget burn rate* (multi-window, multi-burn-rate) atau gejala nyata; hindari alert pada metrik infrastruktur yang tidak berdampak pada pengguna.
- Setiap alert `page` wajib punya dashboard (golden signals + perbandingan dengan baseline) dan runbook berisi langkah diagnosis, mitigasi, eskalasi, dan rollback.

Detail: `references/slo-alerting-and-runbooks.md`.

### 6. Probe health & verifikasi
```yaml
readinessProbe:
  httpGet: { path: /ready, port: 8080 }
  periodSeconds: 5
livenessProbe:
  httpGet: { path: /live, port: 8080 }
  periodSeconds: 10
```
- `/live` hanya mengecek proses tidak mati (**jangan** bergantung pada DB), `/ready` mengecek dependensi yang wajib tersedia sebelum menerima traffic; startup probe melindungi inisialisasi lambat.
- Verifikasi korelasi `requestId` → log → trace → metrik pada satu permintaan uji, lalu uji jalur error dan redaction PII.

```sh
sh .opencode/skills/observability-standards/scripts/check-observability.sh src/ deploy/
```

### 7. Laporkan hasil
Ringkas instrumentasi baru (field log, metrik, span), perubahan SLO/alert beserta justifikasi error budget, dan pembaruan dashboard/runbook.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Log aplikasi | Logger terstruktur JSON + `redact`, bukan `console.log` |
| Korelasi lintas layanan | `requestId` + `traceId` / header W3C `traceparent` |
| Nama metrik | Counter `_total`, histogram `_seconds`/`_bucket`, gauge tanpa suffix wajib |
| Label metrik | Dimensi rendah: `method`, `status`, `route` ternormalisasi |
| Durasi/percentile | Histogram + `histogram_quantile`, bukan rata-rata |
| ID trace/span | OTel SDK / `crypto.randomUUID()`, bukan `Math.random()` |
| Target keandalan | SLI + SLO + error budget (bukan sekadar uptime host) |
| Alert | Multi-window burn rate pada SLO, berbasis gejala pengguna |
| Probe Kubernetes | `/live` (proses), `/ready` (dependensi), startup probe |
| Investigasi insiden | Dashboard golden signals + runbook + trace contoh error |

## Larangan Keras

- `console.log`/`console.debug` di kode aplikasi; log `password`, `token`, `authorization`, `secret`, `apiKey`, atau PII tanpa redaction.
- Label metrik berkardinalitas tinggi (`user_id`, `email`, `request_id`, `session_id`) atau route mentah berisi parameter/ID.
- `level: "debug"` pada konfigurasi produksi; SLO tanpa `target`/`objective` yang terukur; alert tanpa runbook atau pemilik.
- `Math.random()` untuk `traceId`/`spanId`; memaksa sampling 100% di traffic produksi besar tanpa batas biaya.
- Alerting berbasis noise (ambang CPU/memori tunggal tanpa kaitan SLO), mengirim alert tanpa severity/prioritas yang jelas.
- Menjadikan liveness probe mengecek database/API eksternal (memicu restart cascade saat dependensi gangguan).
- Membocorkan endpoint `/metrics` atau header `traceparent` intern ke pihak yang tidak berwenang; mengabaikan kegagalan exporter secara silent.

## Referensi

- `references/logging-and-tracing.md` — structured log, redaction PII, korelasi ID, semantic conventions OTel, sampling.
- `references/metrics-and-cardinality.md` — tipe metrik, naming `_total`/`_bucket`, kardinalitas, percentiles, instrumentasi.
- `references/slo-alerting-and-runbooks.md` — SLI/SLO/SLA, error budget, burn-rate alerting, dashboard, probe, runbook.
- `scripts/check-observability.sh` — pengecekan statis read-only (butuh `python3`).
