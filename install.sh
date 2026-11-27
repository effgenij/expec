#!/bin/sh
# Expec installer: copies the matt and matt-lite schemas into an OpenSpec project.
#
#   ./install.sh [target]        from a clone
#   sh -c "$(curl -fsSL <raw-url>)"  from the network (uses the tarball of $EXpec_REF)
#
# Flags: --dry-run, --force, --help, --version
set -eu

VERSION_FILE="VERSION"
SCHEMAS="matt matt-lite"
REPO="${EXpec_REPO:-effgenij/expec}"

# Скиллы, которые вызывают инструкции схем. Первые четыре обязательны.
SKILLS_REQUIRED="grilling domain-modeling tdd code-review"
SKILLS_OPTIONAL="to-tickets implement diagnosing-bugs setup-matt-pocock-skills"

# Где скиллы могут лежать: проектные пути относительно каталога, глобальные
# относительно $HOME. Каталог может быть симлинком на другой — это нормально.
SKILL_DIRS_PROJECT=".agents/skills .claude/skills .codex/skills .cursor/skills .pi/skills"
SKILL_DIRS_GLOBAL=".agents/skills .claude/skills .codex/skills .cursor/skills .pi/agent/skills"
# Домашний каталог для глобальных проверок. Переопределяется в тестах и CI.
HOME_DIR="${EXpec_HOME:-$HOME}"

usage() {
	cat <<'EOF'
Использование: install.sh [каталог] [--dry-run] [--force]

  каталог     корень проекта с уже созданным openspec/ (по умолчанию .)
  --dry-run   показать, что будет сделано, ничего не менять
  --force     перезаписать уже существующие каталоги схем
  --check     только проверить: схемы, config.yaml, скиллы Matt
  --no-skills пропустить проверку скиллов Matt
  --version   напечатать версию Expec
  --help      эта справка

Требуется OpenSpec 2.x: сначала выполните `openspec init` в проекте.
EOF
}

target="."
dry_run=0
force=0
check_only=0
skip_skills=0
for arg in "$@"; do
	case "$arg" in
	--dry-run) dry_run=1 ;;
	--force) force=1 ;;
	--check) check_only=1 ;;
	--no-skills) skip_skills=1 ;;
	-h | --help)
		usage
		exit 0
		;;
	--version)
		cat "$(dirname -- "$0")/$VERSION_FILE" 2>/dev/null || echo "unknown"
		exit 0
		;;
	-*) echo "Неизвестный флаг: $arg" >&2; usage >&2; exit 2 ;;
	*) target="$arg" ;;
	esac
done

# Источник схем: каталог рядом со скриптом или тарбол из репозитория.
if [ -f "$0" ]; then
	src=$(cd -- "$(dirname -- "$0")" && pwd)
else
	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	ref="${EXpec_REF:-main}"
	echo "Скачиваю $REPO@$ref..."
	curl -fsSL "https://github.com/$REPO/archive/refs/heads/$ref.tar.gz" |
		tar -xz -C "$tmp" --strip-components=1
	src="$tmp"
fi

version=$(cat "$src/$VERSION_FILE" 2>/dev/null || echo "unknown")

[ -d "$target" ] || {
	echo "Каталог не найден: $target" >&2
	exit 1
}
target=$(cd -- "$target" && pwd)

if [ ! -d "$target/openspec" ]; then
	echo "Нет $target/openspec — сначала выполните 'openspec init' в проекте." >&2
	exit 1
fi

if command -v openspec >/dev/null 2>&1; then
	os_version=$(openspec --version 2>/dev/null || echo "?")
	case "$os_version" in
	1.*) echo "Внимание: OpenSpec $os_version. Expec проверен на 2.x." >&2 ;;
	esac
else
	echo "Внимание: CLI openspec не найден, схемы не будут проверены." >&2
fi

echo "Expec $version → $target"

if [ "$check_only" -eq 0 ]; then
	mkdir -p "$target/openspec/schemas"

	for schema in $SCHEMAS; do
		dest="$target/openspec/schemas/$schema"
		if [ -e "$dest" ] && [ "$force" -eq 0 ]; then
			echo "  = $schema уже есть, пропускаю (--force чтобы перезаписать)"
			continue
		fi
		if [ "$dry_run" -eq 1 ]; then
			echo "  + $schema"
		else
			rm -rf "$dest"
			cp -R "$src/schemas/$schema" "$dest"
			echo "  + $schema"
		fi
	done
fi

if [ "$check_only" -eq 0 ]; then
	config="$target/openspec/config.yaml"
	if [ -f "$config" ]; then
		current=$(sed -n 's/^schema:[[:space:]]*//p' "$config" | head -1)
		if [ "$current" = "matt" ]; then
			echo "  = config.yaml: schema уже matt"
		elif [ "$force" -eq 1 ] || [ -z "$current" ] || [ "$current" = "spec-driven" ]; then
			if [ "$dry_run" -eq 1 ]; then
				echo "  * config.yaml: schema: ${current:-<нет>} → matt"
			else
				if [ -n "$current" ]; then
					sed -i.bak "s/^schema:.*/schema: matt/" "$config" && rm -f "$config.bak"
				else
					printf 'schema: matt\n' | cat - "$config" >"$config.tmp" && mv "$config.tmp" "$config"
				fi
				echo "  * config.yaml: schema → matt"
			fi
		else
			echo "  ! config.yaml: schema: $current оставлен как есть. Нужен matt — поставьте сами или повторите с --force"
		fi
	else
		if [ "$dry_run" -eq 1 ]; then
			echo "  + config.yaml (schema: matt)"
		else
			printf 'schema: matt\n' >"$config"
			echo "  + config.yaml (schema: matt)"
		fi
	fi

fi

# Ищет скилл в проектных и глобальных каталогах. Печатает места через пробел.
find_skill() {
	want=$1
	places=""
	for dir in $SKILL_DIRS_PROJECT; do
		[ -f "$target/$dir/$want/SKILL.md" ] && places="$places $dir"
	done
	for dir in $SKILL_DIRS_GLOBAL; do
		[ -f "$HOME_DIR/$dir/$want/SKILL.md" ] && places="$places ~/$dir"
	done
	printf '%s' "${places# }"
}

check_skills() {
	echo
	echo "Скиллы Matt Pocock:"
	missing=""
	for name in $SKILLS_REQUIRED; do
		found=$(find_skill "$name")
		if [ -n "$found" ]; then
			echo "  ✓ $name — $found"
		else
			echo "  x $name — не найден"
			missing="$missing $name"
		fi
	done
	for name in $SKILLS_OPTIONAL; do
		found=$(find_skill "$name")
		if [ -n "$found" ]; then
			echo "  · $name — $found"
		else
			echo "  · $name — нет (не обязателен)"
		fi
	done

	if [ -n "$missing" ]; then
		echo
		echo "  Нет обязательных скиллов:$missing"
		echo "  Без них схемы ссылаются на несуществующие скиллы. Поставьте:"
		echo "    npx skills@1.9.0 add mattpocock/skills \\"
		echo "      -s $SKILLS_REQUIRED $SKILLS_OPTIONAL \\"
		echo "      -a claude-code codex -g -y"
		return 1
	fi
	return 0
}

schemas_ok=1
if [ "$check_only" -eq 1 ]; then
	for schema in $SCHEMAS; do
		if [ ! -d "$target/openspec/schemas/$schema" ]; then
			echo "  x $schema — нет схемы (запустите без --check)"
			schemas_ok=0
		fi
	done
	current=$(sed -n 's/^schema:[[:space:]]*//p' "$target/openspec/config.yaml" 2>/dev/null | head -1)
	if [ "$current" = "matt" ]; then
		echo "  ✓ config.yaml: schema matt"
	else
		echo "  x config.yaml: schema: ${current:-<нет>} (нужен matt)"
		schemas_ok=0
	fi
fi

if [ "$dry_run" -eq 0 ] && command -v openspec >/dev/null 2>&1; then
	for schema in $SCHEMAS; do
		[ -d "$target/openspec/schemas/$schema" ] || continue
		if (cd "$target" && openspec schema validate "$schema" >/dev/null 2>&1); then
			echo "  ✓ $schema валидна"
		else
			echo "  x $schema не прошла валидацию, запустите 'openspec schema validate $schema'"
			schemas_ok=0
		fi
	done
fi

skills_ok=1
if [ "$skip_skills" -eq 0 ]; then
	check_skills || skills_ok=0
fi

if [ "$dry_run" -eq 0 ] && { [ "$skills_ok" -eq 0 ] || [ "$schemas_ok" -eq 0 ]; }; then
	exit 1
fi

if [ "$skills_ok" -eq 1 ]; then
	cat <<EOF

Готово. Дальше:
  1. Первый change:  /openspec-propose "<задача>"
  2. Мелкая фича:    openspec new change <имя> --schema matt-lite
  3. Что где лежит:  docs/storage-map.md
EOF
else
	cat <<EOF

Схемы на месте, но скиллов Matt не хватает — поставьте их и повторите
проверку: $0 "$target" --check
EOF
fi
