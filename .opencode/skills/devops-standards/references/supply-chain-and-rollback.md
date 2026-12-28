# Supply Chain, CVE Scanning & Rollback

## Pemindaian CVE sebagai Quality Gate

Pemindaian harus berjalan pada dua titik: kode/sumber dependensi saat PR, dan image final sebelum dipromosikan ke registry produksi.

```yaml
- name: Scan dependensi & filesystem
  uses: aquasecurity/trivy-action@<sha>
  with:
    scan-type: fs
    severity: CRITICAL,HIGH
    ignore-unfixed: true
    exit-code: "1"

- name: Scan image final
  run: |
    trivy image --severity CRITICAL,HIGH --ignore-unfixed \
      --exit-code 1 registry.example.com/app:"${GITHUB_SHA}"
```

- Alternatif: `docker scout cves --only-severity critical,high --exit-code 1 <image>`.
- Simpan laporan/SBOM (`trivy image --format spdx-json --output sbom.json`) bersama artifact rilis untuk audit.
- Kebijakan umum: blokir `CRITICAL`/`HIGH` yang memiliki perbaikan; untuk yang belum diperbaiki (`unfixed`), evaluasi mitigasi kompensasi dan catat exception dengan pemilik serta tenggat.
- Perbarui base image secara rutin: mayoritas CVE pada container berasal dari OS/dependensi base image, bukan kode aplikasi.

Contoh kebijakan pengecualian yang terdokumentasi (bukan `ignore` tanpa jejak):

| CVE | Status | Mitigasi kompensasi | Pemilik | Kedaluwarsa |
| --- | --- | --- | --- | --- |
| CVE-2026-xxxx | `unfixed` di base image | Endpoint tidak diekspos, network policy memblokir akses | team-platform | 2026-02-01 |

Setiap pengecualian wajib memiliki tiket perbaikan dan tanggal evaluasi ulang; jangan menonaktifkan scan seluruhnya demi rilis cepat.

## Artifact Immutable & Provenance

- **Satu build, banyak environment.** Bangun image sekali di job `build`, tag dengan SHA commit (`app:<git-sha>`) atau digest (`app@sha256:...`), lalu promosikan digest yang sama dari staging ke produksi. Jangan rebuild untuk produksi.
- Dilarang menimpa tag yang sudah dipakai produksi (mis. `app:prod` yang selalu berubah). Gunakan tag unik + pointer/alias yang diperbarui secara atomik.
- Aktifkan signing/verifikasi (Sigstore Cosign, Docker Content Trust, atau notasi) dan verifikasi signature di cluster sebelum deploy bila kebijakan keamanan menuntutnya.
- Simpan metadata rilis: SHA commit, digest image, hasil scan, approver, dan waktu deploy.

```yaml
# Contoh metadata rilis yang disimpan bersama artifact
release:
  commit: ab12cd34ef567890
  image: registry.example.com/app@sha256:9f86d081...
  sbom: sbom.spdx.json
  cve_scan: pass-critical-high
  approved_by: team-platform
  deployed_at: "2026-12-28T09:00:00Z"
```

Verifikasi tanda tangan sebelum deploy bila dipakai:

```sh
cosign verify --key cosign.pub "registry.example.com/app@${digest}"
```

```sh
# Deploy/rollback dengan digest yang sama (idempoten)
sha="ab12cd34..."
digest=$(crane digest "registry.example.com/app:${sha}")
kubectl set image deployment/app "app=registry.example.com/app@${digest}"
kubectl rollout status deployment/app --timeout=180s
```

## Strategi Deploy & Rollback

| Strategi | Cocok untuk | Catatan |
| --- | --- | --- |
| Rolling update | Stateless, kompatibel mundur | Cepat, perlu `readinessProbe` agar traffic tidak ke pod yang belum siap |
| Canary (5% → 25% → 100%) | Layanan berisiko / traffic tinggi | Bandingkan error rate & latency dengan SLO sebelum menaikkan porsi |
| Blue/green | Perubahan skema/backend besar | Rollback = alihkan traffic ke environment lama, membutuhkan kapasitas 2× |
| Recreate | Worker non-stateless / cron | Ada downtime singkat; hindari untuk layanan publik |

Aturan rollback:

1. **Rollback = redeploy artifact versi sebelumnya**, bukan `git revert` + build ulang saat insiden (build bisa gagal atau menghasilkan image berbeda).
2. Migrasi database harus *expand → migrate → contract* dan kompatibel dengan versi aplikasi lama agar rollback aplikasi aman (lihat `database-standards`).
3. Tentukan *rollback trigger* sebelum rilis: mis. error rate > SLO selama 5 menit, p95 latency naik 2×, atau health probe gagal berulang.
4. Latih prosedur rollback di staging dan pastikan approver produksi mengetahui perintahnya.
5. Setelah rollback, buka insiden/postmortem; jangan langsung mendeploy ulang versi yang gagal tanpa perbaikan teridentifikasi.

## Post-Deploy Verification

- Cek `kubectl rollout status` / healthcheck container dan readiness probe.
- Jalankan smoke test gegen endpoint kritis (bukan hanya `/health` yang dangkal) dengan identitas non-produksi.
- Amati metrik golden signals (latency, traffic, error, saturation) dan alert SLO selama jendela canary (lihat `observability-standards`).
- Simpan runbook berisi: lokasi dashboard, perintah rollback, env/secret yang berubah, dan kontak on-call.
