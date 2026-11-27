# Expec

Рабочий процесс поверх [OpenSpec](https://github.com/Fission-AI/OpenSpec) 2.x со
скиллами [Matt Pocock](https://github.com/mattpocock/skills): маршрут выбирается по
размеру задачи, спеки поведения живут в `openspec/specs/`, дельты сливает штатный
архив.

Версия **0.1.0**. Идея двух схем и порядок установки взяты у
[psm8/openspec-mattpocock-bridge](https://github.com/psm8/openspec-mattpocock-bridge),
но без живых спек в отдельном каталоге: у OpenSpec своя живая спека — это и есть
`openspec/specs/`, поэтому своего мержа, отпечатков историй и линта здесь нет.

## Что даёт

- **Два маршрута схемами:** `matt-lite` для мелкой фичи, `matt` для большой.
  Оба начинаются с грилла, поэтому намерение согласуется до кода.
- **Дельта-модель без форков:** архив OpenSpec сам вливает изменения в спеки.
- **ADR не артефакт:** `domain-modeling` пишет его в `docs/adr/` в момент, когда
  решение созрело, и только если оно трудно отменить, неочевидно и является
  настоящим компромиссом.
- **Дисциплина на задачу:** изоляция, TDD там, где меняется поведение, ревью
  диффа, коммит после проверки. Push и PR — по разрешению, мерж — отдельно.
- **Карта хранения:** [docs/storage-map.md](docs/storage-map.md) — что где лежит
  и что не хранить, в том числе для метарепозитория.
- **Инструкция после установки:** [docs/usage.md](docs/usage.md) — что печатать,
  что отвечает агент, где смотреть состояние, как продолжить в другой сессии.

## Требования

- OpenSpec **2.x** (`openspec --version`); на 1.x схемы валидны, но гайденс и
  профили отличаются.
- Node.js **≥ 22.12** (нужен OpenSpec).
- Скиллы Matt Pocock — их вызывают инструкции схем, см. шаг 3 ниже.

## Установка

```sh
cd <проект>
openspec init --tools agents,pi --scope project --language ru
curl -fsSL https://raw.githubusercontent.com/effgenij/expec/main/install.sh | sh
```

Из клона, без сети:

```sh
git clone https://github.com/effgenij/expec
./expec/install.sh /path/to/project
```

Установщик:

1. Копирует схемы `matt` и `matt-lite` в `openspec/schemas/`.
2. Ставит `schema: matt` в `openspec/config.yaml`, если там пусто или стоит
   штатная `spec-driven`. Чужую схему не меняет без `--force`.
3. Проверяет обе схемы через `openspec schema validate`.
4. Печатает следующие шаги.

Флаги:

| Флаг | Что делает |
|---|---|
| `--dry-run` | показать план, ничего не менять |
| `--force` | перезаписать схемы и `schema:` в config.yaml |
| `--check` | только проверка: схемы, `config.yaml`, скиллы Matt; ничего не пишет |
| `--no-skills` | пропустить проверку скиллов |
| `--version`, `--help` | версия и справка |

**Проверка скиллов.** После установки (и по `--check`) скрипт ищет скиллы Matt во
всех местах, где они могут лежать, — проектные `.agents/skills`, `.claude/skills`,
`.codex/skills`, `.cursor/skills`, `.pi/skills` и глобальные `~/.agents/skills`,
`~/.claude/skills`, `~/.codex/skills`, `~/.cursor/skills`, `~/.pi/agent/skills`.
Симлинки учитываются. Отсутствие обязательного скилла (`grilling`,
`domain-modeling`, `tdd`, `code-review`) — ошибка с кодом 1 и готовой командой
установки. `to-tickets`, `implement`, `diagnosing-bugs`,
`setup-matt-pocock-skills` проверяются как необязательные. Глобальный каталог
можно подменить переменной `EXpec_HOME` — это нужно тестам и CI.

**Шаг 3 — скиллы Matt.** Без них агент будет ссылаться на несуществующие скиллы:

```sh
npx skills@1.9.0 add mattpocock/skills \
  -s grilling domain-modeling tdd code-review to-tickets implement \
     diagnosing-bugs setup-matt-pocock-skills -a claude-code codex -g -y
```

## Маршруты

| Ситуация | Что делать | Артефакты |
|---|---|---|
| Опечатка, текст, локальный конфиг | правим и проверяем | нет |
| Понятный баг | воспроизвести, RED → фикс → GREEN | нет |
| Неясный, плавающий, перф | `diagnosing-bugs` → TDD | нет |
| Мелкая фича, меняющая поведение | `matt-lite` | `proposal`, дельта, `tasks` |
| Большая фича, контракт, миграция | `matt` | `proposal`, дельты, `design`, `tasks` |

Эскалация из короткого маршрута в полный — правка `schema:` в `.openspec.yaml`,
change не пересоздаётся.

## Как идёт change

```text
грилл → proposal → дельты в specs → design (только matt) → tasks → СТОП
     → явное «давай» → apply: изоляция, TDD, ревью, коммит → PR → мерж → архив
```

## Чего Expec не делает

- Не заменяет OpenSpec и не ведёт второй список стадий или задач.
- Не держит свой формат спек и свой мерж.
- Не правит код продуктов в метарепозитории: код меняют отдельные сессии в
  рабочем дереве продукта.
- Не коммитит и не пушит без разрешения.
- Не ставит и не обновляет скиллы Matt за вас.

## Структура

```text
expec/
├── install.sh            установщик
├── VERSION               0.1.0
├── schemas/
│   ├── matt/             полный маршрут
│   └── matt-lite/        короткий маршрут
├── test/install.test.sh  смоук-тест установщика
├── docs/                 решения, исследование, карта хранения, аудит скиллов
├── GLOSSARY.md           термины процесса
└── _typos.toml
```

## Разработка

- `main` — релиз, `develop` — работа. Стабильные точки помечаются тегом.
- Версия в `VERSION`, история в [CHANGELOG.md](CHANGELOG.md).
- Проверка: `bash test/install.test.sh` (нужен `openspec` в PATH, сеть не нужна).

## Лицензия

MIT, см. [LICENSE](LICENSE) и [CREDITS.md](CREDITS.md).
