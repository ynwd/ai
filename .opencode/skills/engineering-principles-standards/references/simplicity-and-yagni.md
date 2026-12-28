# KISS, YAGNI & Perubahan Inkremen

## 1. KISS: sederhana yang benar, bukan pendek yang samar

"Simple" berarti **mudah dipahami pembaca berikutnya**, bukan sedikit karakter. Tanda solusi sudah cukup sederhana:

- Alur utama dapat dibaca dari atas ke bawah tanpa melompat-lompat antar file.
- Satu fungsi = satu tugas yang bisa dinamai dengan jelas; tidak perlu komentar untuk menjelaskan *apa* yang dilakukan.
- Struktur data sudah mewakili domain, sehingga aturan bisnis tidak perlu banyak cabang khusus.

### Early return menggantikan nested `if`

```js
// SALAH: piramida doa, validasi tercampur dengan logika
function submit(order) {
  if (order) {
    if (order.items.length > 0) {
      if (order.paid) {
        return process(order);
      } else {
        return { error: "belum dibayar" };
      }
    } else {
      return { error: "kosong" };
    }
  }
  return { error: "tidak ada order" };
}

// BENAR: guard clause, satu jalur sukses di akhir
function submit(order) {
  if (!order) return { error: "tidak ada order" };
  if (order.items.length === 0) return { error: "kosong" };
  if (!order.paid) return { error: "belum dibayar" };
  return process(order);
}
```

### Pilih komposisi polos sebelum abstraksi

```ts
// SALAH: kelas & hierarchy untuk satu aturan
abstract class BaseDiscountRule {
  abstract apply(total: number): number;
  log() { console.log("diskon"); }
}
class VipDiscountRule extends BaseDiscountRule { /* ... */ }

// BENAR: data + fungsi murni, dapat diuji tanpa setup
type Discount = (totalCents: number) => number;
const vipDiscount: Discount = (total) => Math.round(total * 0.9);
```

### Kapan kompleksitas boleh ditambah

Kompleksitas hanya dibenarkan bila ada **bukti**: kebutuhan fungsional aktual, batas keamanan/keandalan (`appsec-standards`, `nodejs-standards`), atau hasil profiling yang menunjukkan jalur panas. Catat alasannya di komentar singkat (*mengapa*, bukan *apa*) atau di spesifikasi.

## 2. YAGNI: tidak membangun masa depan yang belum datang

YAGNI bukan alasan untuk menulis kode buruk; ia melarang **biaya yang dibayar sekarang untuk manfaat yang belum terbukti**. Setiap opsi/abstraksi menambah permukaan yang harus diuji, didokumentasikan, dan dipelihara.

| Contoh spekulatif | Tindakan YAGNI |
| --- | --- |
| `createCache({ adapter: "redis" \| "memory" \| "custom", ttl, ... })` saat baru ada satu pemanggil | Pakai variabel/Map sederhana; ganti bila ada kebutuhan kedua |
| `if (featureFlagX)` yang selalu `false` | Hapus cabang dan flag |
| `interface Repository<T, K, F, O>` untuk satu entitas | Tulis tipe konkret entitas itu |
| `// TODO: nanti dukung multi-tenant` | Hapus atau catat tiket + alasan bila memang roadmap |
| 5 parameter opsional `options` untuk variasi yang belum dipakai | Terima hanya parameter yang dipakai pemanggil hari ini |

### Pintu masuk YAGNI saat review

Tanyakan pada tiap file/helper baru:
1. Siapa pemanggilnya **hari ini**? (Bila nol → hapus.)
2. Apa yang terjadi bila kita menghapusnya? (Bila tidak ada yang berubah → hapus.)
3. Apakah opsi/flag ini sudah dipakai minimal satu kasus nyata? (Bila tidak → hapus.)
4. Apakah ini benar-benar batas yang perlu diinjeksi untuk tes/keamanan? (Bila ya → boleh tetap.)

## 3. Rule of Three: kapan DRY mulai berlaku

- **Kemunculan ke-1**: tulis langsung, jangan dipikirkan.
- **Kemunculan ke-2**: perhatikan kesamaannya, tetapi jangan buru-buru membuat abstraksi; dua kasus belum cukup untuk tahu mana yang benar-benar identik.
- **Kemunculan ke-3**: pola dan kontraknya sudah terlihat → ekstrak satu fungsi/komponen bersama + tes, lalu ganti ketiga pemanggil.

Biaya *wrong abstraction* (helper generik dengan banyak cabang `if`/flag untuk menampung perbedaan tiap pemanggil) jauh lebih tinggi daripada tiga baris yang sengaja diduplikasi. Bila abstraksi yang ada mulai membutuhkan penambahan opsi hanya untuk satu pemanggil, **pisahkan kembali** daripada menambah flag.

## 4. Inkremen & reversibel

- Kirim perubahan **slice vertikal**: kontrak → server/DB → UI → verifikasi, dalam satu langkah yang bisa diuji end-to-end, bukan "semua helper dulu, semua UI belakangan".
- Pecah refactor besar menjadi commit/PR atomik yang masing-masing meninggalkan build & tes hijau.
- Hindari *big-bang rewrite* tanpa tes karakterisasi; lebih aman memperbaiki per modul sambil menambah tes perilaku existing (`testing-standards`).
- Utamakan perubahan yang dapat di-rollback (migrasi reversibel, config lama masih kompatibel — lihat `database-standards`, `devops-standards`).

## 5. Checklist sebelum menyatakan "selesai"

- [ ] Tidak ada fungsi, file, flag, atau dependensi yang tidak dipakai.
- [ ] Tidak ada `if (false)`, kode mati, atau `TODO` spekulatif tanpa alasan & tiket.
- [ ] Alur utama dapat dibaca tanpa nesting lebih dari ~4 level.
- [ ] Tidak ada wrapper/helper baru untuk sesuatu yang sudah disediakan stdlib atau komponen bersama.
- [ ] Setiap kompleksitas tambahan memiliki alasan yang tertulis atau dibuktikan tes/profiling.
- [ ] `check-engineering-principles.sh`, lint/typecheck, dan tes relevan lolos.
