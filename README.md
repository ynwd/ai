# ai — OpenCode Standards & Agents

Kumpulan **19 skill standar** dan **7 agent** untuk membangun perangkat lunak yang konsisten, aman, aksesibel, dan dapat diverifikasi dengan OpenCode V2.

## Struktur

```
AGENTS.md                      # entrypoint skill & agent lintas provider
CLAUDE.md                      # import @AGENTS.md untuk Claude Code
opencode.jsonc                 # konfigurasi proyek (instructions, permission pengaman)
.gitignore                     # rahasia, dependensi, artefak build
.githooks/pre-commit           # menjalankan checker pada file staged
.github/workflows/ci.yml       # verifikasi otomatis di CI
.opencode/
├── PROJECT_CONVENTIONS.md     # ringkasan konvensi (dimuat otomatis)
├── specs/
│   ├── TEMPLATE.md            # template spesifikasi planner
│   └── README.md              # aturan status & handoff
├── scripts/
│   ├── check-all.sh           # jalankan checker + lint/test proyek
│   └── test-checkers.sh       # uji regresi 19 checker + hook
├── skills/<id>/               # 19 skill (SKILL.md + references/ + scripts/)
└── agents/<id>.md             # 7 agent
```

## Skill (19)

| Kelompok | Skill |
| --- | --- |
| Prinsip & Git | `engineering-principles-standards`, `git-standards` |
| Fondasi web | `html-standards`, `css-standards`, `tailwind-standards` |
| Bahasa & UI | `javascript-standards`, `typescript-standards`, `react-standards`, `react-typescript-standards`, `i18n-design-system-standards` |
| Runtime backend | `nodejs-standards`, `bun-standards`, `golang-standards` (baseline Go 1.27) |
| Data & kontrak | `database-standards`, `api-design-standards` |
| Keamanan & kualitas | `appsec-standards`, `testing-standards` |
| Operasional | `devops-standards`, `observability-standards` |

Setiap skill memuat aturan praktis, referensi mendalam, dan skrip pengecekan statis read-only (`python3`, tanpa dependensi tambahan).

## Agent (7)

| Agent | Peran |
| --- | --- |
| `planner` | Diskusi kebutuhan dengan developer, menyusun spesifikasi, **wajib approval human** sebelum `APPROVED` |
| `orchestrator` | Klasifikasi MAYOR (baca spek `APPROVED` dari planner) vs MINOR (delegasi langsung); mengontrol loop `builder ↔ reviewer` |
| `builder` | Mengintegrasikan `frontend`, `backend`, `fullstack`, kontrak end-to-end, dan verifikasi awal |
| `frontend` | UI/HTML/CSS/Tailwind/React+TS, aksesibilitas & performa browser |
| `backend` | API/runtime Node.js/Bun/Go, database, keamanan server, observabilitas |
| `fullstack` | Fitur lintas lapisan & konsistensi kontrak API |
| `reviewer` | Audit read-only: kontrak, seluruh skill, keamanan, aksesibilitas, bukti verifikasi |

Alur: **planner (approval) → orchestrator → [MAYOR: loop builder ↔ reviewer | MINOR: agent terkait → reviewer] → APPROVE**.

## Pemakaian Cepat

- **Provider lain** (Copilot, Codex, Kilo, Freebuff, Antigravity, Claude): baca `AGENTS.md` — berisi protokol untuk memuat skill (`.opencode/skills/<id>/SKILL.md`), peran agent (`.opencode/agents/<id>.md`), dan checker tanpa tool khusus OpenCode. Claude Code otomatis mengikuti lewat `CLAUDE.md` (`@AGENTS.md`).
- **OpenCode**: pilih agent di sesi (`planner` untuk fitur baru, `orchestrator` untuk eksekusi, `reviewer` untuk audit), atau delegasikan lewat `subagent` tool.
- Muat skill dengan `skill` tool / `@skill-id` sebelum mengerjakan bidang terkait.
- Simpan spesifikasi yang telah disetujui ke `.opencode/specs/<slug>.md` memakai `TEMPLATE.md` (`Status: APPROVED`).

## Verifikasi

```sh
sh .opencode/scripts/test-checkers.sh       # uji 19 checker + pre-commit hook (good/bad)
sh .opencode/scripts/check-all.sh           # checker + pemeriksaan sesuai stack yang ada

# Aktifkan hook pre-commit (opsional):
git config core.hooksPath .githooks
```
