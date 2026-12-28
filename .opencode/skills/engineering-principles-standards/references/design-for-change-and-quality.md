# Desain untuk Perubahan, Kualitas & Verifikasi

## 1. Kohesi tinggi, coupling rendah (SRP & SoC)

Satu unit (modul, fungsi, komponen) memiliki **satu alasan berubah**. Pisahkan berdasarkan tanggung jawab/domain, bukan berdasarkan lapisan teknis semu:

```
handler HTTP (validasi + status code)
   → service/domain (aturan bisnis murni, tanpa HTTP/DB)
   → repository (query & transaksi)
```

Tanda pelanggaran:
- Satu file berisi validasi, query SQL, perhitungan bisnis, format pesan, dan logging sekaligus (*god file*).
- Mengubah aturan format tanggal memaksa mengubah kode pembayaran.
- Import melingkar antar modul (`A → B → A`), atau fungsi yang membutuhkan 6+ parameter karena "tahu terlalu banyak".

## 2. Komposisi di atas pewarisan; antarmuka kecil (ISP/DIP)

```ts
// SALAH: pewarisan untuk berbagi satu baris helper
abstract class BaseService {
  abstract run(): void;
  log(msg: string) { logger.info(msg); }
}
class UserService extends BaseService { /* ... */ }

// BENAR: komposisi & fungsi kecil; Logger disuntikkan di batas
type Deps = { logger: Pick<Logger, "info"> };
export function makeUserService({ logger }: Deps) {
  return {
    create(input: CreateUser) {
      const user = validate(input); // aturan murni
      logger.info({ userId: user.id }, "user dibuat");
      return user;
    },
  };
}
```

- Gunakan `Pick`/antarmuka kecil sesuai kebutuhan konsumen (ISP), bukan antarmuka raksasa dengan 12 metode yang sebagian besar tidak dipakai.
- Suntikkan **hanya batas yang benar-benar variabel atau perlu diuji**: clock, RNG, penyimpanan, klien HTTP. Jangan membangun DI container untuk konstanta atau fungsi murni.
- Komposisi lewat props/opsi/komponen kecil (`react-standards`) lebih mudah diganti dan diuji daripada hierarki `extends` berantai.

## 3. Fail fast & error eksplisit

- Validasi di setiap batas masuk sebelum logika bisnis: body/query/params, env, `JSON.parse`, pesan queue, file upload (`appsec-standards`).
- Kembalikan tipe yang jelas; hindari `null` sebagai "entah apa" bila `Result`/error eksplisit lebih informatif.
- Bungkus error dengan konteks saat propagasi: Go `fmt.Errorf("load user %s: %w", id, err)`, JS `throw new Error(\`load user ${id}: ${String(cause)}\`, { cause })`, Python `raise AppError(...) from exc`.
- **Dilarang** menelan error: `catch {}`, `except: pass`, `catch (e) { console.log(e) }` tanpa penanganan. Bila memang diabaikan, tulis alasan eksplisit dan pastikan tidak menyembunyikan kegagalan (`testing-standards`).
- Hindari jalan pintas tipe (`any`, `@ts-ignore`, `@ts-nocheck`); pakai `unknown` + narrowing/validator di batas (`typescript-standards`).
- State global yang ditulis diam-diam (`globalThis.x =`, `window.x =`, `global x`) membuat fungsi tidak murni dan tes saling memengaruhi; lebihkan parameter/injeksi eksplisit.

## 4. Keterbacaan & biaya pemeliharaan

Kode dibaca jauh lebih sering daripada ditulis:

- **Nama domain**: `eligibleDiscounts`, bukan `arr2` atau `fn_a`; hindari singkatan yang hanya dipahami penulis.
- **Fungsi pendek & planar**: satu tanggung jawab, early return, hindari nesting > 4 level dan ekspresi boolean raksasa.
- **Komentar menjelaskan *mengapa*** (batasan regulasi, workaround dependensi, algoritma non-jelas), bukan mengulang *apa* yang sudah dikatakan kode. Hapus komentar kedaluwarsa.
- **Konsistensi lokal**: ikuti pola penamaan, format error, dan struktur direktori yang sudah ada di repo, bukan selera pribadi.
- **Boy Scout Rule**: tinggalkan file yang disentuh sedikit lebih bersih (hapus import mati, variabel tak terpakai), tanpa melakukan refactor di luar cakupan.

## 5. Testability & verifikasi sebagai definisi selesai

Kode yang mudah diuji biasanya juga kode yang mudah dibaca: inti logika murni, efek samping dibatasi di tepi, dan dependensi eksternal dapat diganti.

1. Tulis tes perilaku (unit murni → integrasi di batas HTTP/DB → sedikit E2E) mengikuti `testing-standards`.
2. Jalankan checker statis relevan: skill ini untuk prinsip desain, lalu skill stack (`typescript-standards`, `golang-standards`, `appsec-standards`, dll.).
3. Jalankan lint, typecheck/vet, dan tes penuh; catat **hasil aktual**, bukan klaim.
4. Pastikan tidak ada pengecualian berbahaya (`--no-verify`, tes di-disable, `any`, `catch {}` kosong).

## 6. Ukur sebelum mengoptimasi

Optimasi dini sering menambah kompleksitas di tempat yang tidak penting. Urutan yang benar:

1. Pastikan benar dulu (correctness & tes).
2. Ukur dengan profiler/benchmark pada beban representatif; identifikasi jalur panas.
3. Perbaiki penyebab struktural yang murah & aman lebih dulu (N+1 query, alokasi dalam loop, I/O sinkron di event loop, serialisasi berulang).
4. Optimasi lanjutan hanya bila terukur, dengan tes regresi & dokumentasi alasan.
5. Jangan mengorbankan keterbacaan/keamanan demi perbaikan mikro yang tidak terasa.

Rujuk `database-standards` untuk index & query tuning, `observability-standards` untuk metrik/SLO, dan `devops-standards` untuk performa build/deploy.

## 7. Peta ke skill lain

| Aspek | Skill pendamping |
| --- | --- |
| Keamanan, rahasia, kriptografi | `appsec-standards` |
| Kontrak API & kompatibilitas | `api-design-standards` |
| Query, transaksi, migrasi | `database-standards` |
| Aksesibilitas, token, i18n | `html-standards`, `css-standards`, `i18n-design-system-standards` |
| Tes, determinisme, isolasi | `testing-standards` |
| Log, metrik, SLO | `observability-standards` |
| Runtime, lifecycle, container | `nodejs-standards`, `bun-standards`, `golang-standards`, `devops-standards` |

## 8. Checklist audit prinsip

- [ ] Setiap modul/fungsi punya satu tanggung jawab yang jelas.
- [ ] Komposisi dipakai sebelum pewarisan; antarmuka/abstraksi sekecil mungkin.
- [ ] Error ditangani eksplisit dengan konteks, tidak ditelan.
- [ ] Tidak ada state global tersembunyi atau efek samping tak terduga.
- [ ] Inti logika dapat diuji tanpa jaringan/DB/jam nyata.
- [ ] Optimasi ada karena data, bukan firasat.
