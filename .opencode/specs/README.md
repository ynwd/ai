# Spesifikasi yang Disetujui

Direktori ini menyimpan spesifikasi dari agent `planner` yang menjadi **acuan wajib `orchestrator` untuk kerjaan MAYOR**.

## Aturan

- Gunakan `TEMPLATE.md` sebagai format baku; nama file `<slug>.md` (lowercase kebab-case, mis. `fitur-login-oidc.md`).
- Status wajib salah satu: `DRAFT` → `AWAITING_APPROVAL` → `APPROVED` (atau `REJECTED`).
- **Hanya berkas dengan `Status: APPROVED` dan konfirmasi eksplisit developer** yang boleh diproses `orchestrator` untuk kerjaan MAYOR.
- Draf yang belum disetujui tidak boleh dijadikan dasar implementasi; `orchestrator` akan berhenti dan mengarahkan kembali ke `planner`.
- Jangan menyimpan rahasia, token, atau data pribadi di spesifikasi. Variabel lingkungan cukup dituliskan **namanya saja**.

## Handoff

Setelah `APPROVED`, sertakan path berkas ini dalam paket handoff ke `orchestrator` beserta kontrak, kriteria penerimaan, cakupan file, `maxIterations`, dan keputusan/risiko yang diterima developer.
