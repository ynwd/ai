# Validasi Input, Output Encoding, Injeksi & Kriptografi

## Validasi Input di Batas Trust

Validasi **positif** (allowlist): tentukan tipe, panjang minimum/maksimum, format, dan himpunan nilai yang diizinkan. Tolak input invalid dengan `400` sebelum mencapai logika bisnis atau database.

```ts
import { z } from "zod";
const OrderSchema = z.object({
  qty: z.number().int().min(1).max(99),
  currency: z.enum(["IDR", "USD"]),
  note: z.string().trim().max(200).optional(),
});
const order = OrderSchema.parse(payload);
```
- Batasi ukuran body (`maxRequestBodySize`), jumlah elemen array, ukuran upload, dan kedalaman JSON; gunakan timeout/`AbortSignal` untuk setiap panggilan eksternal.
- Validasi ulang di sisi server walaupun form sudah memakai validasi browser; jangan mempercayai header `Origin`/`Referer` sebagai satu-satunya kontrol.
- Untuk file: cek tipe MIME + magic bytes, simpan dengan nama yang dihasilkan server, simpan di luar root web, dan batasi ukuran.

## Output Encoding & XSS

Enkode **sesuai konteks sink** (HTML body, atribut berkutip, URL, JS, CSS), bukan satu kali di awal:

| Konteks | Tindakan aman |
| --- | --- |
| Teks HTML / JSX | Enkode default (`{value}` / `textContent`) |
| Atribut HTML | Enkode + selalu kutip, hindari data pengguna pada `href`/`src` tanpa allowlist skema |
| URL | `encodeURIComponent` per komponen; izinkan hanya `http:`/`https:` |
| HTML kaya yang wajib | Sanitasi DOMPurify dengan allowlist tag/atribut ketat, lalu CSP |
| Email / SQL / shell | Enkode/parameterisasi khusus masing-masing sink |

```ts
// SALAH
el.innerHTML = userInput;
// AMAN
el.textContent = userInput;
```
- Terapkan CSP ketat (`script-src 'self'`, hindari `'unsafe-inline'`/`'unsafe-eval'`) sebagai pertahanan berlapis.
- Jangan memakai `eval`, `new Function`, atau `dangerouslySetInnerHTML` pada data pengguna.

## CSRF, SSRF & Injeksi

**CSRF** — untuk sesi berbasis cookie: token CSRF acak per sesi/diverifikasi *constant-time* pada semua mutasi, cookie `SameSite=Lax/Strict` + `HttpOnly` + `Secure`, dan tolak `Content-Type` bukan yang diharapkan. Endpoint dengan Bearer token di header tidak terdampak CSRF klasik, tetapi tetap perlu proteksi login/CSRF pada alur cookie.

**SSRF** — bila aplikasi mengambil URL dari pengguna:
```ts
const u = new URL(raw);
if (u.protocol !== "https:") throw new Error("skema tidak diizinkan");
if (!ALLOWED_HOSTS.has(u.hostname)) throw new Error("host tidak diizinkan");
const ip = await resolveHost(u.hostname); // cek setelah resolusi DNS
if (isPrivateOrLoopback(ip)) throw new Error("alamat privat dilarang");
const res = await fetch(u, { redirect: "manual", signal: AbortSignal.timeout(2000) });
```
Blok `127.0.0.0/8`, `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `169.254.0.0/16`, `::1`, `fc00::/7`, dan `fe80::/10`; validasi ulang pada tiap redirect, matikan metadata cloud (IMDSv2), dan batasi ukuran respons.

**SQL Injection** — selalu query berparameter, bukan konkatenasi:
```go
// AMAN (Go)
err := db.QueryRow(ctx, "SELECT id FROM users WHERE email = $1", email).Scan(&id)
// AMAN (Python)
cur.execute("SELECT id FROM users WHERE email = %s", (email,))
```
Bila_identifier dinamis (mis. nama kolom sorting) tak terelakkan, petakan ke allowlist tetap — jangan menyisipkan string pengguna ke SQL.

**Command Injection** — hindari shell sepenuhnya:
```js
import { execFile } from "node:child_process";
await execFile("git", ["status", "--short", safeRepoPath], { shell: false, timeout: 5000 });
```
Validasi argumen terhadap allowlist (karakter, panjang); jangan menggabungkan input ke string perintah, dan jangan menjalankan proses dengan hak lebih tinggi dari aplikasi.

## Kriptografi Modern

| Kebutuhan | Pakai | Hindari |
| --- | --- | --- |
| Hash password | Argon2id / bcrypt / scrypt | MD5, SHA-1, SHA-256 tanpa salt & KDF |
| Enkripsi simetris | AES-256-GCM (IV unik per enkripsi) | DES, 3DES, RC4, AES-ECB, CBC tanpa MAC |
| Integritas / HMAC | HMAC-SHA256 | MD5, SHA-1, checksum tanpa kunci |
| Kunci & angka acak | `crypto/rand`, `randomBytes`, `randomUUID` | `Math.random()`, `rand()` |
| Transport | TLS 1.2+ (utamakan 1.3), HSTS | SSLv3, TLS 1.0/1.1, `InsecureSkipVerify: true`, `verify=False` |
| Tanda tangan | Ed25519 / RSA-PSS / ECDSA | RSA PKCS#1 v1.5 untuk tanda tangan baru |

- Simpan kunci di KMS/secret manager, rotasi berkala, dan pisahkan kunci per lingkungan/tenant. Jangan menaruh kunci privat di repositori (`-----BEGIN ... PRIVATE KEY-----`).
- Gunakan *authenticated encryption* (GCM) agar perubahan ciphertext terdeteksi; sertakan AAD (mis. `tenantId`) bila relevan.
- Bandingkan MAC/token dengan *constant-time comparison* (`timingSafeEqual`, `hmac.compare_digest`, `subtle.ConstantTimeCompare`).

## Checklist Review

- [ ] Semua input divalidasi allowlist di batas; body/ukuran/waktu dibatasi.
- [ ] Tidak ada `innerHTML`, `dangerouslySetInnerHTML`, atau `eval` pada data pengguna.
- [ ] Query berparameter dan subproses memakai array argumen tanpa shell.
- [ ] SSRF dibatasi allowlist host + cek IP privat + redirect manual + timeout.
- [ ] CSRF/Cookie/SameSite benar untuk alur berbasis cookie.
- [ ] Kriptografi memakai Argon2id/AES-GCM/TLS 1.2+ tanpa algoritma usang.
