# Konvensi Proyek

Repo ini menyediakan **19 skill standar** dan **7 agent** untuk OpenCode V2. Muat skill relevan dengan `skill` tool sebelum menulis/mereview kode; jangan mengandalkan ringkasan dari ingatan.

## Skill Standar

| ID | Fokus | Checker |
| --- | --- | --- |
| `git-standards` | Branch, Conventional Commits, operasi git aman | `scripts/check-staged.sh` |
| `html-standards` | HTML5 semantik & WCAG 2.2 AA | `scripts/check-html.sh` |
| `css-standards` | Token, `@layer`, layout, aksesibilitas, performa | `scripts/check-css.sh` |
| `tailwind-standards` | Utility-first, `@theme`, kelas statis, varian | `scripts/check-tailwind.sh` |
| `javascript-standards` | ESM, async/await, keamanan DOM, cleanup | `scripts/check-javascript.sh` |
| `typescript-standards` | Strict, `unknown`/narrowing, validasi runtime | `scripts/check-typescript.sh` |
| `react-standards` | Komposisi, hooks, effect, a11y, tes | `scripts/check-react.sh` |
| `react-typescript-standards` | Props/event/ref/state/Context/form bertipe | `scripts/check-react-ts.sh` |
| `nodejs-standards` | ESM, timeout, graceful shutdown, `node:test` | `scripts/check-nodejs.sh` |
| `bun-standards` | `Bun.serve`, `bun:sqlite`, `Bun.spawn`, `bun:test` | `scripts/check-bun.sh` |
| `golang-standards` | Go 1.27+, `%w`/context/concurrency, HTTP/keamanan | `scripts/check-golang.sh` |
| `database-standards` | Query berparameter, transaksi, migrasi aman, index & tuning | `scripts/check-database.sh` |
| `devops-standards` | Docker multi-stage/non-root, CI/CD aman, artefak & rollback | `scripts/check-devops.sh` |
| `appsec-standards` | Threat modeling, rahasia/rotasi, kriptografi, input & supply chain | `scripts/check-appsec.sh` |
| `testing-standards` | Piramida tes, kontrak, determinisme, isolasi & quality gate | `scripts/check-testing.sh` |
| `api-design-standards` | OpenAPI/gRPC, versioning, format error & kompatibilitas | `scripts/check-api-design.sh` |
| `observability-standards` | Log terstruktur, metrik, tracing, SLI/SLO & alerting | `scripts/check-observability.sh` |
| `i18n-design-system-standards` | Katalog terjemahan, locale/RTL, token & aksesibilitas | `scripts/check-i18n-design-system.sh` |
| `engineering-principles-standards` | KISS, YAGNI, DRY/SSOT, stdlib-first, reuse, fail-fast | `scripts/check-engineering-principles.sh` |

Semua checker berada di `.opencode/skills/<id>/scripts/` dan **read-only** (butuh `python3`).

## Agent & Alur Kerja

```
planner ──(diskusi + APPROVAL human)──> .opencode/specs/<slug>.md
                                              │
                                    [MAYOR: baca spek APPROVED]
                                              ▼
                                        orchestrator ◄──► builder ──► reviewer
                                              │
                           [MINOR: delegasi langsung ke frontend/backend/fullstack
                            + 1× audit reviewer]
```

- `planner`: wajib diskusi & mendapat approval eksplisit developer sebelum spesifikasi final; menyimpan spek ke `.opencode/specs/`.
- `orchestrator`: mengklasifikasikan **MAYOR** (wajib baca spek `Status: APPROVED`) vs **MINOR** (delegasi langsung), mengontrol loop `builder ↔ reviewer` hingga `APPROVE`/batas iterasi/eskalasi.
- `builder`: mengoordinasikan `frontend`, `backend`, `fullstack`, integrasi kontrak, dan verifikasi awal.
- `frontend` / `backend` / `fullstack`: spesialis implementasi sesuai bidang.
- `reviewer`: audit read-only, menghasilkan verdict + temuan `[BLOCKER|MAJOR|MINOR|NIT] path:baris`.

## Aturan Keras Lintas Proyek

- Rahasia tidak pernah masuk ke kode, log, pesan commit, atau respons; bila terekspos → **rotasi dulu** (`git-standards/references/safety-recovery.md`).
- Tidak ada operasi git destruktif tanpa konfirmasi eksplisit; dilarang `git commit --no-verify`.
- Tidak ada jalan pintas verifikasi: `@ts-ignore`, `@ts-nocheck`, `any`, `catch {}` kosong, `// eslint-disable` tanpa alasan, atau menonaktifkan tes.
- Commit memakai Conventional Commits; commit hanya bila diminta pengguna.

## Verifikasi Otomatis

```sh
sh .opencode/scripts/test-checkers.sh   # uji semua 19 checker + hook dengan fixture good/bad
sh .opencode/scripts/check-all.sh       # jalankan checker + lint/test pada file proyek
```
Hook pre-commit (opsional): `git config core.hooksPath .githooks`.
