# SLI/SLO, Error Budget, Alerting, Probe & Runbook

## SLI → SLO → SLA

| Konsep | Arti | Contoh |
| --- | --- | --- |
| SLI | Indikator terukur dari pengalaman pengguna | Rasio request sukses (bukan 5xx), p95 latensi checkout |
| SLO | Target yang disepakati untuk SLI dalam jendela waktu | 99,9% availability dalam 30 hari; p95 < 300 ms |
| SLA | Konsekuensi bisnis/kontrak bila SLO dilanggar | Kredit layanan, denda, atau janji dukungan |

```yaml
service: checkout-api
owner: team-payments
sli:
  availability:
    expression: sum(rate(http_requests_total{status!~"5.."}[5m])) / sum(rate(http_requests_total[5m]))
  latency:
    expression: histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[5m])))
slo:
  target: 0.999
  window: 30d
  latency_target_seconds: 0.3
```

- Pilih SLI yang mencerminkan apa yang dirasakan pengguna (availability, latency, freshness data, correctness), bukan sekadar "container hidup".
- Jangan menetapkan SLO 100%: mustahil dicapai, menghilangkan ruang untuk deploy dan perbaikan.
- Evaluasi SLO dengan *rolling window* atau *calendar window* yang konsisten, dan laporkan pelanggaran sebagai data perbaikan produk, bukan hukuman individu.

## Error Budget & Burn-Rate Alerting

`error budget = 1 - SLO`. Untuk SLO 99,9% / 30 hari, anggaran error ≈ 43,2 menit.

Alert berbasis **multi-window, multi-burn-rate** menghindari dua kegagalan umum: alert berisik karena lonjakan 1 menit, dan alert terlambat karena rata-rata 30 hari yang terlalu lambat.

| Jendela cepat | Jendela panjang | Burn rate | Tindakan |
| --- | --- | --- | --- |
| 5 m | 1 h | 14,4× | `page` (habiskan ~2% budget dalam 1 jam) |
| 30 m | 6 h | 6× | `page` (~5% budget dalam 6 jam) |
| 2 h | 1 d | 3× | `ticket` (~10% budget dalam 1 hari) |
| 6 h | 3 d | 1× | `ticket` (budget habis dalam 3 hari) |

```yaml
alert: CheckoutHighErrorBurnRate
expr: |
  (
    (1 - sum(rate(http_requests_total{status!~"5.."}[5m])) / sum(rate(http_requests_total[5m])))
      > (14.4 * (1 - 0.999))
  and
    (1 - sum(rate(http_requests_total{status!~"5.."}[1h])) / sum(rate(http_requests_total[1h])))
      > (14.4 * (1 - 0.999))
  )
for: 2m
labels: { severity: page, service: checkout-api }
annotations:
  summary: "Anggaran error checkout terbakar cepat"
  runbook_url: "https://docs.internal/runbooks/checkout-error-budget"
```

- `page` hanya untuk kondisi yang harus ditindaklanjuti manusia sekarang; sisanya gunakan `ticket` / dashboard.
- Hindari alert pada metrik yang tidak berkorelasi dengan SLI (mis. CPU 80% saat latensi dan error masih normal) sebagai `page`; jadikan peringatan kapasitas / auto-scaling.
- Setiap alert wajib memiliki `severity`, `service`, `owner`, `runbook_url`, dan `summary` yang menjelaskan dampak pengguna.
- Uji alert lewat *alert simulation* pada data historis atau fault injection agar tidak diam-diam rusak (lihat `testing-standards`).

## Golden Signals & Dashboard

Dashboard on-call menampilkan empat sinyal dalam satu layar, plus SLO/error budget:

1. **Latency** — p50/p95/p99 dari histogram (bukan rata-rata), dibedakan `route` & `method`.
2. **Traffic** — request per detik, dibedakan status dan endpoint utama.
3. **Errors** — rasio 5xx, timeout, dan error dependensi eksternal.
4. **Saturation** — CPU, memori, connection pool, panjang antrean, goroutine/event loop lag.

Sertakan penanda waktu deploy (annotation dari pipeline `devops-standards`) agar korelasi regresi dengan rilis baru terlihat segera.

## Health, Readiness & Liveness Probe

| Probe | Pertanyaan | Kegagalan menyebabkan | Cek yang diperbolehkan |
| --- | --- | --- | --- |
| Startup | Apakah proses selesai inisialisasi? | Container di-restart setelah `failureThreshold` | Migrasi/cache awal |
| Readiness | Apakah layanan siap menerima traffic? | Pod dihapus dari Service/load balancer | Dependensi wajib (DB, cache kritis) |
| Liveness | Apakah proses masih sehat atau deadlock? | Container di-restart | **Hanya** state internal proses |

- `/live` **jangan** memeriksa DB/API eksternal: gangguan dependensi akan memicu restart massal (cascading failure) yang memperparah insiden.
- `/ready` boleh mengecek dependensi, tetapi dengan timeout singkat dan tanpa query berat; saat dependensi turun, lebih baik berhenti menerima traffic daripada mengembalikan 5xx massal.
- Endpoint health tidak boleh membutuhkan autentikasi pengguna atau menulis log pada setiap scrape.

## Runbook yang Dapat Dipakai On-Call

Setiap alert `page` memiliki runbook singkat (1–2 layar) berisi:

- **Gejala & dampak:** SLI apa yang turun, pengguna mana yang terkena.
- **Diagnosis 3 langkah:** link dashboard, kueri log/top trace dengan `traceId`, cek perubahan deploy terakhir.
- **Mitigasi:** langkah aman (scale, turunkan sampling, rollback ke digest sebelumnya lewat prosedur `devops-standards`), beserta risikonya.
- **Eskalasi & pemilik:** siapa dihubungi bila mitigasi gagal dalam N menit.
- **Pasca-insiden:** catat error budget yang terpakai, akar masalah, dan tindakan pencegahan.
