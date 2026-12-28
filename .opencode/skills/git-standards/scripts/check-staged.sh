#!/bin/sh
# Pengecekan pra-commit read-only. Tidak mengubah working tree, index, atau riwayat.
# Pemakaian: sh check-staged.sh [path/ke/COMMIT_EDITMSG]
set -eu

issues=0
warn() { printf 'WARN: %s\n' "$1"; issues=$((issues + 1)); }
info() { printf 'INFO: %s\n' "$1"; }

info "Branch: $(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD)"
info "Staged files:"
git diff --cached --name-only --diff-filter=ACM | sed 's/^/  /'

# 1. Pola kredensial/rahasia pada baris yang ditambahkan di staged diff
# Tier A: prefiks/format kredensial spesifik — selalu dicek tanpa pengecualian.
strong='(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}|-----BEGIN (RSA |EC |OPENSSH |PGP )?PRIVATE KEY-----)'
# Tier B: heuristik key=value umum; abaikan ekspresi kode (mis. `SECRET = re.compile(`,
# `password: z.string()`) dan poin dokumentasi (`- Token: kebab-case ...`).
kv='(api[_-]?key|secret|token|password|passwd)[[:space:]]*[:=][[:space:]]*["'\'']?[A-Za-z0-9_./+-]{8,}'
added=$(git diff --cached --unified=0 | grep -E '^\+' | grep -vE '^\+\+\+' || true)
candidates=$(printf '%s\n' "$added" | grep -viE '^\+\s*[-*]\s' | grep -viE "${kv}[(]" || true)
if printf '%s\n' "$added" | grep -iE "$strong" >/dev/null || \
   printf '%s\n' "$candidates" | grep -iE "${kv}([[:space:]]|$)" >/dev/null; then
  warn "Ditemukan kemungkinan rahasia/kredensial pada staged diff. Periksa dengan: git diff --cached"
fi

# 2. File yang seharusnya tidak di-commit
if git diff --cached --name-only --diff-filter=ACM | grep -iE '(^|/)\.env(\.[^/]+)?$|(^|/)node_modules/|(^|/)(dist|build|coverage)/|\.pem$|\.key$|\.p12$' >/dev/null; then
  warn "Ditemukan file environment/kunci/artefak build pada staged changes."
fi

# 3. File besar (> 1 MiB) yang baru ditambahkan
big_files=$(git diff --cached --name-only --diff-filter=A | while IFS= read -r f; do
  [ -f "$f" ] || continue
  size=$(wc -c < "$f" | tr -d ' ')
  if [ "$size" -gt 1048576 ]; then
    printf '  %s (%s bytes)\n' "$f" "$size"
  fi
done)
if [ -n "$big_files" ]; then
  warn "Ditemukan file baru > 1 MiB:"
  printf '%s\n' "$big_files"
fi

# 4. Validasi format subject Conventional Commits bila file pesan diberikan
if [ $# -ge 1 ] && [ -f "$1" ]; then
  subject=$(grep -vE '^\s*(#|$)' "$1" | head -n 1 || true)
  if ! printf '%s' "$subject" | grep -qE '^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-z0-9][a-z0-9._/-]*\))?!?: [a-z](.*[^.])?$'; then
    warn "Subject tidak mengikuti Conventional Commits: '$subject'"
    info "Format: <type>[scope][!]: <deskripsi>  (huruf kecil, imperatif, tanpa titik akhir)"
  fi
  subject_len=$(printf '%s' "$subject" | wc -c | tr -d ' ')
  if [ "$subject_len" -gt 72 ]; then
    warn "Subject terlalu panjang: $subject_len karakter (disarankan <= 72)"
  fi
fi

if [ "$issues" -gt 0 ]; then
  printf 'FAIL: %s temuan perlu diperbaiki sebelum commit.\n' "$issues"
  exit 1
fi
printf 'OK: tidak ada temuan pada staged changes.\n'
