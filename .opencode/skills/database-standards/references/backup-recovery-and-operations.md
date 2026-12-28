# Backup, Restore & Operasi Produksi

## Strategi Backup

Backup hanya berguna bila terbukti bisa di-restore. Tentukan RPO (kehilangan data maksimal) dan RTO (waktu pemulihan maksimal) bersama pemilik layanan.

| Kebutuhan | Pendekatan | Catatan |
| --- | --- | --- |
| Pemulihan ke titik tertentu | Base backup + WAL archiving (PITR) | RPO mendekati nol; uji restore WAL |
| Tabel kecil / licensing | `pg_dump` / `sqlite3 .backup` terjadwal | Konsisten dengan `--single-transaction` |
| Tabel sangat besar | Snapshot storage + WAL / physical backup | Cepat, tapi pastikan konsistensi |
| Analitik / audit | Replika khusus + retensi terpisah | Jangan membebani primer |

Contoh backup logical yang konsisten (PostgreSQL):

```sh
pg_dump --format=custom --no-owner --no-privileges --file=backup.dump "$DATABASE_URL"
pg_restore --clean --if-exists --dbname="$RESTORE_URL" backup.dump
```

Untuk SQLite, gunakan `sqlite3 app.db ".backup 'backup.db'"` atau API `VACUUM INTO` agar file backup konsisten secara transaksional (jangan sekadar menyalin file `.db` saat writer aktif).

Aturan:

1. Backup otomatis, terenkripsi, dan disimpan di lokasi/akun terpisah dari produksi (perlindungan terhadap penghapusan tidak sengaja atau ransomware).
2. Kredensial backup berasal dari secret manager, least privilege (`SELECT` / `REPLICATION`), tidak pernah di kode atau log.
3. **Uji restore berkala** ke lingkungan terisolasi: verifikasi checksum, jumlah baris, dan konsistensi foreign key.
4. Simpan retensi berlapis (harian/mingguan/bulanan) dan pantau kegagalan job backup sebagai alert.
5. Dokumentasikan versi engine, versi migrasi, dan waktu backup agar restore tidak mencampur artefak yang tidak cocok.
6. Uji waktu restore aktual terhadap RTO; bila terlalu lama, perbesar frekuensi snapshot atau siapkan replika *warm standby*.

Contoh alur PITR (PostgreSQL, dengan WAL archiving aktif):

```sh
# 1. Pulihkan base backup ke direktori terpisah (jangan menimpa produksi)
pg_basebackup -h "$PRIMARY" -U replicator -D /tmp/opencode/pitr -Ft -Xs -P

# 2. Konfigurasi restore_command ke arsip WAL, lalu set recovery_target_time
#    restore_command = 'cp /arsip/wal/%f %p'
#    recovery_target_time = '2026-12-28 10:15:00+00'
#    recovery_target_action = 'promote'

# 3. Verifikasi jumlah baris, integritas foreign key, dan transaksi terakhir
#    sebelum mengalihkan traffic atau melakukan replay data valid.
```

Simpan arsip WAL dengan retensi lebih panjang dari jendela PITR yang dijanjikan, dan pastikan `archive_command` memiliki alert bila gagal (tanpa WAL, PITR tidak mungkin dilakukan).

## Prosedur Rollback

Rollback bukan tombol ajaib; pilih strategi sesuai perubahan:

- **Sebelum migrasi:** catat versi skema, ambil snapshot/logical backup, dan konfirmasi jalur `down` sudah diuji.
- **Kode saja, skema kompatibel:** deploy ulang versi aplikasi sebelumnya (skema tetap bisa dibaca versi lama berkat expand-contract).
- **Skema sudah berubah & ada data baru:** lebih aman melakukan *roll-forward* (perbaikan data + migrasi baru) daripada memaksa `down` yang menghapus data transaksi.
- **Kerusakan data / drop tak sengaja:** hentikan writer, pulihkan ke titik sebelum insiden (PITR/restore), lalu replay transaksi valid bila perlu.

```
1. Umumkan insiden & hentikan deploy/migrasi berikutnya
2. Bekukan writer (atau aktifkan read-only) bila diperlukan
3. Amankan bukti: log migrasi, WAL saat ini, snapshot kesalahan
4. Pulihkan ke titik aman di lingkungan terpisah → verifikasi
5. Alihkan traffic / jalankan migrasi perbaikan → verifikasi ulang
6. Post-mortem: perbaiki checklist & uji prosedur ini
```

## Observabilitas & Perawatan

- Metrik inti: query latency p50/p95/p99, error rate (deadlock/timeout), active & idle-in-transaction connections, cache hit ratio, replikasi lag, ukuran tabel/index, dan usia backup terakhir.
- Log slow query dengan parameter **diredaksi** (jangan mencatat email, token, nomor kartu, atau kata sandi); kaitkan dengan `requestId`.
- Jadwalkan `VACUUM ANALYZE` / perawatan statistik sesuai beban tulis; pantau bloat dan transaction ID wraparound pada PostgreSQL.
- Batasi hak DB per layanan: satu peran aplikasi dengan izin DML minimal, peran terpisah untuk migrasi, dan tidak ada koneksi sebagai superuser.
- Pastikan TLS aktif untuk koneksi DB, verifikasi sertifikat, dan rotasi kredensial tanpa downtime (dual credentials bila didukung).

## Checklist Siap Produksi

- [ ] RPO/RTO didefinisikan; backup terenkripsi & terpisah; restore terakhir berhasil diuji.
- [ ] `lock_timeout` / `statement_timeout` / batas pool aktif; koneksi memakai TLS.
- [ ] Peran aplikasi tidak memiliki `SUPERUSER`/`DROP TABLE`; migrasi lewat akun khusus.
- [ ] Alert untuk backup gagal, replikasi lag, saturasi pool, dan lonjakan deadlock/timeout.
- [ ] Prosedur rollback/PITR ditulis, dilatih, dan tautannya mudah ditemukan tim on-call.
