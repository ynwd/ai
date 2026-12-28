# Query Berparameter, Index & Tuning

## Query Berparameter

Nilai pengguna **selalu** dikirim terpisah dari teks SQL. String SQL yang dibangun dengan `+`, `${}`, `format(`, atau `%s` membuka celah SQL injection.

```ts
// AMAN
const row = await db.query(
  "SELECT id, email FROM users WHERE email = $1 AND active = $2 LIMIT 1",
  [email, true],
);

// BERBAHAYA
const row = await db.query("SELECT id FROM users WHERE email = '" + email + "'");
```

Khusus identifier dinamis (nama tabel/kolom dari input), parameter SQL tidak bisa dipakai: petakan ke **allowlist tetap** lalu kutip identifier dengan benar (`"col"` di PostgreSQL/SQLite, `` `col` `` di MySQL).

- Hindari `SELECT *`: ambil hanya kolom yang dipakai, mengurangi I/O, memungkinkan `Index Only Scan`, dan mencegah kebocoran kolom sensitif saat skema berubah.
- `UPDATE`/`DELETE` selalu punya `WHERE` spesifik; sebelum menjalankan di produksi, jalankan `SELECT count(*) ... WHERE <predikat yang sama>` untuk memastikan jumlah baris.

## Pagination Keyset

`OFFSET` besar memaksa database membaca dan membuang semua baris sebelumnya; gunakan keyset (cursor) berdasarkan kolom unik & terurut.

```sql
SELECT id, created_at, total
FROM orders
WHERE (created_at, id) < ($1, $2)
ORDER BY created_at DESC, id DESC
LIMIT 50;
```

- Kunci cursor harus deterministik (tambahkan `id` sebagai tie-breaker).
- Kembalikan `nextCursor` berbasis baris terakhir; validasi cursor agar tidak bisa menyuntik predikat.
- Tetap sediakan `LIMIT` bahkan untuk query internal/admin.

## Menghindari N+1

```sql
-- SATU query, bukan satu query per user
SELECT u.id, u.email, count(o.id) AS order_count
FROM users u
LEFT JOIN orders o ON o.user_id = u.id
WHERE u.id = ANY($1)
GROUP BY u.id, u.email;
```

Tanda N+1: loop pada hasil query lalu memanggil `db.query(...)` dengan ID per iterasi. Solusinya `JOIN`, `WHERE id = ANY($1)`, atau batch/dataloader dengan ukuran batch dan batas konkurensi.

## Membaca `EXPLAIN ANALYZE`

```sql
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT id, total FROM orders
WHERE customer_id = $1 AND status = 'paid'
ORDER BY created_at DESC LIMIT 20;
```

Yang perlu diperiksa:

| Tanda | Makna | Tindakan |
| --- | --- | --- |
| `Seq Scan` pada tabel besar | Tidak ada indeks yang terpakai / selektivitas rendah | Tambah indeks pada predicate |
| `rows=` estimasi vs aktual jauh | Statistik usang atau korelasi kolom | `ANALYZE orders;` / extended statistics |
| `Sort` dengan `disk:` | `work_mem` kurang / urutan tak terindeks | Indeks yang cocok dengan `ORDER BY` |
| `Nested Loop` berulang ribuan kali | Join tidak selektif | Indeks kolom join / ubah strategi join |
| `Heap Fetches` tinggi pada Index Only Scan | Visibility map belum hangat | `VACUUM ANALYZE` |

## Strategi Index

- Urutan kolom indeks komposit: **equality predicate → sort/range → kolom peng-cover**. Contoh `WHERE tenant_id = $1 AND status = 'paid' ORDER BY created_at DESC` cocok dengan `(tenant_id, status, created_at DESC)`.
- Indeks partial untuk subset kecil yang sering diquery: `CREATE INDEX CONCURRENTLY idx_orders_unpaid ON orders (created_at) WHERE status = 'unpaid';`
- Indeks ekspresi hanya untuk ekspresi yang benar-benar muncul di `WHERE` (mis. `lower(email)`), dan pastikan query memakai ekspresi yang sama persis.
- Setiap indeks menambah biaya `INSERT`/`UPDATE`/`DELETE` dan ukuran storage; hapus indeks duplikat/tak terpakai setelah diamati (`pg_stat_user_indexes`).
- Produksi: `CREATE INDEX CONCURRENTLY ...` di luar transaksi; periksa status `INVALID` bila proses gagal atau dibatalkan.

## Batas & Pengamatan

- Tetapkan `statement_timeout`, `lock_timeout`, dan `idle_in_transaction_session_timeout`; batasi ukuran hasil (`LIMIT`) dan ukuran `IN` list.
- Pantau slow query log (dengan redaction PII), rasio cache hit, bloat, replikasi lag, dan saturasi pool koneksi.
- Lakukan perbandingan `EXPLAIN (ANALYZE, BUFFERS)` sebelum/sesudah perubahan dan simpan buktinya pada PR migrasi/query.
