# Pipeline CI/CD Hermetik & Aman

## Prinsip Pipeline

Pipeline yang baik menghasilkan artifact yang sama untuk input yang sama, dijalankan pada environment yang bersih, dan tidak memberi izin lebih dari yang dibutuhkan.

1. **Hermetik:** tidak bergantung pada tool yang terinstansiap di runner host; pin runtime/toolchain dan lockfile.
2. **Deterministik:** `npm ci`, `go mod download`, `bun install --frozen-lockfile`; hindari `npm install` yang dapat mengubah lockfile.
3. **Least privilege:** deklarasikan `permissions` eksplisit di level workflow/job, gunakan `GITHUB_TOKEN` dengan scope minimum.
4. **Pemisahan kepercayaan:** kode dari fork/PR tidak pernah dijalankan dengan secret produksi.

```yaml
name: CI
on:
  push:
    branches: [main]
  pull_request:

permissions:
  contents: read

jobs:
  verify:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683 # v4.2.2
      - uses: actions/setup-go@3041bf56c941b39c61721a86cd11f3bb1338122a # v5.2.0
        with:
          go-version-file: go.mod
      - run: go test -race ./...
      - run: sh .opencode/scripts/check-all.sh
```

## Pin Action ke SHA

Tag `@v4` dapat dipindahkan oleh pemilik action; pin ke SHA commit penuh dan sertakan komentar versi agar mudah dibaca:

```yaml
- uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683 # v4.2.2
```

- Perbarui SHA secara terjadwal dengan Dependabot (`package-ecosystem: github-actions`) setelah meninjau changelog.
- Hindari `runs-on: ubuntu-latest`; pilih label versi tetap (`ubuntu-24.04`) agar perilaku runner stabil.
- Pin image container pada job (`container: golang:1.27-alpine@sha256:...`) bila pipeline membutuhkan tool khusus.

## Menangani `pull_request_target` dengan Aman

`pull_request_target` berjalan dalam konteks base repo dan **mempunyai akses secret**, sehingga checkout dan eksekusi kode PR adalah risiko eskalasi privilege (Pwn Request).

- **Default:** gunakan `pull_request` untuk test/lint kode PR.
- Bila wajib memakai `pull_request_target` (mis. label/comment bot), jangan checkout `github.event.pull_request.head.sha` dan jangan menjalankan script dari PR:
  ```yaml
  on: pull_request_target
  permissions:
    pull-requests: write
    contents: read
  jobs:
    label:
      if: github.event.pull_request.head.repo.full_name == github.repository
      runs-on: ubuntu-24.04
      steps:
        - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683 # v4.2.2
          with:
            ref: ${{ github.event.pull_request.base.sha }}   # kode base, bukan kode PR
            persist-credentials: false
        - run: python3 scripts/label.py
  ```
- Batasi `if:` pada cabang/aktor tepercaya, set `persist-credentials: false`, dan jangan pernah mengekspos secret ke job yang menyentuh kode PR.

## Proteksi Branch & Approval Deploy

- Branch `main`: wajib PR, required status check (test, lint, checker standar, CVE scan), dan minimal 1 review; aktifkan *require linear history* / *dismiss stale reviews*.
- Pisahkan environment `staging` dan `production` dengan **required reviewers** dan branch restriction `main`.
- Gunakan OIDC (`permissions: id-token: write`) untuk autentikasi ke cloud/registry, bukan `AWS_ACCESS_KEY_ID` statis di repository secret bila memungkinkan.
- Audit log akses secret dan rotasi kredensial secara berkala; simpan bukti approval bersama artifact rilis.

```yaml
  deploy-production:
    needs: [verify, build]
    if: github.ref == 'refs/heads/main' && github.event_name == 'push'
    environment:
      name: production
      url: https://app.example.com
    runs-on: ubuntu-24.04
    steps:
      - name: Deploy digest yang sudah diverifikasi
        run: kubectl set image deployment/app app="registry.example.com/app@${{ needs.build.outputs.digest }}"
```

## Cache & Determinisme

- Cache dependensi berdasarkan hash lockfile (`actions/cache` dengan `key: ${{ runner.os }}-deps-${{ hashFiles('**/go.sum') }}`), **bukan** cache seluruh `node_modules` antar cabang tak terpercaya.
- Hindari `continue-on-error: true` pada test/scan keamanan; bila ada pengecualian, catat alasan dan tanggal kedaluwarsa.
- Pastikan `GITHUB_TOKEN` tidak diberi `write-all`; gunakan `permissions: {}` di job yang tidak membutuhkan token sama sekali.
