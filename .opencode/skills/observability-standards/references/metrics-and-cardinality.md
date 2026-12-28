# Metrik, Naming & Kardinalitas

## Empat Tipe Metrik & Konvensi Nama

| Tipe | Perilaku | Akhiran nama | Contoh |
| --- | --- | --- | --- |
| Counter | Monoton naik (reset saat restart) | `_total` | `http_requests_total` |
| Histogram | Distribusi observasi + bucket | `_bucket`, `_sum`, `_count` (nama dasar sering `_seconds`) | `http_request_duration_seconds` |
| Summary | Quantile langsung (lebih sulit diagregat) | `_seconds` | `job_duration_seconds` |
| Gauge | Bisa naik/turun | tanpa `_total` | `queue_depth`, `go_goroutines` |

- Gunakan satuan SI pada nama (`_seconds`, `_bytes`), bukan `_ms` atau `_milliseconds`.
- Counter selalu memakai suffix `_total`; exporter Prometheus menambahkan `_total` otomatis dari basis `http_requests`, jadi hindari mendefinisikan dua kali.
- Untuk histogram durasi, nama dasar `http_request_duration_seconds` menghasilkan `..._seconds_bucket`, `_seconds_sum`, `_seconds_count`.

```ts
import { Counter, Histogram, Gauge, Registry } from "prom-client";

export const metrics = {
  requests: new Counter({
    name: "http_requests_total",
    help: "Total permintaan HTTP yang diproses",
    labelNames: ["method", "route", "status"],
  }),
  latency: new Histogram({
    name: "http_request_duration_seconds",
    help: "Durasi pemrosesan permintaan HTTP (detik)",
    labelNames: ["method", "route", "status"],
    buckets: [0.005, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
  }),
  inflight: new Gauge({
    name: "http_requests_inflight",
    help: "Jumlah permintaan yang sedang diproses",
  }),
};
```

## Kardinalitas: Musuh Utama Time Series

Jumlah seri = hasil kali nilai semua label. Tiga label dengan 5 × 20 × 50 kombinasi sudah 5.000 seri per instance; menambah `user_id` dengan 100.000 pengguna akan meledakkan memori Prometheus dan memperlambat kueri.

**Aman sebagai label:** `method`, `status` (kode HTTP), `route` (template), `service`, `env`, `outcome`, `queue`, `error_type` (terbatas / enumerate).

**Dilarang sebagai label:** `user_id`, `email`, `request_id`, `trace_id`, `session_id`, `ip_address`, URL mentah, header, pesan error bebas, nama file unik.

- Normalisasi route sebelum dipakai label: `/users/42` → `/users/:id`, `/orders/abc-123/items` → `/orders/:id/items`. Batasi juga jumlah route tak dikenal dengan label fallback `"unmatched"`.
- Bila butuh analisis per pengguna, gunakan **log terstruktur** atau **trace** (dengan redaction), bukan label metrik.
- Buat daftar label eksplisit di definisi metrik (`labelNames`) agar tidak ada label dinamis yang muncul saat runtime.

## Instrumentasi yang Benar

```ts
export async function withHttpMetrics<T>(
  method: string, route: string, fn: () => Promise<{ status: number; value: T }>,
): Promise<T> {
  const end = metrics.latency.startTimer({ method, route });
  metrics.inflight.inc();
  try {
    const res = await fn();
    metrics.requests.inc({ method, route, status: String(res.status) });
    return res.value;
  } catch (err) {
    metrics.requests.inc({ method, route, status: "500" });
    throw err;
  } finally {
    end({ method, route });
    metrics.inflight.dec();
  }
}
```

- Catat metrics di `finally` agar durasi dan gauge selalu kembali ke keadaan konsisten meski terjadi error/timeout.
- Jangan mengukur latensi dengan `Date.now()` dua kali bila histogram `startTimer`/`Observer` tersedia; hindari juga metrik yang dihitung dari rata-rata (rata-rata menyembunyikan tail latency).
- Gunakan `histogram_quantile(0.95, sum by (le, route) (rate(http_request_duration_seconds_bucket[5m])))` untuk p95, bukan `avg`.
- Hindari *label churn*: inisialisasi series yang diharapkan saat startup bila kardinalitasnya kecil dan stabil.

## Eksposur & Scraping

- Ekspor `/metrics` pada port/listener terpisah dari traffic publik, atau batasi akses lewat network policy/auth.
- Tetapkan interval scrape (mis. 15–30 detik) dan pastikan scrape timeout < interval; hindari query yang lebih cepat dari resolusi data.
- Gunakan `process_*` / `go_*` metrik bawaan runtime untuk saturasi (memori, GC, goroutine, file descriptor) sebagai pelengkap golden signals.
- Uji bahwa metrik bertambah saat request masuk, tidak bocor series baru saat input pengguna berubah, dan tetap tersedia saat graceful shutdown sampai scrape terakhir selesai.
