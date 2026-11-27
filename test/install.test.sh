#!/usr/bin/env bash
# Smoke test for install.sh. Не требует сети: работает на временном проекте.
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail() {
	echo "FAIL: $*" >&2
	exit 1
}

command -v openspec >/dev/null || fail "нужен openspec в PATH"
project="$tmp/project"
mkdir -p "$project"
(cd "$project" && openspec init --tools none --no-animation >/dev/null 2>&1 </dev/null || true)
[ -d "$project/openspec" ] || fail "openspec init не создал openspec/"

sh "$root/install.sh" "$project" >/dev/null
[ -f "$project/openspec/schemas/matt/schema.yaml" ] || fail "нет схемы matt"
[ -f "$project/openspec/schemas/matt-lite/schema.yaml" ] || fail "нет схемы matt-lite"
grep -qx "schema: matt" "$project/openspec/config.yaml" || fail "schema не matt"
(cd "$project" && openspec schema validate matt >/dev/null 2>&1) || fail "matt не валидна"
(cd "$project" && openspec schema validate matt-lite >/dev/null 2>&1) || fail "matt-lite не валидна"

# повторный запуск не перезаписывает
out=$(sh "$root/install.sh" "$project")
printf '%s' "$out" | grep -q "уже есть" || fail "повторный запуск должен пропускать схемы"

# чужой schema без --force не меняется
printf 'schema: aeca-minimal\n' >"$project/openspec/config.yaml"
out=$(sh "$root/install.sh" "$project")
printf '%s' "$out" | grep -q "оставлен как есть" || fail "должно быть предупреждение"
grep -qx "schema: aeca-minimal" "$project/openspec/config.yaml" || fail "config изменён без --force"

# с --force меняется
sh "$root/install.sh" "$project" --force >/dev/null
grep -qx "schema: matt" "$project/openspec/config.yaml" || fail "--force не обновил schema"

# dry-run ничего не пишет
project2="$tmp/project2"
mkdir -p "$project2"
(cd "$project2" && openspec init --tools none --no-animation >/dev/null 2>&1 </dev/null || true)
sh "$root/install.sh" "$project2" --dry-run >/dev/null
[ ! -d "$project2/openspec/schemas/matt" ] || fail "dry-run создал каталог"

# вне openspec-проекта — ошибка
empty="$tmp/empty"
mkdir -p "$empty"
if sh "$root/install.sh" "$empty" >/dev/null 2>&1; then
	fail "ожидалась ошибка без openspec/"
fi

echo "ok: install.sh, идемпотентность, --force, --dry-run, отказ без openspec/"
