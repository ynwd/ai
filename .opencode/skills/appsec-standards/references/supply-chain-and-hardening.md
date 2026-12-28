# Supply Chain, Header Keamanan, Rate Limiting & Rahasia

## Rantai Pasok Dependensi (Supply Chain)

- **Pin & kunci**: commit lockfile (`package-lock.json`, `bun.lock`, `go.sum`, `uv.lock`, `poetry.lock`), gunakan versi eksak untuk produksi, dan hindari menambah dependensi hanya untuk fungsi satu baris.
- **Audit otomatis di CI**: `npm audit --omit=dev`, `bun audit`, `govulncheck ./...`, `pip-audit`, plus secret scanning (`gitleaks`/`trufflehog`) pada diff dan seluruh riwayat saat onboarding.
- **SBOM**: hasilkan CycloneDX/SPDX per rilis (`syft`, `cdxgen`) dan simpan sebagai artefak rilis agar respons insiden cepat saat CVE baru muncul.
- **Integritas artefak**: verifikasi checksum/signature paket & image container, gunakan image base minimal/pinned by digest, dan batasi registri yang dipercaya.
- **Tindak lanjut CVE**: triade berdasarkan *exploitability* dan paparan; patch kritis segera, jangan menunda dengan menonaktifkan audit atau menambah pengecualian permanen tanpa alasan & tanggal kedaluwarsa.

## Header Keamanan HTTP

| Header | Nilai awal yang aman | Tujuan |
| --- | --- | --- |
| `Content-Security-Policy` | `default-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'self'` | Mitigasi XSS & clickjacking |
| `Strict-Transport-Security` | `max-age=31536000; includeSubDomains` (setelah HTTPS stabil) | Paksa TLS 1.2+ |
| `X-Content-Type-Options` | `nosniff` | Cegah MIME sniffing |
| `X-Frame-Options` | `DENY` (fallback untuk browser lama) | Clickjacking |
| `Referrer-Policy` | `strict-origin-when-cross-origin` | Batasi kebocoran URL/token |
| `Permissions-Policy` | `camera=(), microphone=(), geolocation=()` | Batasi API browser |
| `Cache-Control` | `no-store` pada respons berisi data sensitif | Cegah data tersimpan di cache bersama |

Contoh (Node/Express dengan Helmet):
```js
app.use(helmet({ contentSecurityPolicy: { directives: {
  defaultSrc: ["'self'"], scriptSrc: ["'self'"], frameAncestors: ["'none'"], objectSrc: ["'none'"],
}} }));
app.use(rateLimit({ windowMs: 60_000, limit: 100, standardHeaders: true, legacyHeaders: false }));
```
- CORS: `origin` berupa allowlist eksplisit (fungsi yang mencocokkan daftar domain), **jangan** `origin: "*"` bersama `credentials: true`; batasi metode & header, dan set `Vary: Origin`.
- Samakan konfigurasi di reverse proxy/Ingress agar header tidak tertimpa atau ganda.

## Rate Limiting & Perlindungan DoS

- Terapkan limit per IP **dan** per akun/tenant pada login, reset password, OTP, upload, dan endpoint mahal; kombinasikan dengan *exponential backoff* serta CAPTCHA/Challenge hanya bila diperlukan.
- Batasi body size, ukuran file, konkurensi worker, dan jumlah item per permintaan; gunakan pagination dengan batas `limit`.
- Setiap panggilan eksternal memakai timeout + `AbortController`/`context.WithTimeout`, circuit breaker, dan retry terbatas dengan jitter (jangan retry request non-idempoten tanpa idempotency key).
- Lindungi query mahal dengan indeks, batas waktu eksekusi DB, dan *statement timeout*.

## Rahasia & Rotasi

**Penyimpanan**
- Rahasia (password DB, API key, signing key, privat key) di secret manager (Vault, AWS/GCP/Azure Secrets Manager) atau env terinjeksi saat runtime; **`.env` dan `*.pem`/`*.key` tidak pernah di-commit**.
- Pisahkan rahasia per lingkungan (dev/staging/prod), beri hak baca hanya pada layanan yang membutuhkan, dan aktifkan audit akses secret manager.
- Gunakan `.env.example` berisi nama variabel tanpa nilai asli; validasi keberadaan rahasia wajib saat startup (fail fast).

**Rotasi**
- Rotasi terjadwal (mis. 30–90 hari untuk kredensial layanan, segera untuk token yang dicabut/terekspos) dengan strategi *overlap* (dua kunci aktif sementara) agar tidak ada downtime.
- **Bila terekspos di kode, log, artifact, atau commit: ROTASI/CABUT KREDENSIAL DULU**, baru kemudian perbaiki kode, `.gitignore`, dan riwayat-git; rewrite riwayat tanpa rotasi tidak mengamankan token yang sudah bocor (lihat `git-standards/references/safety-recovery.md`).
- Jangan menempelkan nilai rahasia ke pesan commit, tiket, log CI, atau screenshot; *mask* pada output perintah & UI CI.

## Logging Tanpa PII & Respons Error

```ts
logger.info({ requestId, method, path, status, durationMs }, "request selesai");
logger.warn({ requestId, reason: "rate_limit" }, "permintaan ditolak");
```
- Log **JSON terstruktur** dengan level, `requestId`, `actorId` (ID internal, bukan email/NIK), durasi, dan kode error; redaksi default untuk `authorization`, `cookie`, `password`, `token`, `secret`, `api_key`, nomor kartu, dan PII.
- Jangan log body permintaan/respons mentah pada endpoint auth, pembayaran, atau data kesehatan; bila perlu, log hanya field yang sudah di-*allowlist*.
- Error handler terpusat: log detail di server, kembalikan `{ error: "Internal Server Error", requestId }` dengan status `500`; **jangan** mengirim `err.stack`, query SQL, atau konfigurasi internal ke klien.
- Terapkan retensi log, kontrol akses pembacaan log, dan alert pada lonjakan `401/403/429` serta error `5xx`.

## Contoh Integrasi CI & Runtime Minimal

```yaml
# Cuplikan langkah CI (disusun cepat → lambat)
- run: npm ci --ignore-scripts
- run: npm audit --omit=dev --audit-level=high
- run: npx gitleaks detect --no-git
- run: npm test && sh .opencode/skills/appsec-standards/scripts/check-appsec.sh src/
- run: syft . -o cyclonedx-json=sbom.json
```
- Gunakan `npm ci`/`bun install --frozen-lockfile` agar lockfile tidak berubah diam-diam di CI; hindari `--ignore-scripts` hanya bila dependensi memang tidak membutuhkan *postinstall* yang terverifikasi.
- Jalankan pemindaian rahasia pada seluruh riwayat saat pertama kali mengaktifkan, lalu pada diff/PR setiap perubahan; simpan laporan sebagai artefak dengan akses terbatas.
- **Container produksi**: image base minimal/pinned by digest, multi-stage build, user non-root (`USER 10001`), `readOnlyRootFilesystem: true`, drop semua Linux capabilities, dan tidak memasang shell/debugger yang tidak diperlukan.
- **Kubernetes**: `runAsNonRoot: true`, `allowPrivilegeEscalation: false`, `seccompProfile: RuntimeDefault`, `resources.limits`, serta `NetworkPolicy` yang membatasi egress hanya ke layanan yang dibutuhkan.
- **Respons insiden**: simpan SBOM per versi rilis agar saat CVE baru muncul, tim dapat menanyakan *"image/artifact mana yang memuat paket terdampak?"* dalam hitungan menit, lalu lakukan patch + redeploy dan verifikasi tidak ada rahasia yang ikut terdampak.

## Checklist Review

- [ ] Lockfile di-commit, audit CVE & secret scanning aktif di CI, SBOM dihasilkan per rilis.
- [ ] CSP, HSTS, nosniff, frame-ancestors, Referrer-Policy, dan Cache-Control sensitif terpasang.
- [ ] CORS allowlist eksplisit; rate limiting pada endpoint publik/auth.
- [ ] Rahasia di secret manager, `.env` ter-ignore, rotasi didokumentasikan; rotasi pertama saat bocor.
- [ ] Log terstruktur tanpa PII/rahasia; respons error generik dengan `requestId`.
