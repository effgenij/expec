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

# Отдельный HOME для проверки глобальных скиллов: на машине разработчика они
# есть, и тест не должен от них зависеть.
fake_home="$tmp/home"
mkdir -p "$fake_home"
run() { EXpec_HOME="$fake_home" sh "$root/install.sh" "$@"; }

new_project() {
	local dir=$1
	mkdir -p "$dir"
	(cd "$dir" && openspec init --tools none --no-animation >/dev/null 2>&1 </dev/null) || true
	[ -d "$dir/openspec" ] || fail "openspec init не создал openspec/ в $dir"
}

fill_global_skills() {
	local dir=$1
	shift
	for s in "$@"; do
		mkdir -p "$dir/$s"
		echo x >"$dir/$s/SKILL.md"
	done
}

required="grilling domain-modeling tdd code-review"

# --- установка схем ---
project="$tmp/project"
new_project "$project"
run "$project" --no-skills >/dev/null
[ -f "$project/openspec/schemas/matt/schema.yaml" ] || fail "нет схемы matt"
[ -f "$project/openspec/schemas/matt-lite/schema.yaml" ] || fail "нет схемы matt-lite"
grep -qx "schema: matt" "$project/openspec/config.yaml" || fail "schema не matt"
(cd "$project" && openspec schema validate matt >/dev/null 2>&1) || fail "matt не валидна"
(cd "$project" && openspec schema validate matt-lite >/dev/null 2>&1) || fail "matt-lite не валидна"

# --- идемпотентность ---
out=$(run "$project" --no-skills)
printf '%s' "$out" | grep -q "уже есть" || fail "повторный запуск должен пропускать схемы"

# --- чужая схема без --force не меняется ---
printf 'schema: my-custom\n' >"$project/openspec/config.yaml"
out=$(run "$project" --no-skills)
printf '%s' "$out" | grep -q "оставлен как есть" || fail "должно быть предупреждение"
grep -qx "schema: my-custom" "$project/openspec/config.yaml" || fail "config изменён без --force"

run "$project" --force --no-skills >/dev/null
grep -qx "schema: matt" "$project/openspec/config.yaml" || fail "--force не обновил schema"

# --- dry-run ничего не пишет ---
project2="$tmp/project2"
new_project "$project2"
run "$project2" --dry-run >/dev/null
[ ! -d "$project2/openspec/schemas/matt" ] || fail "dry-run создал каталог"

# --- вне openspec-проекта ошибка ---
empty="$tmp/empty"
mkdir -p "$empty"
if run "$empty" --no-skills >/dev/null 2>&1; then
	fail "ожидалась ошибка без openspec/"
fi

# --- скиллов нет: ошибка и подсказка ---
out=$(run "$project" 2>&1) && fail "ожидалась ошибка без скиллов Matt"
printf '%s' "$out" | grep -q "Нет обязательных скиллов" || fail "нет сообщения о скиллах"
printf '%s' "$out" | grep -q "npx skills@1.9.0 add mattpocock/skills" || fail "нет команды установки"

# --- частично: глобальные найдены, остальных нет ---
fill_global_skills "$fake_home/.agents/skills" grilling domain-modeling
out=$(run "$project" 2>&1) && fail "ожидалась ошибка: tdd и code-review не найдены"
printf '%s' "$out" | grep -q "✓ grilling — ~/.agents/skills" || fail "глобальный скилл не найден"
printf '%s' "$out" | grep -q "x tdd" || fail "отсутствующий скилл не отмечен"

# --- путь pi учитывается ---
fill_global_skills "$fake_home/.pi/agent/skills" tdd code-review
out=$(run "$project" 2>&1) || fail "со всеми обязательными скиллами должно быть успешно"
printf '%s' "$out" | grep -q "✓ tdd — ~/.pi/agent/skills" || fail "путь pi не найден"

# --- проектные скиллы и симлинки считаются ---
rm -rf "$fake_home/.agents/skills" "$fake_home/.pi"
mkdir -p "$project/.agents/skills"
for s in $required; do
	mkdir -p "$tmp/real/$s"
	echo x >"$tmp/real/$s/SKILL.md"
	ln -s "$tmp/real/$s" "$project/.agents/skills/$s"
done
out=$(run "$project" 2>&1) || fail "проектные скиллы через симлинк не найдены"
printf '%s' "$out" | grep -q "✓ tdd — .agents/skills" || fail "проектный путь не найден"

# --- --check без схем ---
project3="$tmp/project3"
new_project "$project3"
out=$(run "$project3" --check --no-skills 2>&1) && fail "ожидалась ошибка: схем нет"
printf '%s' "$out" | grep -q "нет схемы" || fail "--check должен сообщить об отсутствии схем"

# --- --check на готовом проекте проходит ---
run "$project3" --no-skills >/dev/null
rm -rf "$project3/.agents/skills"
run "$project3" --check --no-skills >/dev/null || fail "--check на готовом проекте должен проходить"

echo "ok: установка, идемпотентность, --force, --dry-run, отказ без openspec/, проверка скиллов, --check"
