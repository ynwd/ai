# Conventional Commits

Berdasarkan Conventional Commits 1.0.0. Format:

```
<type>[optional scope][!]: <description>

[optional body]

[optional footer(s)]
```

## Elemen

| Elemen | Aturan |
| --- | --- |
| `type` | Salah satu dari daftar di bawah; wajib |
| `scope` | Area terdampak dalam tanda kurung, opsional, kebab-case (`api`, `auth`, `ui`) |
| `!` | Menandakan breaking change; harus diikuti footer `BREAKING CHANGE:` |
| `description` | Imperatif present tense, huruf kecil di awal, ringkas (~72 char), tanpa titik akhir |
| `body` | Penjelasan motivasi/konteks (`why`), bukan daftar perubahan mentah |
| `footer` | `BREAKING CHANGE: <penjelasan>`, `Closes #123`, `Refs #456`, `Co-authored-by: ...` |

## Tipe

| Tipe | Penggunaan |
| --- | --- |
| `feat` | Fitur baru |
| `fix` | Perbaikan bug |
| `docs` | Dokumentasi saja |
| `style` | Formatting, spasi, semicolon — tidak mengubah perilaku |
| `refactor` | Perubahan struktur kode tanpa menambah fitur / memperbaiki bug |
| `perf` | Peningkatan performa |
| `test` | Menambah/memperbaiki tes |
| `build` | Sistem build, dependensi, toolchain |
| `ci` | Konfigurasi & skrip CI/CD |
| `chore` | Pemeliharaan rutin yang tidak masuk kategori lain |
| `revert` | Membatalkan commit sebelumnya; sertakan `This reverts commit <sha>.` |

## Contoh

```text
feat(auth): add OIDC login flow

Mengganti autentikasi sesi lokal dengan OIDC agar mendukung SSO perusahaan
dan menghilangkan penyimpanan password di aplikasi.

Closes #42
```

```text
fix(api): handle empty cursor in pagination

Sebelumnya cursor kosong menghasilkan offset negatif dan 500 pada halaman pertama.
```

```text
feat(api)!: rename user_id to account_id in response payload

BREAKING CHANGE: field `user_id` pada semua respons `/v1/users` diganti `account_id`.
Klien harus memperbarui parser sebelum upgrade.
```

```text
docs: clarify local setup steps
chore(deps): bump actions/checkout to v4
revert: feat(auth): add OIDC login flow

This reverts commit 1a2b3c4.
```

## Hindari

- `update`, `changes`, `fix bug`, `WIP`, `asdf`, `initial commit` (kecuali commit awal repo).
- Pesan yang hanya mengulang diff: `change foo.ts and bar.ts`.
- Huruf kapital di awal subject atau titik di akhir (`Fix: ...`, `feat: add x.`).
- Mencampur `feat` dan `fix` dalam satu commit; pecah menjadi dua commit.
- Menyertakan rahasia, token, atau data pribadi di pesan commit.

## Hubungan dengan SemVer

| Commit | Dampak versi |
| --- | --- |
| `BREAKING CHANGE:` / `!` | MAJOR |
| `feat` | MINOR |
| `fix`, `perf` | PATCH |
| `docs`, `style`, `refactor`, `test`, `build`, `ci`, `chore` | Tidak menaikkan versi rilis publik |

## Referensi

- https://www.conventionalcommits.org/en/v1.0.0/
