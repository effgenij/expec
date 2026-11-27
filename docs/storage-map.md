# Что где хранить

Карта знаний репозитория: слой, дом, кто пишет, чем проверяется. Подходит для
одиночного проекта; для метарепозитория отличия помечены отдельно.

## Три правила

1. **У знания один дом.** Дубликат — это дрейф: две копии расходятся, и агент
   читает ту, что ближе.
2. **ИИ-артефакты живут только в корне метарепозитория.** В `repos/*` и их
   worktree — никогда, даже ignored: `AGENTS*`, `SPEC*`, `DESIGN.md`,
   `CONTEXT.md`, `.scratch`, `.agents`, `.claude`, `.pi`. В обычном проекте
   корень один, и правило сводится к «не плодить копии».
3. **Durable и disposable различаются.** Change — временный: после архива он
   история. Долговечны только спека поведения, ADR, глоссарий, стандарты.

## Карта

| Слой | Где | Кто пишет | Чем проверяется |
|---|---|---|---|
| Правила агента, навигация | `AGENTS.md` | человек | `agnix --strict` |
| Раскладка, контур, worktrees, тулинг | `docs/agents/*.md` | человек | `rumdl` |
| Словарь терминов | `GLOSSARY.md` | агент во время грилла (`domain-modeling`), человек поправляет | `rumdl` |
| Стандарты кода и UI | `CODING_STANDARDS.md`, `DESIGN.md`, `docs/standards/*.md` | человек | `ast-grep`, `rumdl` |
| Продуктовый контекст | `docs/products/*.md` | человек | — |
| **Поведение системы** | `openspec/specs/<capability>/spec.md` | только архив, слиянием дельт | `openspec validate --all --strict` |
| План работы | `openspec/changes/<id>/{proposal,specs,design,tasks}.md` | скиллы `openspec-propose` по схеме `matt` | `openspec validate` |
| История работы | `openspec/changes/archive/<дата>-<id>/` | `openspec archive` | не должно оставаться несинхронизированных change |
| Долговечные решения | `docs/adr/<продукт>/NNNN-*.md` | `domain-modeling` точечно, с согласия человека | три условия ниже |
| Отклонённые предложения, исследования | `docs/archive/*.md`, `docs/research/*.md` | человек | `rumdl` |
| Evidence проверок | `docs/reports/<change-id>/` | воркер и QA | ссылка из change |
| Вход из трекера | внешний трекер (Redmine, GitHub) + `docs/reports/tickets-*` | человек, агент читает | ссылка, не копия текста |
| Интеграционные контракты | `docs/standards/integration-contracts.md` | человек и грилл | — |
| Владение и ревьюеры | `docs/agents/ownership.md` | человек | — |
| Базовая линия по продуктам | `docs/agents/baseline.md` | человек | — |
| Проектные скиллы | `.agents/skills/<имя>/SKILL.md` | человек | `skills-lock.json` |
| Инструменты и версии | `mise.toml`, `mise.lock` | человек | `mise run check` |
| Проверки кодом | `ast-grep/`, `mise-tasks/`, `hk.pkl`, CI | человек | сами себя |
| Черновики работы | `.scratch/` | агент | не коммитится |
| Передачи между сессиями | `docs/transfers/` | агент | срок хранения |

Полужирным — то, что OpenSpec теперь ведёт сам; руками туда писать нельзя,
кроме осознанной правки спеки.

## Три дома для «почему»

«Почему так» — самое частое место дублей. Разделение:

| Дом | Что там | Когда появляется |
|---|---|---|
| `openspec/changes/archive/` | История конкретной работы: предложение, дельты, дизайн, задачи | при архиве change |
| `docs/adr/<продукт>/` | Решение, которое дорого отменить, неочевидно без контекста и является настоящим компромиссом | во время грилла, точечно |
| `docs/archive/` | Предложения, которые рассмотрели и не приняли | по решению человека |

Правило: дома ссылаются друг на друга, но не пересказывают. В `design.md`
решение с ADR упоминается одной строкой: `<решение>. See ADR-NNNN`.

## Что не хранить

- Секреты, токены, приватные ключи, значения переменных CI.
- Тексты тикетов целиком — ссылка вместо копии.
- Второй экземпляр спеки (например, `docs/specs/*` рядом с `openspec/specs/*`).
- ИИ-артефакты в `repos/*` и их worktree.
- Вендоренные доки чужих инструментов.
- CI-логи, скриншоты и отчёты без срока хранения — ссылка на прогон.
- Сгенерированный код и артефакты сборки.

## Установка в репозиторий

```sh
# 1. Версия CLI: одна, из mise, без копии в npm -g
mise use npm:@fission-ai/openspec@2.2.0
openspec --version                 # ожидаем 2.2.0

# 2. Инициализация: скиллы в репозитории, а не на машине
openspec init --tools agents,pi --scope project --language ru --no-animation

# 3. Схемы Expec
cp -R <expec>/schemas/matt <expec>/schemas/matt-lite openspec/schemas/
openspec schema validate matt && openspec schema validate matt-lite

# 4. Схема по умолчанию
#    в openspec/config.yaml: schema: matt
#    в context: карта репозитория и правила хранения из этого файла

# 5. Проверка
openspec schemas                   # видны matt и matt-lite
openspec validate --all
openspec instructions proposal --schema matt --json | head -20
```

Что важно знать:

- `openspec init` не перезаписывает существующий `config.yaml`, но проверь
  после него строку `schema:` — она могла остаться прежней.
- `--tools agents,pi` ставит общий набор в `.agents/skills/` (профиль `core`:
  `openspec`, `propose`, `explore`, `apply-change`, `archive-change`,
  `sync-specs`). Остальные воркфлоу добавляются `openspec config profile`.
- Повторный `cp -R` схем перезаписывает каталоги `matt*` — это нормально,
  остальные схемы не затрагиваются.
- Откат: удалить `openspec/schemas/matt*`, вернуть `schema:` и выполнить
  `openspec update`.

## Другая машина

С чужого диска ничего копировать не нужно: схемы лежат в git проекта, скиллы ставятся командами. Предусловия: Node ≥ 22.12, доступ к git-ремоуту, `mise` (если проект его использует).

| Шаг | Команда | Проверка |
|---|---|---|
| 1. Клон проекта | `git clone <репо>` | `ls openspec/schemas` — видны `matt` и `matt-lite` |
| 2. CLI OpenSpec | `mise install` (версия из `mise.toml`) или `npm i -g @fission-ai/openspec@2.2.0` | `openspec --version` → `2.2.0` |
| 3. Скиллы OpenSpec | `openspec update` или `openspec init --tools agents,pi --scope project --language ru` | `ls .agents/skills \| grep openspec` |
| 4. Скиллы Matt | `npx skills@1.9.0 add mattpocock/skills -s grilling domain-modeling tdd code-review to-tickets implement diagnosing-bugs setup-matt-pocock-skills -a claude-code codex -g -y` | `npx skills list` |
| 5. Проектные скиллы | `npx skills update` (восстанавливает по `skills-lock.json`) | `git status` без новых файлов |
| 6. Проверки | `openspec validate --all && mise run check` | 0 failed |

**Глобально или в проект.** Инженерные скиллы Matt — глобально (`-g`): одна установка на машину, видят все проекты. Продуктовые скиллы (`redmine-cli`, `add-ast-grep-rule`, `commit-style`) — в проект с пином в `skills-lock.json`, как уже сделано: lock хранит source, commit и hash, поэтому повторный `add` идемпотентен, а `update` поднимает версии осознанно.

**Почему схемы лежат в репозитории, а не в пакете.** Их немного и они текстовые: обновление идёт обычным merge request, видно в диффе, не требует npm-публикации. Отдельный пакет с `init` нужен, когда проектов или машин станет несколько и захочется одну команду вместо копирования каталога.

Важно: чтобы шаг 1 работал, каталоги `openspec/schemas/matt*` должны быть **закоммичены**. Пока они untracked, на другой машине их не будет.

**Зависимость от скиллов Matt.** Схемы `matt` и `matt-lite` в инструкциях вызывают `grilling`, `domain-modeling`, `tdd`, `code-review`. Без них OpenSpec отработает, но агент будет ссылаться на несуществующие скиллы, поэтому шаг 4 обязателен.

## Что уже сделано в `aeca-meta-front`

- `mise.toml`: `npm:@fission-ai/openspec` 1.16.1 → 2.2.0, `mise.lock`
  обновлён; глобальная копия 1.4.1 из `npm -g` удалена, глобально стоит 2.2.0.
- `openspec init --tools agents,pi --scope project --language ru`: 6 скиллов в
  `.agents/skills/`, включая роутер `openspec`.
- `openspec/config.yaml`: `schema: matt`, ru-контекст сохранён.
- `openspec/schemas/{matt,matt-lite}`.
- Проверки: `openspec validate --all` — 2 passed; существующий change остался
  на своей схеме.
- Остался мусор: `.openspec-store/store.yaml` от store-модели, CLI 2.2.0 его не
  видит. Удалить отдельным коммитом.

## Открытые вопросы

1. **Когда baseline.** `docs/agents/contour.md` считает baseline наступившим
   после QA и продуктового коммита; в `docs/workflow-design.md` — после мержа.
   Выбрать одно и записать в оба файла.
2. **Где evidence.** `docs/reports/<change-id>/` или каталог рядом с change.
3. **Контракты интеграции.** Отдельный файл в `docs/standards/` или capability
   `integration/*` в спеках.
4. **Глоссарий.** Один корневой `GLOSSARY.md` или по контексту на продукт
   через `GLOSSARY-MAP.md`.
