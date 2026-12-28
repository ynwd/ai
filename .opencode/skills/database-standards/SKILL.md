---
name: database-standards
description: Standar pengembangan database — query berparameter, transaksi & isolasi, migrasi incremental/reversible, index & query tuning, serta backup/rollback. Gunakan saat menulis atau mereview skema, migrasi, query SQL, store/repository, atau memperbaiki performa & keamanan database.
---

# Database Standards & Best Practices

Standar untuk database relasional (PostgreSQL/SQLite/MySQL) dan lapisan akses data di aplikasi: query berparameter, transaksi yang jelas, migrasi yang aman di produksi, serta tuning berbasis bukti. Melengkapi `nodejs-standards`, `golang-standards`, dan `bun-standards` pada batas DB.

## Prinsip Inti

1. **Selalu parameterized query.** Nilai pengguna dikirim sebagai parameter (`$1`, `?`, `:named`), tidak pernah digabung ke string SQL; identifier dinamis (nama tabel/kolom) hanya dari allowlist tertutup.
2. **Transaksi singkat & eksplisit.** Setiap tulisan multi-langkah berada dalam transaksi dengan batas waktu; tentukan level isolasi yang dibutuhkan, tangani `deadlock`/serialization failure dengan retry terbatas, dan lepaskan koneksi di `finally`/`defer`.
3. **Migrasi incremental, reversible, dan aman.** Satu perubahan per migrasi, diberi nama berurutan, punya jalur `down`, serta tidak pernah mengunci tabel besar tanpa evaluasi; operasi destruktif wajib memberi catatan `-- safe` atau `-- reversible` dan rencana rollback.
4. **Zero-downtime dengan expand-contract.** Tambah kolom/tabel dulu (expand), tulis dual-write/backfill, pindahkan baca, baru hapus struktur lama (contract) pada rilis berikutnya.
5. **Pilih kolom & batasi baris.** Hindari `SELECT *`, selalu sertakan `LIMIT`/pagination keyset, dan eksplisitkan `WHERE` pada setiap `UPDATE`/`DELETE` agar tidak memodifikasi seluruh tabel.
6. **Index berdasarkan `EXPLAIN ANALYZE`.** Indeks untuk predicate/join/ORDER BY yang terukur, buat di produksi dengan `CREATE INDEX CONCURRENTLY`, dan waspadai biaya tulis serta index yang tak terpakai.
7. **Punya rencana pemulihan.** Backup terjadwal + uji restore berkala, `PITR` bila tersedia, dan prosedur rollback yang dilatih sebelum migrasi berisiko; rahasia koneksi tidak pernah masuk kode atau log.

## Workflow Standar

### 1. Inspeksi dulu
Baca skema/migrasi terakhir, `EXPLAIN` pada query bermasalah, ukuran tabel, dan konfigurasi pool/timeout. Pastikan backup terbaru valid sebelum mengubah data.

### 2. Tulis query yang aman & terikat
```sql
-- Kolom eksplisit, filter berparameter, pagination keyset (bukan OFFSET besar)
SELECT id, email, created_at
FROM users
WHERE created_at < $1 AND id < $2
ORDER BY created_at DESC, id DESC
LIMIT 50;
```
```ts
const rows = await db.query(
  "SELECT id, email FROM users WHERE id = $1 LIMIT 1",
  [userId],
);
```
- `UPDATE`/`DELETE` wajib punya `WHERE` yang spesifik (mis. `WHERE id = $1`); uji dulu dengan `SELECT` pada predicate yang sama.
- Hindari N+1: gunakan `JOIN`, `WHERE id = ANY($1)`, atau *dataloader*/batch, bukan query per baris hasil.
- Batasi waktu query (`statement_timeout`) dan selalu tutup baris/koneksi; jangan menaruh nilai rahasia di log slow query.

Detail: `references/query-tuning-and-indexes.md`.

### 3. Kelola transaksi & isolasi
```sql
BEGIN;
UPDATE accounts SET balance = balance - $1 WHERE id = $2 AND balance >= $1;
UPDATE accounts SET balance = balance + $1 WHERE id = $3;
COMMIT;
```
- Pilih isolasi paling rendah yang benar (`READ COMMITTED` default; `REPEATABLE READ`/`SERIALIZABLE` hanya bila diperlukan) dan tahan transaksi sesingkat mungkin agar lock tidak menumpuk.
- Gunakan `SELECT ... FOR UPDATE` (atau `SKIP LOCKED` untuk worker queue) bila butuh serialisasi baris; tangani error 40P01/40001 dengan retry + backoff.
- Jangan menjalankan `CREATE INDEX CONCURRENTLY` di dalam blok transaksi; jangan mematikan `PRAGMA foreign_keys = OFF` kecuali prosedur migrasi SQLite yang terdokumentasi dan dipulihkan.

### 4. Buat migrasi inkremental & reversible
```sql
-- safe: penambahan kolom nullable tidak memerlukan penulisan ulang tabel
ALTER TABLE users ADD COLUMN display_name text;

-- reversible: hapus index lama hanya setelah rilis contract
-- CREATE INDEX CONCURRENTLY idx_users_email ON users (email);
```
- Nama file berurutan (`00012_add_display_name.sql`), satu tujuan per file, sertakan `up` dan `down` yang benar-benar bisa dipakai.
- Expand-contract untuk perubahan berisiko: (1) tambah kolom nullable + backfill bertahap, (2) dual-write dari aplikasi, (3) alihkan baca & validasi, (4) hapus kolom lama di migrasi berikutnya.
- `CREATE INDEX CONCURRENTLY idx_orders_customer ON orders (customer_id);`
- Hindari `DROP TABLE`/`DROP DATABASE`/`TRUNCATE` pada jalur rilis otomatis; bila mutlak diperlukan, beri penanda `-- safe`/`-- reversible`, verifikasi backup, dan jalankan di luar jam sibuk.

Detail: `references/migrations-and-transactions.md`.

### 5. Ukur sebelum mengoptimasi
```sql
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT id, total FROM orders WHERE customer_id = $1 ORDER BY created_at DESC LIMIT 20;
```
- Cari `Seq Scan` pada tabel besar, `Sort` di memori/disk, `Nested Loop` dengan estimasi meleset, dan `rows` aktual vs estimasi; perbarui statistik (`ANALYZE`) bila cardinality salah.
- Tambah indeks komposit sesuai urutan filter → equality → sort/range, cek `Index Only Scan`, dan hapus indeks duplikat/tak terpakai.
- Pantau latency p95/p99, slow query log, connection pool saturation, dan pertumbuhan tabel.

### 6. Backup, restore & rollback
- Jadwalkan backup otomatis + uji restore ke lingkungan terpisah secara berkala (backup yang belum diuji restore bukan backup).
- Sebelum deploy: catat versi migrasi terakhir, pastikan jalur `down` atau PITR, dan tentukan pemicu rollback (error rate/latency).
- Saat insiden: hentikan writer bila perlu, pulihkan ke titik aman, lalu jalankan migrasi perbaikan maju bila data sudah berubah — jangan memaksa `down` pada skema yang sudah dipakai versi baru.

Detail: `references/backup-recovery-and-operations.md`.

### 7. Verifikasi
```sh
sh .opencode/skills/database-standards/scripts/check-database.sh migrations/ src/
```
- Uji migrasi `up`/`down` pada database sementara dengan data representatif, uji konkurensi (dua transaksi untuk transfer/claim), dan bandingkan `EXPLAIN ANALYZE` sebelum/sesudah indeks.
- Laporkan perubahan skema, estimasi lock/downtime, langkah backfill, serta prosedur rollback.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Nilai dari input pengguna | Parameter `$1`/`?`/`:name`, bukan konkatenasi atau `format(` |
| Nama tabel/kolom dinamis | Allowlist konstan + quoting identifier, bukan input mentah |
| Daftar ID dalam `IN` | `WHERE id = ANY($1)` / `IN ($1,$2,...)` dengan parameter |
| Ambil banyak baris | Pagination keyset `(created_at, id)` + `LIMIT` |
| Hitung total baris | `COUNT(*)`, bukan `SELECT *` lalu dihitung di aplikasi |
| Transfer saldo / beberapa tulisan atomik | `BEGIN ... COMMIT` + `SELECT ... FOR UPDATE` + retry |
| Antrean kerja konkuren | `FOR UPDATE SKIP LOCKED` dengan batch & lease |
| N+1 query | `JOIN` atau batch `WHERE id = ANY($1)` |
| Tambah kolom di tabel besar | `ADD COLUMN ... NULL` + backfill bertahap (expand-contract) |
| Tambah index di produksi | `CREATE INDEX CONCURRENTLY` (di luar transaksi) |
| Hapus kolom/tabel lama | Rilis contract terpisah + penanda `-- safe` / `-- reversible` |
| Diagnosis lambat | `EXPLAIN (ANALYZE, BUFFERS)` + `ANALYZE` |
| Pulihkan data | Backup terverifikasi + PITR / uji restore |

## Larangan Keras

- `SELECT *` pada query aplikasi; `UPDATE`/`DELETE` tanpa `WHERE` yang eksplisit.
- Konkatenasi SQL dengan `+`, template `${}`, `format(`, atau `%s` untuk nilai pengguna (SQL injection).
- `DROP TABLE`, `DROP DATABASE`, `TRUNCATE`, atau `PRAGMA foreign_keys = OFF` tanpa penanda `-- safe`/`-- reversible`, evaluasi dampak, dan backup terverifikasi.
- `CREATE INDEX` tanpa `CONCURRENTLY` pada migrasi produksi, atau `ALTER TABLE` pada tabel besar tanpa evaluasi lock/`lock_timeout`.
- Memegang transaksi saat menunggu I/O eksternal (HTTP, email, input pengguna) atau tanpa batas waktu.
- Mengandalkan `OFFSET` besar untuk pagination, query per baris (N+1), atau optimasi tanpa `EXPLAIN ANALYZE`.
- Menyimpan kredensial DB di kode/log; mencatat nilai PII/rahasia pada slow query log atau pesan error klien.
- Menjalankan migrasi destruktif atau `down` yang belum diuji pada database produksi tanpa rencana pemulihan.

## Referensi

- `references/migrations-and-transactions.md` — migrasi inkremental/reversible, expand-contract, transaksi, isolasi & lock.
- `references/query-tuning-and-indexes.md` — parameterized query, `EXPLAIN ANALYZE`, indeks, pagination keyset & N+1.
- `references/backup-recovery-and-operations.md` — backup/restore, rollback, operasi produksi & observabilitas DB.
- `scripts/check-database.sh` — pengecekan statis read-only (butuh `python3`).
