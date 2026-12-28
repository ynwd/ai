# AGENTS.md

Entrypoint lintas provider untuk repo ini. **Sumber kebenaran bukan file ini** — baca berkas di bawah sebelum bekerja:

- `.opencode/PROJECT_CONVENTIONS.md` — aturan keras, tabel 19 skill & 7 agent, peta checker, alur MAYOR/MINOR, dan verifikasi.
- `.opencode/skills/<id>/SKILL.md` — aturan tiap skill, beserta `references/` dan `scripts/check-*.sh`.
- `.opencode/agents/<id>.md` — peran, peta skill, dan workflow tiap agent.
- `.opencode/specs/` — `TEMPLATE.md` dan aturan status/handoff spesifikasi.

## Pemetaan Tool (untuk provider tanpa tool OpenCode)

| Di file agent / konvensi | OpenCode | Provider lain |
| --- | --- | --- |
| Muat skill | `skill` tool / `@id` | Baca `.opencode/skills/<id>/SKILL.md` + `references/` yang dirujuk |
| Aktifkan peran agent | pilih agent | Baca `.opencode/agents/<id>.md` dan ikuti perannya |
| Delegasi ke agent | `subagent` tool | Task/subagent provider dengan peran tersebut; bila tidak tersedia, jalankan peran secara berurutan |
| Jalankan checker | `sh .opencode/skills/<id>/scripts/check-*.sh <target>` | Perintah yang sama (read-only, butuh `sh` + `python3`) |

Nama tool spesifik OpenCode di dalam file agent dipetakan sesuai tabel ini; aturan dan workflow-nya tetap berlaku. Urutan prioritas: `AGENTS.md` → `.opencode/PROJECT_CONVENTIONS.md` → `SKILL.md` → `references/`.

## Catatan Provider

`AGENTS.md` dikenali otomatis oleh banyak agent (Codex, Copilot, Kilo Code, Antigravity, dll.); bila tidak, arahkan provider ke file ini. **Claude Code:** `CLAUDE.md` memuat `@AGENTS.md`. **OpenCode:** `opencode.jsonc` memuat `instructions` serta `skill`/`subagent` tool.
