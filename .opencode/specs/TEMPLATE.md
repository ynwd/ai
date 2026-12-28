# Spesifikasi: <Judul>

Status: DRAFT
Dibuat: <YYYY-MM-DD>
Disetujui oleh (developer): <nama / tanggal approval, diisi hanya bila APPROVED>
Berkas acuan orchestrator: <path ini bila APPROVED>

## 1. Konteks, Tujuan & Non-Goal

- **Masalah / kebutuhan**:
- **Tujuan**:
- **Non-goal** (yang sengaja tidak dikerjakan):

## 2. Asumsi & Keputusan Developer

| Keputusan | Opsi yang Dipertimbangkan | Pilihan & Alasan |
| --- | --- | --- |
| | | |

> Isi hanya setelah didiskusikan dengan developer. Tidak boleh diisi dengan asumsi satu pihak.

## 3. Kontrak End-to-End

- **Endpoint / method / path**:
- **Request & response DTO** (nama field, tipe, wajib/opsional):
- **Status code & format error**:
- **Sumber kebenaran tipe & validasi runtime** (Zod / OpenAPI / struct / generator):
- **Autentikasi, otorisasi, CORS/CSRF**:
- **Konfigurasi/env baru** (nama saja, tanpa nilai):
- **Serialisasi batas Server ↔ Client** (bila RSC):

## 4. Perilaku Fungsional & Kasus Tepi

- **Alur utama**:
- **Aturan bisnis**:
- **State UI**: `loading` / `empty` / `error` / `success`, retry, pembatalan:
- **Kasus tepi & batas input**:

## 5. UI/UX, Aksesibilitas & Responsivitas

- Semantik HTML, label/form, fokus `:focus-visible`, urutan tab:
- Kontras, `motion-reduce`, target sentuh, reflow 320 px / zoom 200%:
- Breakpoint / container query / tema:

## 6. Keamanan, Privasi & Observabilitas

- Validasi semua batas input; sanitasi/escape; query parameterized; without shell dinamis:
- Rahasia & logging (tanpa PII/token/stack):
- Event/metrik/health check yang diperlukan:

## 7. Non-Fungsional

- Timeout, retry/backoff, pembatalan (`AbortSignal` / `context.Context`):
- Konkurensi, batas body/header, pool, graceful shutdown:
- Target performa/ukuran bundle bila relevan:

## 8. Cakupan Perubahan & Batas File

- **Boleh diubah**:
- **Dilarang disentuh**:
- Perkiraan pemetaan agent: `frontend` / `backend` / `fullstack` / `builder`:

## 9. Skill Standar & Checker yang Berlaku

- Skill wajib dimuat (`skill` tool):
- Skrip `check-*.sh` yang harus lolos (0 error):

## 10. Kriteria Penerimaan & Definition of Done

- [ ] Perilaku sesuai bagian 3 & 4 (kontrak & kasus tepi)
- [ ] Aksesibilitas & keamanan sesuai bagian 5 & 6
- [ ] Semua `check-*.sh` relevan lolos tanpa error
- [ ] Lint / typecheck / vet / test / build sesuai stack lolos
- [ ] `reviewer` mengeluarkan verdict `APPROVE` dengan bukti verifikasi aktual
- [ ] Working tree bersih dari file tak terduga & rahasia

## 11. Parameter Orkestrasi

- `maxIterations`: 3 (atau nilai disetujui developer)
- Stop conditions: `APPROVE`, `NEEDS_CLARIFICATION`, batas iterasi, atau tidak ada progres
- Klasifikasi: **MAYOR** (wajib spek `APPROVED` ini)

## 12. Risiko, Ketergantungan & Rollback

- Risiko yang diterima developer:
- Ketergantungan eksternal / migrasi:
- Rencana rollback:

## 13. Catatan Approval Developer

- Ringkasan yang disampaikan:
- Konfirmasi eksplisit developer (kutipan / tanggal):
- Status akhir: `DRAFT` | `AWAITING_APPROVAL` | `APPROVED` | `REJECTED`
