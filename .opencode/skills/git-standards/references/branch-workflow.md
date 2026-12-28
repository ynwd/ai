# Branch, Sinkronisasi & Pull Request

## Model

Trunk-based dengan branch berumur pendek:
- `main` adalah cabang stabil dan dapat di-deploy; **tidak** di-commit langsung kecuali ada permintaan eksplisit atau situasi darurat yang disepakati.
- Setiap perubahan dikerjakan di branch topik, lalu digabung ke `main` melalui PR yang direview.

## Penamaan Branch

Format: `<type>/<deskripsi-kebab-case>` (maksimal ~50 karakter setelah slash).

| Contoh | Kegunaan |
| --- | --- |
| `feat/oidc-login` | Fitur baru |
| `fix/pagination-empty-cursor` | Perbaikan bug |
| `refactor/user-repository` | Refactor |
| `docs/local-setup` | Dokumentasi |
| `chore/bump-deps` | Pemeliharaan |
| `hotfix/auth-token-expiry` | Perbaikan mendesak dari `main` |

Hindari nama berisi spasi, karakter khusus, atau nama orang.

## Membuat & Menjaga Branch Tetap Mutakhir

```sh
git switch main
git pull --ff-only origin main
git switch -c feat/oidc-login

# saat main bergerak:
git fetch origin
git rebase origin/main
```

Aturan rebase:
- Rebase branch topik **lokal** ke `main` boleh dilakukan.
- **Jangan** rebase branch yang sudah di-push dan dipakai bersama tanpa persetujuan tim.
- Setelah rebase yang mengubah commit yang sudah di-push, gunakan `git push --force-with-lease` **hanya** dengan konfirmasi eksplisit.

## Menyelesaikan Konflik

1. `git status` untuk melihat file bermasalah.
2. Baca kedua sisi konflik (`<<<<<<<`, `=======`, `>>>>>>>`) dan pahami maksud masing-masing.
3. Edit manual menjadi hasil yang benar; **jangan** memilih `--ours`/`--theirs` secara buta.
4. `git add <file>` lalu `git rebase --continue` (atau `git merge --continue`).
5. Jalankan ulang lint/test sebelum melanjutkan.
6. Ragu? `git rebase --abort` / `git merge --abort` lalu minta arahan (tidak menghapus perubahan yang sudah di-commit).

## Pull Request

**Judul:** sama dengan format Conventional Commits, mis. `feat(auth): add OIDC login flow`.

**Deskripsi (minimal):**
- Ringkasan perubahan dan alasan (`why`).
- Cara pengujian / langkah verifikasi.
- Referensi isu (`Closes #123`).
- Dampak berisiko: migrasi DB, perubahan API/breaking change, fitur di balik flag, rollback plan.

**Checklist sebelum membuka PR:**
- [ ] Branch berbasis `main` terbaru, riwayat linear dan bersih.
- [ ] Setiap commit atomik dan mengikuti Conventional Commits.
- [ ] Tidak ada rahasia, `.env`, artefak build, atau file besar yang tidak sengaja masuk.
- [ ] Lint/typecheck/test/build lolos (atau alasan jelas bila dilewati).
- [ ] Diff sudah dibaca sendiri (`git diff origin/main...HEAD`).
- [ ] Dokumentasi / changelog diperbarui bila perilaku publik berubah.

**Strategi merge (default):** squash merge untuk branch fitur agar `main` tetap ringkas; merge commit dipakai untuk rilis atau bila riwayat branch perlu dipertahankan. Ikuti kebijakan repo bila sudah ditentukan.

## Tag & Rilis

Gunakan annotated tag SemVer dari `main` yang sudah terverifikasi:
```sh
git tag -a v1.2.3 -m "Release v1.2.3"
git push origin v1.2.3
```
Jangan membuat atau mendorong tag tanpa persetujuan; tentukan versi berdasarkan dampak commit (`BREAKING CHANGE` → MAJOR, `feat` → MINOR, `fix` → PATCH).
