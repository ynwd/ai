# Migrasi & Transaksi

## Prinsip Migrasi Produksi

Setiap migrasi adalah perubahan kode yang dijalankan pada data nyata. Perlakukan seperti deploy: kecil, terukur, dapat dibatalkan, dan memiliki rencana pemulihan.

- **Inkremental & berurutan:** satu file per perubahan (`00012_add_display_name.sql`), nama unik, urutan deterministik, dicatat di tabel `schema_migrations`.
- **Idempoten bila memungkinkan:** `CREATE TABLE IF NOT EXISTS`, `ADD COLUMN IF NOT EXISTS`; hindari asumsi state awal yang tidak diverifikasi.
- **Reversible:** sediakan `down` yang benar-benar mengembalikan skema tanpa kehilangan data yang masih dipakai. Bila tidak memungkinkan (mis. penghapusan kolom berisi data), tulis alasan dan prosedur restore.
- **Tidak ada operasi destruktif terselubung:** `DROP TABLE`, `DROP DATABASE`, `TRUNCATE`, atau `PRAGMA foreign_keys = OFF` wajib diberi komentar `-- safe` / `-- reversible` yang menjelaskan verifikasi backup dan alasan.

```sql
-- safe: tabel staging dibuat ulang; data sumber tetap utuh & backup terverifikasi
DROP TABLE IF EXISTS import_staging;
CREATE TABLE import_staging (id bigint PRIMARY KEY, payload jsonb NOT NULL);
```

## Expand-Contract (Zero-Downtime)

Perubahan yang mempengaruhi aplikasi yang sudah berjalan tidak boleh dilakukan dalam satu rilis:

| Fase | Aplikasi | Migrasi | Risiko |
| --- | --- | --- | --- |
| 1. Expand | Masih memakai kolom lama | Tambah kolom baru nullable + index `CONCURRENTLY` | Rendah (metadata only) |
| 2. Backfill | Dual-write ke kolom lama & baru | Update bertahap per batch (`WHERE id > $1 ... LIMIT 1000`) | Rendah, pantau lag |
| 3. Switch | Baca dari kolom baru | Validasi konsistensi data | Rendah, mudah rollback baca |
| 4. Contract | Hanya kolom baru | Hapus kolom lama / constraint lama di rilis berikutnya | Perlu backup & penanda `-- safe` |

Contoh backfill yang aman (tidak mengunci seluruh tabel):

```sql
UPDATE users
SET display_name = split_part(email, '@', 1)
WHERE id IN (
  SELECT id FROM users WHERE display_name IS NULL ORDER BY id LIMIT 1000
);
```

Ulangi sampai 0 baris terpengaruhi, dengan jeda antar batch untuk membatasi replikasi lag dan bloat.

## Lock & DDL pada Tabel Besar

- `ALTER TABLE ... ADD COLUMN ... DEFAULT <konstan>` pada PostgreSQL lama menulis ulang seluruh tabel; pada PostgreSQL 11+ konstanta disimpan sebagai metadata, tetapi tetap tambahkan `NULL` lalu backfill bila ragu.
- `ALTER TABLE ... ALTER COLUMN ... SET NOT NULL` memindai tabel dengan `ACCESS EXCLUSIVE`; validasi dengan constraint `NOT VALID` lalu `VALIDATE CONSTRAINT` terpisah.
- Selalu set `lock_timeout` (mis. `2s`) dan `statement_timeout` sesi migrasi agar migrasi gagal cepat daripada mengantre dan memblokir traffic:
  ```sql
  SET lock_timeout = '2s';
  SET statement_timeout = '30s';
  ALTER TABLE orders ADD COLUMN note text;
  ```
- Untuk menambah `NOT NULL` tanpa lock panjang pada PostgreSQL: `ADD COLUMN ... CONSTRAINT ... NOT NULL NOT VALID`, lalu `VALIDATE CONSTRAINT` pada pernyataan terpisah (hanya `SHARE UPDATE EXCLUSIVE`).
- Di SQLite, `ALTER TABLE` terbatas; perubahan yang membutuhkan rebuild tabel dilakukan dengan tabel baru + copy bertahap + rename dalam transaksi, dengan `PRAGMA foreign_keys = ON` dan backup terverifikasi (hindari mematikan foreign key kecuali prosedur yang terdokumentasi).
- `CREATE INDEX CONCURRENTLY idx_orders_customer ON orders (customer_id);` dijalankan **di luar** `BEGIN ... COMMIT`, dan periksa indeks `INVALID` bila gagal.

## Transaksi & Level Isolasi

```sql
BEGIN;
SELECT balance FROM accounts WHERE id = $1 FOR UPDATE;
UPDATE accounts SET balance = balance - $2 WHERE id = $1;
UPDATE accounts SET balance = balance + $2 WHERE id = $3;
COMMIT;
```

| Isolasi | Jaminan | Catatan |
| --- | --- | --- |
| `READ COMMITTED` | Tidak membaca data uncommitted | Default; cukup untuk sebagian besar operasi |
| `REPEATABLE READ` | Snapshot konsisten durante transaksi | Perlu retry pada serialization failure |
| `SERIALIZABLE` | Seolah berjalan berurutan | Biaya tertinggi; wajib retry 40001 |

Aturan operasional:

1. Tentukan urutan penguncian yang konsisten di seluruh layanan untuk mencegah deadlock.
2. Jangan menunggu HTTP/queue/input pengguna di dalam transaksi; lakukan I/O eksternal sebelum `BEGIN` atau setelah `COMMIT`.
3. Tangani error deadlock (40P01) dan serialization (40001) dengan retry terbatas + jitter.
4. Untuk worker antrean, `SELECT id FROM jobs WHERE status = 'queued' ORDER BY id FOR UPDATE SKIP LOCKED LIMIT 10` menghindari perebutan baris.
5. Di SQLite, aktifkan `PRAGMA foreign_keys = ON` per koneksi dan `busy_timeout`; jangan mematikan foreign key sebagai jalan pintas migrasi.

## Checklist Pra-Deploy

- [ ] Backup terakhir berhasil diuji *restore*; titik PITR diketahui.
- [ ] `up` dan `down` diuji pada salinan data produksi (atau data sintetis representative).
- [ ] Estimasi durasi lock & dampak replikasi tercatat; `lock_timeout` aktif.
- [ ] Aplikasi lama dan baru kompatibel dengan skema selama masa transisi (expand-contract).
- [ ] Pemicu rollback dan pemilik migrasi ditetapkan sebelum eksekusi.
