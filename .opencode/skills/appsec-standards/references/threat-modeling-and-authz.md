# Threat Modeling, Least Privilege & Otorisasi

## Pemodelan Ancaman STRIDE

Lakukan sebelum menulis kode untuk fitur yang menyentuh data sensitif, auth, pembayaran, upload, atau integrasi pihak ketiga. Petakan dulu: **aset** (kredensial, PII, token, uang), **aktor** (anonim, pengguna, admin, layanan internal), **titik masuk** (HTTP, gRPC, queue, CLI, file), dan **batas trust** (antara browser/API/DB/upstream).

| Kategori | Ancaman contoh | Mitigasi utama | Bukti pengujian |
| --- | --- | --- | --- |
| **S**poofing | Login sebagai pengguna lain, token palsu | OIDC/JWT terverifikasi, MFA, rotasi refresh token | Token rusak/expired ditolak 401 |
| **T**ampering | Ubah `user_id` di body/param, ubah harga | Validasi skema, otorisasi object-level, tanda tangan webhook | Request `owner_id` beda ditolak 403 |
| **R**epudiation | Pengguna menyangkal transaksi | Audit log immutable dengan `actorId`, `requestId`, timestamp | Log audit tersimpan tanpa field sensitif |
| **I**nformation Disclosure | Error stack, IDOR, log PII | Respons generik 5xx, redaksi log, enkripsi at-rest/in-transit | Tidak ada token/stack di respons & log |
| **D**enial of Service | Body besar, brute force, query mahal | Body/timeout/rate limit, pagination, index, circuit breaker | Request berlebih ditolak 413/429 |
| **E**levation of Privilege | Token user bisa panggil endpoint admin | RBAC/ABAC di server, default deny, cek peran per handler | User biasa ditolak pada endpoint admin |

Simpan hasilnya sebagai daftar pendek di desain/PR: ancaman → mitigasi → tes yang membuktikannya. Ulangi saat batas trust berubah (mis. menambah role, webhook baru, atau akses lintas tenant).

## Least Privilege & Zero Trust

- **Setiap permintaan diverifikasi**, termasuk yang datang dari jaringan internal: jangan menganggap VPC, IP privat, atau header internal sebagai bukti identitas.
- **Izin minimum**: peran DB terpisah untuk baca vs tulis; tidak ada akun aplikasi dengan `SUPERUSER`/`root`; kredensial IAM hanya untuk resource & aksi yang diperlukan; container `readOnlyRootFilesystem` + non-root user.
- **Waktu terbatas**: token akses berumur pendek (mis. 5–15 menit), refresh token diputar (*rotation*) dan dicabut saat dicuri; session dicabut saat logout/perubahan peran.
- **Pemisahan tenant**: sertakan `tenant_id` pada query dan kebijakan row-level security (RLS) bila multi-tenant; uji isolasi lintas tenant secara eksplisit.
- **Segmen jaringan**: egress allowlist dari layanan produksi, mTLS antar layanan bila memungkinkan, dan jangan mengekspos DB/Redis ke internet publik.

## Autentikasi (AuthN)

```ts
// Verifikasi token di middleware, lalu pasang identitas yang sudah dipercaya ke request
const claims = await verifyJwt(req.headers.get("authorization")?.replace(/^Bearer /, ""), {
  issuer: env.OIDC_ISSUER,
  audience: env.OIDC_AUDIENCE,
  algorithms: ["RS256"], // allowlist algoritma; tolak "none"/HS256 yang disalahartikan
});
req.user = { id: claims.sub, roles: claims.roles };
```

- **Password**: Argon2id dengan parameter memori/waktu sesuai kapasitas server (atau bcrypt cost ≥ 12); verifikasi memakai fungsi *constant-time* dari pustaka, bukan perbandingan `===` pada hash buatan sendiri.
- **Sesi berbasis cookie**: `HttpOnly; Secure; SameSite=Lax` (atau `Strict`), `Path=/`, masa berlaku terbatas, rotasi ID sesi setelah login dan setelah perubahan hak istimewa.
- **Token**: jangan percaya payload JWT tanpa verifikasi signature, `iss`, `aud`, `exp`, `nbf`; simpan di memori/HttpOnly cookie, bukan `localStorage` bila risiko XSS tinggi.
- **Login**: respons error generik ("email atau kata sandi salah"), rate limiting + backoff per akun/IP, hindari enumerasi akun pada endpoint reset password.
- **Webhook**: verifikasi tanda tangan HMAC atas raw body dengan *constant-time comparison* + cek timestamp untuk mencegah replay.

## Otorisasi (AuthZ): RBAC & ABAC

```ts
// RBAC: peran -> izin, dicek di sisi server
const POLICY = { viewer: ["docs:read"], editor: ["docs:read", "docs:write"], admin: ["docs:*"] } as const;
export function can(role: keyof typeof POLICY, action: string) {
  return POLICY[role].includes(action) || POLICY[role].includes("docs:*");
}

// ABAC / Object-level: kepemilikan & tenant harus dicek bersama peran
async function getDocForUser(db: DB, docId: string, user: User) {
  const row = await db.query("SELECT * FROM docs WHERE id = $1 AND tenant_id = $2", [docId, user.tenantId]);
  if (!row) throw new NotFoundError();
  if (user.role !== "admin" && row.owner_id !== user.id) throw new ForbiddenError();
  return row;
}
```

- **Default deny**: handler menolak bila tidak ada aturan yang secara eksplisit mengizinkan; jangan mengandalkan penyembunyian tombol/tautan di UI.
- Cek otorisasi **sebelum** mutasi dan sebelum mengembalikan data; untuk update/delete, sertakan predicate kepemilikan/tenant langsung di `WHERE` agar tidak ada celah TOCTOU.
- **RBAC** cocok untuk hierarki peran stabil; **ABAC** untuk kebijakan berbasis atribut (departemen, tingkat klasifikasi, jam akses, wilayah). Dokumentasikan matriks peran × aksi dan uji tiap sel yang sensitif.
- Penyesuaian peran/tenant pada token lama: simpan `token_version` atau cek peran dari DB untuk operasi istimewa agar pencabutan segera berlaku.

## Contoh: Pemodelan Ancaman Endpoint Upload

**Aset**: dokumen pengguna, kredensial penyimpanan objek, kuota akun.
**Batas trust**: browser → API → object storage → worker pemindaian.

| Ancaman STRIDE | Skenario konkret | Mitigasi | Tes pembuktian |
| --- | --- | --- | --- |
| Spoofing | Penyerang memakai sesi pengguna lain | Verifikasi sesi/OIDC + CSRF token | Cookie/CSRF salah → 401/403 |
| Tampering | File `.php` disamarkan sebagai `.png` | Cek magic bytes + nama file dari server | Upload MIME palsu ditolak 400 |
| Repudiation | Klaim tidak pernah mengunggah | Audit log `actorId`, `objectKey`, `requestId` | Baris audit tertulis tanpa PII |
| Info Disclosure | File privat diakses lewat URL publik | Bucket privat + pre-signed URL berumur pendek | URL tanpa tanda tangan → 403 |
| DoS | Upload 5 GB berulang | Batasi ukuran, kuota, & rate limit | Body > batas → 413; kelebihan kuota → 429 |
| Elevation | Path `../../config.env` | `path.resolve` + cek prefix, simpan UUID | Nama traversal ditolak |

```ts
const key = `${tenantId}/${randomUUID()}`; // nama dari server, bukan nama asli pengguna
await storage.putObject({ key, body, contentType: allowedType, acl: "private" });
```

**Aturan turunan**: jangan pernah mengembalikan path filesystem mentah ke klien; berikan ID objek atau pre-signed URL dengan TTL singkat, dan verifikasi ulang otorisasi saat mengunduh.

## Checklist Review

- [ ] Matriks STRIDE dicatat untuk perubahan yang menyentuh batas trust.
- [ ] Autentikasi memverifikasi signature/issuer/audience/exp dengan allowlist algoritma.
- [ ] Password di-hash Argon2id; token/ID memakai CSPRNG.
- [ ] Setiap handler melakukan otorisasi object-level & tenant di sisi server (default deny).
- [ ] Akun/peran/izin DB & cloud mengikuti least privilege; egress dibatasi.
- [ ] Audit log mencatat aktor & `requestId` tanpa token atau PII.
