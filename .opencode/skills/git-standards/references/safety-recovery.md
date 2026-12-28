# Keamanan, Operasi Berisiko & Pemulihan

## Operasi Berisiko (wajib konfirmasi eksplisit)

| Perintah | Risiko | Alternatif lebih aman |
| --- | --- | --- |
| `git reset --hard` | Menghapus perubahan working tree & staged tanpa bisa dibatalkan | `git restore <file>` per file, atau `git stash push` |
| `git clean -fd` | Menghapus file/folder untracked permanen | `git clean -nd` (preview) lalu hapus manual yang disetujui |
| `git checkout -- .` / `git restore .` | Menimpa seluruh perubahan working tree | `git restore -- <file>` per file |
| `git push --force` | Menimpa riwayat remote, dapat menghapus kerja rekan tim | `git push --force-with-lease`, setelah konfirmasi |
| `git rebase` pada branch publik | Menulis ulang SHA yang dipakai orang lain | Buat branch baru atau minta koordinasi tim |
| `git commit --amend` pada commit ter-push | Menulis ulang SHA remote | Commit baru untuk koreksi |
| `git branch -D` / `git tag -d` | Menghapus referensi | `git branch -d` (hapus hanya jika sudah merge) |
| `git commit --no-verify` | Melewati hook keamanan/pengujian | Perbaiki penyebab gagalnya hook |

Sebelum meminta konfirmasi, jelaskan **perintah persis**, **file/branch yang terdampak**, dan **cara memulihkannya**.

## Menjaga Kerjaan Pengguna

- Anggap perubahan uncommitted sebagai milik pengguna: jangan `stash`, `checkout`, `reset`, atau `clean` tanpa izin.
- Bila perlu berpindah branch dengan perubahan yang menghalangi, tanyakan apakah boleh `git stash push -u`, lalu sampaikan cara mengembalikannya (`git stash pop`).
- Setelah operasi apa pun, verifikasi `git status --short --branch` dan laporkan bila ada perubahan yang tidak Anda buat.

## Rahasia & File Sensitif

**Pencegahan:**
- Gunakan `.gitignore` untuk `.env`, `.env.*`, `*.pem`, `*.key`, kredensial, `node_modules/`, `dist/`, `build/`, cache, dan file OS/editor.
- Gunakan variabel lingkungan atau secret manager; jangan menaruh nilai asli di kode, fixture, atau pesan commit.
- Jalankan `sh .opencode/skills/git-standards/scripts/check-staged.sh` sebelum commit.

**Bila rahasia terlanjur ter-commit:**
1. **Rotasi/cabut kredensial segera** — ini prioritas utama; rewrite riwayat tidak cukup karena token sudah terekspos.
2. Tentukan apakah commit baru saja dibuat lokal (`git commit --amend` / `git reset --soft HEAD~1` setelah konfirmasi) atau sudah ter-push.
3. Untuk riwayat yang sudah ter-push, koordinasikan dengan tim lalu gunakan `git filter-repo` atau BFG, diikuti force-push yang disepakati; perhatikan fork dan cache CI.
4. Perbarui `.gitignore` dan tambahkan pemeriksaan otomatis (pre-commit/CI).

## Pemulihan Umum

```sh
git reflog                          # temukan SHA sebelum operasi yang salah
git switch -c recovery <sha>        # amankan riwayat ke branch baru
git fsck --lost-found               # objek yang tidak terjangkau (dangling commit)
```

- Commit yang sudah dibuat hampir selalu dapat dipulihkan lewat `reflog` (biasanya dipertahankan ~90 hari); perubahan **uncommitted** yang di-`reset --hard` umumnya tidak dapat dipulihkan.
- Detached HEAD: buat branch dari posisi saat ini (`git switch -c nama-branch`) sebelum berpindah, agar commit tidak hilang.
- `non-fast-forward` saat push: `git fetch origin` → bandingkan `git log --oneline --graph --decorate HEAD origin/<branch>` → integrasikan (rebase/merge), jangan langsung force.
- Index terkunci (`.git/index.lock`): pastikan tidak ada proses git lain berjalan sebelum menghapusnya; tanyakan jika ragu.

## Konfigurasi yang Disarankan (hanya bila diminta)

```sh
git config --local pull.rebase true
git config --local init.defaultBranch main
```
Jangan mengubah `user.name`, `user.email`, atau konfigurasi global pengguna tanpa persetujuan. Setel GPG signing (`commit.gpgsign true`) hanya bila pengguna menginginkannya dan kunci sudah tersedia.
