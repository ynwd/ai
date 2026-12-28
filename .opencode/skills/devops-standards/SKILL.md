---
name: devops-standards
description: Standar DevOps, container, dan CI/CD modern — image minimal & pinned, multi-stage build, least privilege, rahasia aman, pipeline hermetik, pemindaian CVE, dan rollback artifact immutable. Gunakan saat menulis atau mereview Dockerfile, docker-compose, workflow CI/CD, dan strategi deploy.
---

# DevOps Standards & Best Practices

Standar pengiriman perangkat lunak yang aman dan dapat diulang untuk container dan pipeline CI/CD: image kecil yang deterministik, proses non-root, rahasia yang tidak pernah masuk ke layer, serta deploy yang bisa dibatalkan dengan cepat. Melengkapi `git-standards` untuk proteksi branch dan `observability-standards` untuk health probe di produksi.

## Prinsip Inti

1. **Reproducible & pinned.** Pin image dasar pada versi minor/spesifik atau digest `sha256`, pin versi action ke SHA commit, dan komit lockfile agar build hermetik serta dapat diaudit.
2. **Image kecil, layer efisien.** Gunakan base image minimal (`alpine`/`distroless`/`scratch`) dan multi-stage build; urutkan instruksi dari paling jarang berubah ke paling sering berubah agar cache layer bekerja.
3. **Least privilege di setiap lapis.** Jalankan proses sebagai `USER` non-root, hapus capability yang tidak perlu (`cap_drop: ALL`), hindari `--privileged`, dan jangan memberi `chmod 777`.
4. **Rahasia tidak pernah menempel di artifact.** Suntikkan kredensial lewat secret manager, build secret (`RUN --mount=type=secret`), atau `secrets.*` orchestrator; **jangan** menaruhnya di `ENV`, `ARG` dengan nilai literal, layer image, atau log CI.
5. **Pipeline hermetik & aman.** Jalankan test/lint/scan pada kode yang masih bisa dipercaya, batasi permission `GITHUB_TOKEN`, hindari `pull_request_target` pada kode PR yang belum dipercaya, dan wajibkan approval sebelum deploy produksi.
6. **Artifact immutable & rollback cepat.** Tag image dengan SHA commit (bukan `:latest`), tanda tangani/verifikasi bila memungkinkan, dan simpan versi sebelumnya agar rollback = redeploy artifact lama, bukan rebuild.
7. **Verifikasi otomatis sebelum rilis.** `HEALTHCHECK`, pemindaian CVE (`trivy`/`docker scout`), dan uji smoke pasca-deploy menjadi gerbang rilis; kegagalan menghentikan promosi.

## Workflow Standar

### 1. Inspeksi dulu
Baca `Dockerfile`, `.dockerignore`, `docker-compose.yml`, `.github/workflows/*.yml`, dan konfigurasi deploy yang ada. Periksa apakah sudah ada base image yang dipin, user non-root, dan secret manager. Jalankan checker:

```sh
sh .opencode/skills/devops-standards/scripts/check-devops.sh .
```

### 2. Susun Dockerfile multi-stage yang aman
```dockerfile
# syntax=docker/dockerfile:1.7
FROM golang:1.27-alpine@sha256:<digest> AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -o /out/server ./cmd/server

FROM gcr.io/distroless/static-debian12:nonroot@sha256:<digest>
WORKDIR /app
COPY --from=build --chown=nonroot:nonroot /out/server /app/server
USER nonroot:nonroot
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD ["/app/server", "-healthcheck"]
ENTRYPOINT ["/app/server"]
```
- Pin tag/digest; **jangan** `FROM ...:latest` atau tanpa tag (kecuali `FROM scratch`).
- Pisahkan tahap `build` dan `runtime`; yang masuk produksi hanya artifact + runtime minimal.
- `COPY go.mod go.sum ./` sebelum `COPY . .` agar cache dependensi tidak batal karena perubahan kode.
- Rahasia saat build memakai build secret, **bukan** `ARG TOKEN=...` / `ENV PASSWORD=...`:
  ```dockerfile
  RUN --mount=type=secret,id=npm_token \
      npm ci --omit=dev && npm cache clean --force
  ```
- `USER` non-root wajib; `HEALTHCHECK` mengorientasikan orchestrator dan runtime.

Detail: `references/container-hardening.md`.

### 3. Lengkapi `.dockerignore` & komposisi layanan
```
.git
.github
node_modules
dist
build
coverage
.env
.env.*
*.pem
```
- Tanpa `.dockerignore`, `COPY . .` membawa `.git`, `.env`, dan kredensial lokal ke konteks build.
- Di compose/Kubernetes: `cap_drop: ALL`, `read_only: true` bila memungkinkan, `security_opt: [no-new-privileges:true]`, resource limit, dan gunakan `secrets:` / `Secret` mount (bukan env literal).

### 4. Bangun pipeline CI/CD yang aman
```yaml
permissions:
  contents: read

jobs:
  verify:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@<sha> # pin SHA commit
      - uses: aquasecurity/trivy-action@<sha>
        with:
          scan-type: fs
          severity: CRITICAL,HIGH
          exit-code: "1"
      - run: sh .opencode/scripts/check-all.sh
```
- Jalankan `pull_request` untuk kode tak terpercaya; `pull_request_target` hanya boleh bila **tidak** checkout/menjalankan kode PR (atau dibatasi `ref: ${{ github.event.pull_request.base.sha }}` + guard `if:` ketat).
- Pin action ke SHA, gunakan `permissions` minimal, proteksi branch `main` + required checks, dan pisahkan job `deploy-production` dengan environment approval.
- Build sekali, promosikan artifact yang sama ke staging → produksi; tag `img@sha256:<digest>` atau `img:<git-sha>`.

Detail: `references/ci-cd-pipeline.md`.

### 5. Scan, deploy, dan siapkan rollback
- Scan image & dependensi dengan `trivy image` / `docker scout cves` sebelum push; gagalkan pipeline pada CVE `CRITICAL`/`HIGH` yang belum dikecualikan dengan justifikasi.
- Deploy bertahap (canary/rolling) + `HEALTHCHECK`/readiness probe + smoke test; simpan digest rilis sebelumnya agar rollback satu perintah.
- Catat perubahan env/secret yang dibutuhkan di runbook sebelum rilis (lihat `observability-standards`).

Detail: `references/supply-chain-and-rollback.md`.

### 6. Verifikasi & laporkan
```sh
sh .opencode/skills/devops-standards/scripts/check-devops.sh Dockerfile .github/workflows/
docker build --pull -t app:local . && trivy image --severity CRITICAL,HIGH app:local
```
Laporkan hasil scan, digest artifact yang dirilis, approval deploy, dan langkah rollback.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Base image aplikasi | Versi minor/digest pinned + `distroless`/`alpine`, bukan `:latest` |
| Dependensi build | Multi-stage + lockfile + `npm ci` / `go mod download` |
| Rahasia saat build | `RUN --mount=type=secret,id=...` (BuildKit) |
| Rahasia saat runtime | Secret manager / `secrets.*`, bukan `ENV` literal |
| Permission GitHub Actions | `permissions: contents: read` + pin `uses: ...@<sha>` |
| Trigger PR eksternal | `pull_request` (hindari `pull_request_target` pada kode PR) |
| Scan kerentanan | `trivy` / `docker scout` dengan gerbang `CRITICAL,HIGH` |
| Identitas image rilis | `<git-sha>` atau `@sha256:<digest>` (immutable) |
| Rollback | Redeploy digest rilis sebelumnya, bukan rebuild |
| Akses container | `USER` non-root, `cap_drop: ALL`, tanpa `--privileged` |

## Larangan Keras

- `FROM ...:latest`, image tanpa tag (selain `scratch`), atau action `@v*` tanpa pin SHA di produksi.
- `USER root` / `USER 0`, `chmod 777`, `--privileged`, `cap_add: ALL`, atau `security_opt: [apparmor=unconfined]`.
- Rahasia di `ENV`/`ARG` dengan nilai literal, `.env` ter-commit, `ADD https://...`, atau `curl ... | sh` / `wget ... | bash`.
- `pull_request_target` yang checkout dan mengeksekusi kode dari PR; `write-all` permission; deploy produksi tanpa approval/branch protection.
- Memakai `:latest` saat deploy atau melakukan rebuild saat rollback (artifact harus immutable).
- Melewati pemindaian CVE, `HEALTHCHECK`/probe, atau required check CI; mengabaikan cleanup cache package manager.
- Menjalankan `COPY . .` tanpa `.dockerignore` (membocorkan `.git`, `.env`, kunci lokal ke konteks build).

## Referensi

- `references/container-hardening.md` — base image pinned, multi-stage, layer caching, non-root, `.dockerignore`, build secret.
- `references/ci-cd-pipeline.md` — pipeline hermetik, pin SHA, permission minimal, `pull_request_target` aman, proteksi branch.
- `references/supply-chain-and-rollback.md` — pemindaian CVE, artifact immutable, strategi deploy & rollback.
- `scripts/check-devops.sh` — pengecekan statis read-only (butuh `python3`).
