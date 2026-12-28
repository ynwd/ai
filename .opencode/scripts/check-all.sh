#!/bin/sh
# Jalankan checker statis pada seluruh file proyek + pemeriksaan toolchain yang tersedia.
# Read-only. Pemakaian: sh .opencode/scripts/check-all.sh [root]
set -u
root=${1:-.}
cd "$root" || exit 2

status=0
run_checker() {
  id=$1
  shift
  [ "$#" -gt 0 ] || return 0
  short=${id%-standards}
  [ "$id" = "git-standards" ] && short=staged
  [ "$id" = "react-typescript-standards" ] && short=react-ts
  script=".opencode/skills/$id/scripts/check-$short.sh"
  [ -f "$script" ] || return 0
  echo "--- $id ---"
  sh "$script" "$@" || status=1
}

files=$(find . \
  \( -path ./.git -o -path ./node_modules -o -path ./.opencode -o -path ./dist -o -path ./build -o -path ./coverage -o -path ./vendor \) -prune \
  -o -type f -print)

for id in html-standards css-standards tailwind-standards javascript-standards typescript-standards \
          react-standards react-typescript-standards nodejs-standards bun-standards golang-standards \
          database-standards devops-standards appsec-standards testing-standards \
          api-design-standards observability-standards i18n-design-system-standards \
          engineering-principles-standards; do
  case "$id" in
    html-standards) pat='\.html$' ;;
    css-standards) pat='\.css$' ;;
    tailwind-standards) pat='\.(html|jsx|tsx|js|ts|vue|svelte|css)$' ;;
    javascript-standards) pat='\.(js|mjs|cjs|jsx|ts|tsx)$' ;;
    typescript-standards) pat='\.(ts|tsx|mts|cts)$' ;;
    react-standards) pat='\.(jsx|tsx|js|ts)$' ;;
    react-typescript-standards) pat='\.(ts|tsx|mts|cts)$' ;;
    nodejs-standards) pat='\.(js|mjs|cjs|ts|mts)$' ;;
    bun-standards) pat='\.(js|mjs|cjs|jsx|ts|tsx|mts)$' ;;
    golang-standards) pat='\.go$' ;;
    database-standards) pat='\.(sql|ts|js|go)$' ;;
    devops-standards) pat='(^|/)Dockerfile(\.|$)|\.dockerfile$|\.(yml|yaml)$' ;;
    appsec-standards) pat='\.(ts|tsx|js|jsx|go|py|yml|yaml|json|sql|sh)$' ;;
    testing-standards) pat='(\.test\.|\.spec\.|_test\.go$|test_[^/]*\.py$)' ;;
    api-design-standards) pat='\.(yaml|yml|proto|ts|go)$' ;;
    observability-standards) pat='\.(ts|tsx|js|mjs|go|yaml|yml|json)$' ;;
    i18n-design-system-standards) pat='\.(tsx|jsx|ts|js|css|html|json)$' ;;
    engineering-principles-standards) pat='\.(js|mjs|cjs|jsx|ts|tsx|go|py|json)$' ;;
  esac
  # shellcheck disable=SC2086
  set -- $(printf '%s\n' "$files" | grep -Ei "$pat" | sed 's|^\./||')
  run_checker "$id" "$@"
done

if command -v gofmt >/dev/null 2>&1 && printf '%s\n' "$files" | grep -q '\.go$'; then
  echo "--- gofmt ---"
  unformatted=$(printf '%s\n' "$files" | grep '\.go$' | sed 's|^\./||' | xargs gofmt -l)
  if [ -n "$unformatted" ]; then
    echo "ERROR: file Go belum diformat:"; printf '%s\n' "$unformatted"; status=1
  else
    echo "OK: gofmt"
  fi
fi
if command -v go >/dev/null 2>&1 && [ -f go.mod ]; then
  echo "--- go vet ---"; go vet ./... || status=1
fi
if [ -f package.json ] && command -v npx >/dev/null 2>&1; then
  echo "--- tsc --noEmit ---"; npx tsc --noEmit || status=1
fi

if [ "$status" -eq 0 ]; then echo "SEMUA CHECKER LOLOS."; else echo "ADA CHECKER GAGAL."; fi
exit "$status"
