# Idiom Bahasa, Error, Context & Concurrency

## Error Handling

```go
var (
    ErrNotFound  = errors.New("tidak ditemukan")
    ErrInvalidID = errors.New("id tidak valid")
)

type ValidationError struct {
    Field string
    Msg   string
}
func (e *ValidationError) Error() string { return e.Field + ": " + e.Msg }

func Get(ctx context.Context, q Querier, id string) (Item, error) {
    item, err := q.Find(ctx, id)
    if err != nil {
        if errors.Is(err, sql.ErrNoRows) {
            return Item{}, fmt.Errorf("get item %q: %w", id, ErrNotFound)
        }
        return Item{}, fmt.Errorf("get item %q: %w", id, err)
    }
    return item, nil
}
```

- Cek error segera (`if err != nil { return ... }`); jangan menunda pengecehan hingga beberapa baris kemudian.
- Bungkus dengan `%w` + konteks yang membantu diagnosis (operasi, ID, bukan data sensitif). **Jangan** `%v` bila pemanggil perlu `errors.Is`/`errors.As`.
- **Go 1.27 vet**: `fmt.Errorf("...: %w", p)` dengan `p` bertipe `*E` (pointer ke tipe yang sudah mengimplementasi `error`) biasanya bug — kirim nilai `E` atau gunakan `errors.Join`.
- Definisikan sentinel error untuk kondisi yang perlu dicocokkan pemanggil; gunakan tipe error kustom bila butuh data terstruktur, dan `errors.As` untuk mengekstraknya.
- `errors.Join` bila perlu menggabungkan beberapa error; `panic` hanya untuk kondisi yang benar-benar tidak mungkin terpulihkan saat inisialisasi (mis. config wajib hilang di `main`), **bukan** error permintaan/library.
- Selalu cek error dari `defer f.Close()` bila penutupan dapat gagal dengan cara yang berarti (mis. `Close()` file tulis): `defer func(){ if err := f.Close(); err != nil { logger.Error(...) } }()`.
- `defer` **jangan** diletakkan di dalam loop yang jumlahnya tidak terbatas — tutup resource eksplisit per iterasi atau pecah ke fungsi helper.

## Context

- `ctx context.Context` adalah **parameter pertama** pada fungsi yang melakukan I/O, DB, HTTP, atau operasi yang bisa dibatalkan.
- Teruskan `ctx` ke semua panggilan turunan; jangan menyimpan `Context` di struct (kecuali memang ada alasan khusus dan terdokumentasi).
- Buat deadline di batas masuk: `ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second); defer cancel()`; `defer cancel()` wajib untuk menghindari kebocoran timer.
- `signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)` untuk shutdown yang sadar sinyal.
- `context.Background()` hanya di entrypoint/inisialisasi tanpa request; **jangan** mengganti `ctx` yang sudah ada di tengah handler.
- `context.WithoutCancel(ctx)` bila sebagian kecil pekerjaan harus tetap selesai meski request dibatalkan (mis. audit log), dengan batas waktu sendiri.

## Concurrency

| Pola | Kapan |
| --- | --- |
| `sync.WaitGroup` | Tunggu sekelompok goroutine selesai |
| `errgroup.WithContext` | Goroutine paralel yang gagal satu → batalkan sisinya & kembalikan error pertama |
| `semaphore.Weighted` / channel buffered | Batasi konkurensi ke resource eksternal |
| `sync.Mutex` / `RWMutex` | Lindungi state bersama sederhana |
| `sync/atomic` (`Int64`, `Bool`, `Pointer[T]`, `Uint64`) | Counter/flag tanpa lock; pilih `atomic` bila operasinya murni atomik |
| Channel | Transfer kepemilikan data / sinyal antar goroutine; pemilik pengirim yang menutup |
| `select { case <-ctx.Done(): return ctx.Err() ... }` | Setiap goroutine/loop yang menunggu harus bisa dibatalkan |

Aturan:
- Sebelum `go func(...)`, jawab: **siapa yang menunggu selesai**, **bagaimana ia berhenti saat `ctx` dibatalkan**, dan **bagaimana panic ditangani** bila di batas request.
- Jangan memulai goroutine tak terikat (unbounded) dari handler; gunakan worker pool/antrean.
- Hindari data race: jalankan `go test -race ./...`; jangan "memadamkan" race dengan lock yang tidak konsisten.
- Gunakan `iter.Seq[T]` (Go 1.23+, range-over-function) untuk iterasi lazy yang dapat dibatalkan via `yield` returning `false`, bukan mengembalikan slice besar yang tidak perlu.

## Tipe, Koleksi & Standard Library Modern

```go
import (
    "cmp"
    "iter"
    "slices"
    "strings"
    "uuid"
)

func Sorted(ids []string) []string {
    out := slices.Clone(ids)
    slices.Sort(out)
    return out
}

func All(items []Item) iter.Seq[Item] {
    return func(yield func(Item) bool) {
        for _, it := range items {
            if !yield(it) { return }
        }
    }
}
```

- `slices`, `maps`, `cmp` menggantikan banyak loop boilerplate (`slices.Contains`, `slices.SortFunc`, `maps.Clone`, `cmp.Or`).
- Builtin `min`, `max`, `clear` (map/slice) tersedia sejak Go 1.21.
- `strings.CutLast` / `bytes.CutLast` (Go 1.27) menyederhanakan pemotongan pada separator terakhir.
- Generic methods didukung sejak **Go 1.27** (`func (r *Rand) N[Int intType](n Int) Int`), tetapi **method interface tidak boleh** memiliki type parameter.
- `uuid` bawaan (Go 1.27) untuk generate/parse UUID; untuk token atau kunci kriptografis tetap gunakan `crypto/rand`.
- `encoding/json/v2` + `encoding/json/jsontext` (Go 1.27): default lebih ketat (menolak UTF-8 invalid & duplikat kunci), lebih cepat saat unmarshal; `encoding/json` v1 tetap didukung dan kini berbasis implementasi v2 dengan opsi kompatibilitas. Migrasi bertahap bila parser Anda bergantung pada toleransi lama.
- Hindari `interface{}` bila `any` lebih ringkas; hindari type assertion tanpa `, ok` pada data eksternal.
- Naming: `MixedCaps`, bukan `underscores`; akronim konsisten (`ID`, `URL`, `HTTP`); getter tanpa prefiks `Get` kecuali ada konvensi API; interface kecil sesuai kebutuhan konsumen.
