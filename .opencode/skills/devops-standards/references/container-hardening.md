# Container Hardening & Multi-Stage Build

## Memilih Base Image yang Kecil & Deterministik

- Hindari `:latest` dan tag tanpa versi: dua build pada waktu berbeda bisa menghasilkan image berbeda untuk kode yang sama.
- Pin ke versi minor (`node:22-alpine`) atau, untuk produksi ketat, ke digest (`node:22-alpine@sha256:<64-hex>`). Verifikasi digest dari registry resmi dan perbarui secara terjadwal lewat Dependabot/Renovate.
- Bandingkan ukuran: `node:22` (~1 GB) vs `node:22-alpine` (~130 MB) vs `distroless` (~20 MB). Lebih sedikit paket = lebih sedikit CVE dan permukaan serangan.
- `FROM scratch` diperbolehkan untuk binary statis (Go/CGO_ENABLED=0, Rust musl) yang membawa sertifikat CA sendiri.

```dockerfile
# BAD: tidak deterministik, root, dan tidak ada healthcheck
FROM node:latest
WORKDIR /app
COPY . .
RUN npm install
CMD ["node", "server.js"]

# GOOD: pinned, multi-stage, non-root, healthcheck
FROM node:22-alpine@sha256:<digest> AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev

FROM node:22-alpine@sha256:<digest> AS runtime
WORKDIR /app
ENV NODE_ENV=production
COPY --from=deps --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node package.json server.js ./
USER node:node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:3000/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["node", "server.js"]
```

## Urutan Instruksi & Cache Layer

Docker membangun layer secara berurutan; begitu satu layer berubah, seluruh layer setelahnya ikut dibangun ulang.

1. `FROM` pinned → `WORKDIR` → variabel yang jarang berubah.
2. `COPY` lockfile/manifest (`package*.json`, `go.mod go.sum`, `requirements.txt`, `Cargo.toml`) lalu install dependensi.
3. Baru `COPY` kode sumber, lalu build/test/compile.
4. Tahap final menyalin **hanya** artifact yang dibutuhkan (`COPY --from=build`).

- Pakai `npm ci` (bukan `npm install`), `pip install --require-hashes -r requirements.txt`, atau `go mod download` agar resolusi konsisten dengan lockfile.
- Bersihkan cache package manager di layer yang sama:
  ```dockerfile
  RUN apt-get update \
      && apt-get install -y --no-install-recommends ca-certificates \
      && rm -rf /var/lib/apt/lists/*
  ```
- `RUN` panjang dengan `&&` menghindari layer perantara yang membawa file sementara.

## `.dockerignore` Wajib

Tanpa `.dockerignore`, `COPY . .` mengirim seluruh direktori kerja sebagai build context (bisa memuat `.git`, `.env`, kunci SSH, `node_modules` host, dan artefak lama):

```
.git
.gitignore
.github
.opencode
node_modules
vendor
dist
build
coverage
.env
.env.*
*.pem
*.key
Dockerfile*
docker-compose*.yml
README.md
```

Pastikan file yang dibutuhkan runtime (mis. `package.json`, `server.js`) **tidak** terkena pola ignore.

## Rahasia saat Build & Runtime

- BuildKit build secret tidak meninggalkan nilai di layer maupun history:
  ```sh
  printf '%s' "$NPM_TOKEN" | docker build --secret id=npm_token -t app:sha .
  ```
  ```dockerfile
  RUN --mount=type=secret,id=npm_token \
      NPM_TOKEN="$(cat /run/secrets/npm_token)" npm ci --omit=dev
  ```
- **Jangan** `ARG NPM_TOKEN=...`, `ENV API_KEY=...`, atau `COPY .env /app/.env`: `ARG`/`ENV` terlihat di `docker history` dan image dapat dibaca siapa pun yang punya akses pull.
- Runtime: gunakan `secrets:` di compose atau Kubernetes `Secret` yang di-mount sebagai file, lalu rotasi bila terekspos (lihat `git-standards/references/safety-recovery.md`).
- Jangan mengunduh skrip eksekusi langsung (`curl ... | sh`); unduh, verifikasi checksum/tanda tangan, baru jalankan dari file lokal sementara yang dihapus di layer yang sama.

## Least Privilege & Probe

- Selalu akhiri runtime stage dengan `USER` non-root (`USER node`, `USER nonroot:nonroot`, atau UID numerik tetap seperti `USER 10001:10001` untuk kompatibilitas Kubernetes `runAsNonRoot`).
- Beri kepemilikan file dengan `--chown=uid:gid` saat `COPY`, bukan `chmod 777`.
- Di compose/Kubernetes: `cap_drop: [ALL]`, `read_only: true` + `tmpfs` untuk `/tmp`, `security_opt: [no-new-privileges:true]`, serta limit CPU/memori.
- `HEALTHCHECK` di Dockerfile untuk Docker, dan readiness/liveness probe di orchestrator (lihat `observability-standards`).
- Tangani `SIGTERM` di aplikasi agar in-flight request selesai sebelum container dihentikan (lihat `nodejs-standards`).

## Checklist Review Dockerfile

- [ ] Base image pinned (versi/digest) dan bukan `:latest`.
- [ ] Multi-stage: build tools tidak ikut ke image final.
- [ ] Lockfile disalin lebih dulu, install deterministik, cache dibersihkan.
- [ ] `USER` non-root, tanpa `chmod 777` atau `--privileged`.
- [ ] `.dockerignore` ada dan mencakup `.env`/`.git`/kunci.
- [ ] Rahasia lewat build secret/secret manager, bukan `ENV`/`ARG` literal.
- [ ] `HEALTHCHECK` ada dan endpoint health tidak membutuhkan auth/DB yang tidak relevan.
