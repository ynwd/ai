---
name: git-standards
description: Standar kerja git untuk repo ini — inspeksi state sebelum mengubah working tree, penamaan branch, Conventional Commits, pengecekan pra-commit, workflow PR, dan penanganan operasi berisiko. Gunakan setiap kali menulis commit, membuat/mengganti branch, rebase, merge, push, atau menyiapkan pull request.
---

# Git Standards & Best Practices

Tujuan: menjaga riwayat yang bersih, atomik, dan dapat ditelusuri, serta mencegah kerusakan kerjaan pengguna.

## Prinsip Inti

1. **Inspeksi dulu, ubah kemudian.** Sebelum apa pun yang mengubah working tree atau riwayat, jalankan:
   ```sh
   git status --short --branch
   git diff --stat && git diff --cached --stat
   git log --oneline -10
   ```
2. **Satu commit = satu perubahan logis.** Pisahkan perubahan fitur, perbaikan, refactor, dan formatting ke commit berbeda. Jangan mencampur perubahan yang tidak terkait.
3. **Conventional Commits** untuk semua pesan commit dan judul PR. Detail: `references/commit-conventions.md`.
4. **Jangan langsung commit ke `main`/`master`** kecuali pengguna meminta eksplisit. Buat branch kerja terlebih dahulu.
5. **Tidak ada operasi destruktif tanpa persetujuan eksplisit.** `reset --hard`, `clean -fd`, `push --force`, `rebase` pada branch publik, `checkout -- <file>`, dan `commit --amend` pada commit yang sudah di-push **wajib** dikonfirmasi ke pengguna, beserta risikonya. Detail: `references/safety-recovery.md`.
6. **Jangan pernah membuang atau menimpa perubahan pengguna.** Perubahan yang belum di-commit adalah milik pengguna; simpan/stash atau tanyakan sebelum menyentuhnya.
7. **Jangan commit rahasia atau artefak.** Periksa staged diff terhadap kunci API, token, kata sandi, `.env`, kredensial, `node_modules/`, hasil build, dan file besar.

## Workflow Standar

### 1. Pahami konteks
```sh
git status --short --branch
git branch -vv
git remote -v
```
Catat branch aktif, apakah ada perubahan yang belum di-commit, dan apakah branch sudah punya upstream.

### 2. Siapkan branch kerja
```sh
git switch -c feat/nama-singkat   # dari main yang sudah terbaru
```
Aturan penamaan dan strategi branch: `references/branch-workflow.md`.

### 3. Verifikasi sebelum stage
Jalankan pengecekan yang tersedia di repo (lint, typecheck, test, build) dan laporkan hasilnya bila gagal. Jangan melewati pemeriksaan dengan `--no-verify`.

### 4. Stage secara eksplisit
```sh
git add path/ke/file tertentu
git diff --cached          # baca diff yang akan di-commit
```
Hindari `git add -A` / `git add .` tanpa memeriksa `git status` dan staged diff terlebih dahulu.

### 5. Pengecekan pra-commit (read-only)
```sh
sh .opencode/skills/git-standards/scripts/check-staged.sh
```
Skrip ini memeriksa pola rahasia, file besar, dan (opsional) format pesan commit: `sh .../check-staged.sh path/ke/COMMIT_EDITMSG`. Perbaiki temuan sebelum melanjutkan.

### 6. Commit
```sh
git commit -m "feat(scope): deskripsi singkat"
```
- Baris pertama (`subject`): maksimal ~72 karakter, huruf kecil di awal, imperatif present tense (`add`, `fix`, `refactor`), tanpa titik di akhir.
- Gunakan `body` untuk *why*, bukan *what* (diff sudah menjelaskan *what*).
- Tambahkan `BREAKING CHANGE:` di footer bila ada perubahan yang memutus kompatibilitas.

### 7. Verifikasi hasil
```sh
git status --short --branch
git show --stat --oneline HEAD
```

### 8. Sinkronisasi & PR
```sh
git fetch origin
git rebase origin/main      # hanya untuk branch lokal yang belum di-push / disepakati
git push -u origin <branch>
```
Buat PR dengan judul Conventional Commits, deskripsi perubahan + cara pengujian, dan checklist review. Detail: `references/branch-workflow.md`.

## Keputusan Cepat

| Situasi | Aksi |
| --- | --- |
| Ada perubahan tak terduga di working tree | Berhenti, laporkan ke pengguna, jangan timpa |
| Branch `main` memiliki commit lokal | Tanyakan tujuan sebelum memindahkan/menggabungkannya |
| Push ditolak (non-fast-forward) | `git fetch` lalu inspeksi; **jangan** langsung `--force` |
| Konflik saat rebase/merge | Selesaikan manual per file, pahami kedua sisi, jangan pilih `--ours`/`--theirs` buta |
| Perlu membatalkan perubahan | Tanyakan mode yang diinginkan: `restore` (belum stage) vs `reset` (sudah stage); hindari `--hard` |
| Kunci/token terlanjur ter-commit | **Rotasi kredensial dulu**, lalu minta persetujuan untuk rewrite riwayat |
| Commit terakhir salah ketik | `git commit --amend` **hanya** jika belum di-push |
| Ingin menggabungkan beberapa commit | `git rebase -i` **hanya** pada commit lokal yang belum di-push |

## Larangan Keras

- `git commit --no-verify`, `git push --force` / `--force-with-lease` tanpa konfirmasi eksplisit.
- `git reset --hard`, `git clean -fd`, `git checkout -- .` tanpa konfirmasi eksplisit.
- `git add .` atau `git commit -am` sebelum memeriksa seluruh perubahan.
- `git commit --amend` / `rebase` pada commit yang sudah di-push ke branch bersama.
- Menulis rahasia, token, atau data sensitif ke diff maupun pesan commit.
- Menyetel `user.name`/`user.email` global atau mengubah konfigurasi git pengguna tanpa diminta.
- Menghapus branch, tag, atau remote tanpa persetujuan.

## Format Laporan ke Pengguna

Setelah operasi git, ringkas secara singkat:
- Branch aktif dan perubahan yang dilakukan (commit SHA pendek + subject).
- Status working tree (`clean` / ada file belum di-commit).
- Hasil verifikasi (test/lint/build) dan hal yang masih perlu persetujuan (mis. push, rebase, merge).

## Referensi

- `references/commit-conventions.md` — spesifikasi Conventional Commits, tipe, contoh, dan pemetaan SemVer.
- `references/branch-workflow.md` — penamaan branch, sinkronisasi, konflik, PR, dan tagging.
- `references/safety-recovery.md` — operasi berisiko, alternatif aman, pemulihan dengan reflog, dan penanganan kebocoran rahasia.
- `scripts/check-staged.sh` — pengecekan pra-commit read-only.
