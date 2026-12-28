---
name: appsec-standards
description: Standar application security lintas stack — threat modeling STRIDE, least privilege & zero trust, validasi input/output encoding, authN/authZ, proteksi injeksi & rahasia/rotasi, kriptografi modern, supply chain, serta header keamanan & logging tanpa PII. Gunakan saat merancang, menulis, atau mereview kode API, autentikasi, penanganan input pengguna, rahasia, dan konfigurasi keamanan aplikasi.
---

# AppSec Standards & Best Practices

Standar keamanan aplikasi yang berlaku lintas bahasa dan runtime (Node.js/Bun, Go, Python, frontend, SQL, IaC). Keamanan dirancang sejak tahap pemodelan ancaman, bukan ditambahkan setelah rilis, dan melengkapi `git-standards` untuk pencegahan kebocoran rahasia.

## Prinsip Inti

1. **Modelkan ancaman sebelum berkode.** Gunakan STRIDE (*Spoofing, Tampering, Repudiation, Information Disclosure, Denial of Service, Elevation of Privilege*) pada setiap perubahan yang menyentuh batas trust, autentikasi, pembayaran, atau data sensitif; catat aset, aktor, batas kepercayaan, dan mitigasinya.
2. **Least privilege & zero trust.** Setiap komponen, pengguna, token, dan akun layanan hanya mendapat izin minimum; verifikasi identitas dan otorisasi di setiap permintaan, jangan percaya jaringan internal atau input dari layanan lain.
3. **Validasi input di batas, enkode output di sink.** Validasi skema (tipe, panjang, allowlist) sebelum logika bisnis; enkode sesuai konteks (HTML, atribut, URL, JS, SQL) saat menulis ke sink, dan jangan pernah menggabungkan query/perintah dari string pengguna.
4. **Pisahkan autentikasi & otorisasi.** Autentikasi memverifikasi *siapa* (password dengan Argon2id, OTP, OAuth/OIDC), otorisasi memverifikasi *boleh apa* (RBAC/ABAC dengan pengecekan kepemilikan resource di sisi server pada setiap handler).
5. **Lindungi kelas kerentanan utama.** CSRF (token/SameSite cookie), XSS (enkode + CSP, tanpa `innerHTML`/`dangerouslySetInnerHTML`), SSRF (allowlist host + blok IP privat/link-local), SQLi & command injection (query berparameter, `execFile`/`spawn` array argumen).
6. **Rahasia tidak pernah menetap di kode.** Simpan di secret manager/env terinjeksi, `.env` tidak di-commit, beri rotasi terjadwal; **bila terekspos, rotasi/cabut dulu** sebelum memperbaiki riwayat (lihat `git-standards/references/safety-recovery.md`).
7. **Kriptografi modern & rantai pasok teruji.** Pakai TLS 1.2+, AES-GCM, Argon2id/bcrypt/scrypt, `crypto/rand`; hindari MD5/SHA1/DES/RC4; pin dependensi, hasilkan SBOM, dan jalankan audit CVE/secret scanning di CI.

## Workflow Standar

### 1. Inspeksi & pemodelan ancaman
Petakan aset (data PII/rahasia), titik masuk (HTTP, queue, CLI, upload), dan batas trust. Untuk fitur baru, tulis matriks STRIDE singkat: ancaman → mitigasi → pengujian yang membuktikan mitigasi.

### 2. Validasi input & query berparameter
```ts
import { z } from "zod";
const CreateUser = z.object({ email: z.string().email().max(254), name: z.string().trim().min(1).max(80) });
const input = CreateUser.parse(await req.json()); // 400 bila invalid
await db.query("INSERT INTO users (email, name) VALUES ($1, $2)", [input.email, input.name]);
```
- Di Go: `db.QueryRow("SELECT id FROM users WHERE id = $1", id)`; di Python: `cursor.execute("SELECT id FROM users WHERE id = %s", (id,))`.
- Batasi ukuran body, jumlah item, panjang string, dan laju permintaan; tolak `Content-Type` tak dikenal.

### 3. Enkode output & cegah injeksi
```jsx
// AMAN: React mengenkode teks secara default; hindari dangerouslySetInnerHTML
return <p>{user.name}</p>;
```
- Subproses: `execFile("git", ["status", safePath])` (array argumen, tanpa shell), bukan `exec("git status " + input)`.
- SSRF: validasi URL terhadap allowlist skema/host, resolusi DNS lalu blok IP loopback/private/link-local, nonaktifkan redirect otomatis atau validasi ulang tiap hop, dan beri timeout.
- CORS: allowlist origin eksplisit; **`origin: "*"` dilarang bersama `credentials: true`**.

### 4. Autentikasi, otorisasi & proteksi sesi
```ts
// Otorisasi OBJECT-LEVEL di sisi server, bukan hanya tombol di UI
const doc = await db.query("SELECT owner_id FROM docs WHERE id = $1", [req.params.id]);
if (!doc || doc.owner_id !== req.user.id) return new Response("Forbidden", { status: 403 });
```
- Hash password dengan Argon2id (bukan MD5/SHA1), bandingkan token dengan *constant-time comparison*.
- Cookie sesi: `HttpOnly`, `Secure`, `SameSite=Lax/Strict` + token CSRF untuk mutasi; token akses berumur pendek dengan rotasi refresh token.

### 5. Rahasia, kriptografi & logging aman
```ts
const key = Buffer.from(process.env.ENCRYPTION_KEY_B64!, "base64"); // dari secret manager
const cipher = crypto.createCipheriv("aes-256-gcm", key, iv);
logger.info({ requestId, userId, durationMs }, "permintaan selesai"); // tanpa token/PII
```
- Nilai rahasia dari secret manager dengan rotasi; `.gitignore` memblok `.env*`, `*.pem`, `*.key`. Bila bocor: **rotasi segera**, lalu bersihkan riwayat dengan koordinasi tim.
- Gunakan CSP, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`/frame-ancestors, HSTS, `Referrer-Policy`, dan rate limiting pada login/endpoint publik.

### 6. Rantai pasok & verifikasi
- Pin versi eksak + commit lockfile; jalankan `npm audit --omit=dev` / `govulncheck` / `pip-audit`, secret scanning, dan SBOM (`syft`/`CycloneDX`) di CI.
- Verifikasi signature artefak/container dan jalankan proses produksi sebagai non-root dengan filesystem & egress seminimal mungkin.

### 7. Verifikasi
```sh
sh .opencode/skills/appsec-standards/scripts/check-appsec.sh src/ .github/workflows/ci.yml
```
Tindak lanjuti **setiap ERROR**; ulas WARNING untuk konteks produksi. Tambahkan uji negatif (input berbahaya, authZ lintas user, SSRF, CSRF) ke dalam suite `testing-standards`.

### 8. Laporkan hasil
Ringkas ancaman yang dimitigasi, temuan checker/audit, dan risiko residual yang perlu dipantau.

## Keputusan Cepat

| Kebutuhan | Gunakan |
| --- | --- |
| Hash password | Argon2id (atau bcrypt/scrypt), bukan MD5/SHA1 |
| Enkripsi data sensitif | AES-256-GCM dengan IV unik + autentikasi |
| Token/ID keamanan | `crypto/rand` / `randomBytes` / `randomUUID`, bukan `Math.random()` |
| Input pengguna | Validasi skema (Zod/Valibot) + allowlist, tolak yang tak valid |
| Query database | Query berparameter (`$1`, `?`, `%s`), bukan konkatenasi |
| Jalankan perintah eksternal | `execFile`/`spawn` array argumen, tanpa `shell: true` |
| Tampilkan teks pengguna di UI | Enkode otomatis (`{value}`), sanitasi DOMPurify bila HTML wajib |
| Akses ke URL eksternal | Allowlist host + cek IP privat + timeout + batas redirect |
| Otorisasi resource | Cek `owner_id`/tenant di server pada tiap handler (RBAC/ABAC) |
| Rahasia | Secret manager/env + rotasi; rotasi dulu saat terekspos |
| Transport | TLS 1.2+ (HSTS di HTTP), `InsecureSkipVerify: false` |
| Header HTTP | CSP, nosniff, frame-ancestors, HSTS, rate limiting |

## Larangan Keras

- `innerHTML =`, `insertAdjacentHTML`, atau `dangerouslySetInnerHTML` dengan data yang tidak disanitasi ketat.
- `eval()`, `new Function()`, `child_process.exec`/`execSync` dengan input dinamis, atau `shell: true` tanpa kebutuhan mutlak.
- `crypto.createHash("md5"/"sha1")`, `createCipher`, DES/RC4, `InsecureSkipVerify: true`, `requests.get(..., verify=False)`, atau `http://` untuk endpoint internal/produksi.
- Konkatenasi SQL (`"SELECT ... " + input`), `cors({ origin: "*" })` bersama `credentials: true`, atau CORS wildcard untuk endpoint berbasis cookie.
- Menanam kredensial literal (AWS `AKIA...`, `ghp_...`, `sk-...`, `xox...`, PEM private key, `password: "..."`, `api_key = "..."`) atau meng-commit `.env`.
- `Math.random()` untuk token, nonce, atau ID keamanan; logging `Authorization`, `Cookie`, password, token, atau PII.
- Membocorkan `err.stack` atau detail internal ke respons klien; mengabaikan audit dependensi/kerentanan kritis.
- Memberikan izin DB, FS, atau peran IAM lebih luas dari kebutuhan; menjalankan container produksi sebagai `root`.

## Referensi

- `references/threat-modeling-and-authz.md` — STRIDE, batas trust, least privilege/zero trust, RBAC/ABAC, authN/sesi.
- `references/input-output-and-crypto.md` — validasi, output encoding, CSRF/XSS/SSRF/SQLi/command injection, kriptografi & rahasia.
- `references/supply-chain-and-hardening.md` — SBOM, audit dependensi, header keamanan, rate limiting, logging tanpa PII, rotasi rahasia.
- `scripts/check-appsec.sh` — pengecekan statis read-only (butuh `python3`).
