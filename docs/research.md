# Исследование: OpenSpec + pi + Orca, лучшие практики skills-репозиториев

Актуальные решения — в [дизайн-заметках](workflow-design.md). Каталог всех скиллов, скриптов и хуков четырёх источников со сравнением по этапам — в [аудите](skills-audit.md). Уточнение к черновым выводам ниже: `ORCA_STRUCTURED_SESSION=1` не доказывает режим Pi или поддержку RPC-диалогов в Orca-чате. Установленный OpenSpec 1.4.1 документирует `--tools pi`, но не `--tools agents`.

Дата: ноябрь 2026. Метод: клонировал репозитории (`--depth 1`), прочитал docs/ и исходники
адаптеров; npm-манифесты пакетов; локальные `docs/` pi 1.6.1; проверил состояние своей машины.

## 0. Что уже есть на этой машине (важно для дизайна)

| Факт | Значение |
|---|---|
| `openspec --version` | **1.4.1** — мультирепо-модель через `openspec workspace`, `context-store`, `initiative` + схема `workspace-planning`; в 2.x это переименовано/упрощено в `store` + `worksets` |
| Пользовательские схемы | `~/.local/share/openspec/schemas/{simple,feature}` уже написаны |
| `openspec schemas --json` | `simple` (specs→tasks), `feature` (brainstorm→proposal→design→adr→specs→tasks→plan→apply→verify→finalize), `spec-driven`, `workspace-planning` |
| pi | 1.6.1, локальные расширения `~/.pi/agent/extensions/{orca-agent-status,orca-prefill,orca-titlebar-spinner,herdr-*}.ts` |
| Orca | `ORCA_STRUCTURED_SESSION=1`, `ORCA_CHAT_SCRATCH_DIR` задан → pi работает в **RPC**, не в TUI |

То есть половина замысла уже сделана вручную: две схемы с Superpowers-интеграцией внутри.
Расширение должно их **использовать и автоматизировать выбор**, а не заново описывать процесс.

---

## 1. OpenSpec: как устроен

- Репо: https://github.com/Fission-AI/OpenSpec (ветка main = 2.2.0)
- npm: `@fission-ai/openspec`

### Две половины (главная ментальная модель)

`docs/how-commands-work.md`: CLI (`openspec ...`, терминал) — движок правил; `/opsx:*`
в чате — «руль», файлы skills/prompts, которые генерирует `openspec init`. Один процесс,
два места запуска. Для расширения это значит: **вся логика уже есть в CLI**, расширению
не нужно парсить markdown — нужно вызывать CLI и подавать результат в контекст.

### Структура

```text
openspec/
├── config.yaml         # schema, context, rules.<artifact>, operations.apply/archive.guidance
├── schemas/<name>/     # schema.yaml + templates/  (кастомные воркфлоу)
├── specs/<capability>/spec.md      # текущая правда
└── changes/<change>/               # proposal / specs / design / tasks + .openspec.yaml
    └── archive/YYYY-MM-DD-<name>/
```

- **Delta specs**: `## ADDED / MODIFIED / REMOVED / RENAMED Requirements`, сценарии строго
  `#### Scenario:` (+SHALL/MUST). `docs/concepts.md`.
- **Artifacts = DAG**: `proposal → {specs, design} → tasks`; `requires` — «enablers, not gates».
  Схема объявляет `id`, `generates`, `template`, `instruction`, `requires`; плюс `apply.requires/tracks`.
- **Progressive rigor**: Lite spec по умолчанию, Full — для рискованных; `skip_specs: true`
  в `.openspec.yaml` для изменений без изменения поведения (рефактор, docs, tooling) —
  `openspec validate` иначе ругается на ноль дельт. Это официальный механизм «не усложнять мелочь».
- **Archive** вливает дельты в `specs/` и уносит папку в `archive/`.

### Agent contract (JSON) — то, на что опирается расширение

`docs/agent-contract.md` (сверен с `src/`):

| Команда | Что даёт |
|---|---|
| `openspec status --change <id> --json` | `artifacts[{id,status:done/skipped/ready/blocked,requires,missingDeps}]`, `isPlanningComplete`, `applyRequires`, `nextSteps[]`, `actionContext` |
| `openspec status --all --json` | то же по всем активным изменениям |
| `openspec instructions <artifact> --change <id> --json` | `instruction`, `template`, `dependencies[]`, `unlocks[]`, `context`, `rules`, `planningHome.root` |
| `openspec instructions apply --change <id> --json` | `contextFiles`, `progress`, `tasks[{id,description,done}]`, `state: blocked/all_done/ready` |
| `openspec instructions archive --change <id> --json` | только `context`/`operationGuidance` (read-only) |
| `openspec list --json` / `--specs` | изменения со счётчиком задач; инвентарь capability |
| `openspec validate --json` | `items[].valid/issues`, exit 1 при провале |
| `openspec new change <name> --json` / `archive <name> --json` | `change{id,path,schema}`, `archive{archivedAs,specsUpdated,warnings}` |
| `openspec schemas --json` | список схем (bare array) |
| `openspec context --json` | `root{path,source,role}` + `members` (stores) |

Инварианты: ровно один JSON в stdout, «человеческий» вывод в stderr, exit 1 + `status:[diagnostic]`
на ошибках, диагностики имеют `{severity, code, message, target?, fix?}`.

### pi уже поддержан официально

- `docs/supported-tools.md:97`: `Pi (pi)` → `.pi/skills/openspec-*/SKILL.md` + `.pi/prompts/opsx-<id>.md`.
- `src/core/command-generation/adapters/pi.ts`: frontmatter только `description`, имя команды —
  имя файла (`opsx-propose.md` → `/opsx-propose`), в тело инжектится `**Provided arguments**: $@`.

Следствие: **`openspec init --tools pi` уже даёт рабочие `/opsx-*`.** Расширение не должно
дублировать эти файлы (pi-openspec-x именно ловит конфликт и просит удалить статические
`.pi/skills/openspec-*`, иначе двойное объявление перекрывает друг друга).

### Skills-набор OpenSpec (13 шт., `skills/`)

`openspec-explore`, `-new-change`, `-propose`, `-continue-change`, `-ff-change`, `-apply-change`,
`-update-change`, `-verify-change`, `-sync-specs`, `-archive-change`, `-bulk-archive-change`,
`-onboard`, `openspec` (роутер). Профили: `core` (explore/propose/apply/update/sync/archive)
и `expanded`. `openspec config profile` + `openspec update`.

### Кастомные и community-схемы

- `openspec schema init|fork|validate|which`; user-level `~/.local/share/openspec/schemas/`.
- Community-каталог (`docs/customization.md`, конец): **`intent-driven`** (ADR + change-local
  review manifest), **`superpowers-bridge`** (OpenSpec-артефакты + исполнение через Superpowers:
  brainstorm → proposal → specs → tasks → plan → verify → retrospective), **`anvil`**
  (TDD + adversarial review, `VERDICT:` гейт), **`epic-driven`**, `nanopm`, `ml-research`, `e2e-runbooks`.

Это прямое доказательство, что задуманная связка уже существует в виде схем — можно
стартовать с форка `superpowers-bridge`/`intent-driven`, а не писать с нуля.

---

## 2. Экосистема pi-пакетов вокруг OpenSpec (что и как они делают)

| Пакет | Механика (главное) | Что забирать |
|---|---|---|
| [`@aemonge-dev/pi-openspec-gate`](https://pi.dev/packages/@aemonge-dev/pi-openspec-gate) (eospec, 1.18) | **Watcher**: перехватывает каждый мутирующий tool call и раскладывает в 4 корзины — allowed-by-path (`openspec/**`, `docs/**`, `skills/**`), attributed (есть `openspec/.focus` → пишет «receipt» tool·paths·UTC в `.ledger`), declared (человек произносит фразу «skip the spec» → одна голая мутация + долговая строка в `openspec/bare-work.md`), refused (stop + точные лекарства). Плюс CLI `eospec new/focus/approve/close`, схема `micro` с одним `plan.md` (7 секций) и `x-`-тегами, которые движок исполняет как гейты. `approve`/`close` — human-only verbs, никакой tool call не может их назвать | Гейт «до approve — только планирование», `.focus` как «комната», ledger как аудит, `x-`-теги в `schema.yaml` как данные для гейтов, «declared» дверь для быстрых правок |
| [`@xzzpig/pi-openspec-x`](https://pi.dev/packages/@xzzpig/pi-openspec-x) (0.2.3) | Две рельсы. Официальная: при старте сессии генерирует `openspec-*` скиллы **из установленного CLI** (`--version`/`schemas --json`/`templates --json`), кеширует по версии в `<agentDir>/cache/…`, набор скиллов **заморожен на сессию** (ради prompt-cache). Усиленная: `/opsx:plan` (sandbox-profile, запись только в `openspec/**`, gap-analysis субагент, plan-review ревьюер с `OKAY/ITERATE/REJECT`, блокирующий диалог approve, JSONL-лог гейтов) и `/opsx:implement` (`--direct`/`--agent`, воркеры, **hard gate**: нельзя `update_goal_task status=complete` без принятого отчёта воркера) | Динамическая генерация скиллов из CLI + версионный кеш; sandbox-profile как способ ограничить запись; append-only JSONL как аудит гейтов; «нельзя закрыть задачу без отчёта» |
| [`@genee/omp-opsx-addon`](https://pi.dev/packages/@genee/omp-opsx-addon) (0.23) | Оркестратор: главный агент делегирует 4 роли (`coder`/`planner`/`code-reviewer`/`proposal-reviewer`), `.omp/agents/*.md` + общий протокол-скилл через `autoloadSkills`; `opsx.yml` (глобальный + проектный) с model-routing по tier'ам; scratchpad с матрицей прав по ролям | Разделение ролей planner/reviewer; конфиг `opsx.yml` с override-семантикой; правило «официальные скиллы писаны для главной сессии — субагенту применимы только определения процесса, не `ask the user`» |
| [`pi-openspec-status`](https://pi.dev/packages/pi-openspec-status) (1.0) | TUI-виджет над редактором: одно/много изменений, `●/○/◌` статусы артефактов, прогресс-бар задач; обновление по событиям (+debounce 500 ms), `Ctrl+Alt+O` — диалог; graceful «CLI not found» | Готовый образец: как читать `status --json`, дебаунс, деградация. **В Orca-чате виджет не покажется** (TUI-only) |
| [`@specpow/framework`](https://pi.dev/packages/@specpow/framework) / `respecpow` (0.9) | «OpenSpec = делать правильные вещи, Superpowers = делать вещи правильно»: OpenSpec-граф артефактов + Superpowers SDD/TDD/5-раундовый review, ledger, review packets; 2 режима apply (свой TypeScript-движок через claude CLI / host-driven через нативные субагенты); 23 CLI-команды с `--json` | Формулировка разделения ответственности; dual-mode apply (свой движок vs host-driven) как явный выбор; review packet |

---

## 2.5 Кто уже скрещивает OpenSpec с этими коллекциями

**Позиции авторов.** Matt закрыл [issue #1146](https://github.com/mattpocock/skills/issues/1146): «no plans for an OpenSpec integration: the skills stay tool-agnostic text, and wiring them into a specific workflow layer … is the right place for it». Addy в [issue #166](https://github.com/addyosmani/agent-skills/issues/166) отвечает то же: «they should coexist fine», его spec-скилл — процесс, формат остаётся за OpenSpec. То есть мост живёт снаружи, в схеме или скилле, и это именно то место, где мы работаем.

**Matt Pocock × OpenSpec:**

| Проект | Подход |
|---|---|
| [psm8/openspec-mattpocock-bridge](https://github.com/psm8/openspec-mattpocock-bridge) (Apache-2.0, ноябрь 2026) | Схемы `matt` и `matt-lite` поверх штатных `/openspec-*`: grilling и domain-modeling → `to-tickets` → `tdd` и `code-review` на тикет. Архив вливает дельты в `docs/specs/` (golden files), пишет `GLOSSARY.md` и `docs/adr/`, затем удаляет change. Требует OpenSpec 2.x |
| [AlanSquid/agent-workflow](https://github.com/AlanSquid/agent-workflow) | OpenSpec как каркас, дисциплина Matt — через `rules` в `openspec/config.yaml` для артефактов и через `AGENTS.md` для apply. Честно фиксирует границу: `rules.apply` игнорируется, `/opsx:apply` сам TDD не требует |
| [shaokeyibb/hikarilan-skills](https://github.com/shaokeyibb/hikarilan-skills) → `matt-skills-on-openspec` | Скилл-маппинг: какой скилл Matt в какой артефакт или `/opsx`-команду, плюс гейт «нужен ли change вообще» (меняется ли смысл SHALL/MUST), и трекером считаются сами `openspec/changes/` |
| [devos-ing/omni-skills](https://github.com/devos-ing/omni-skills) → `openspec-delivery` (152★) | Оркестрация: `opsx`-артефакты → явное одобрение `proposal.md` → `codebase-design` → `to-tickets` → одобрение набора тикетов → `implement` только при явном праве на коммит, иначе `tdd` без коммита → `code-review` → архив по одобрению |
| [AnthonyCareExpert/grill-driven](https://github.com/AnthonyCareExpert/grill-driven) (архив) | Grill-first схема: техника делегируется скиллам Matt, схема держит только контракт capability, формат дельт и чекбоксы |
| [Nebuless/openspec-schemas](https://github.com/Nebuless/openspec-schemas) → `intent-driven-superpowers` | Одна схема на двоих: артефакты OpenSpec + дисциплина Superpowers и Matt |
| [@zw-team/claude-config](https://www.npmjs.com/package/@zw-team/claude-config) | `/opsx:coding-matt` и скилл `opsx-coding-matt`: замкнутый цикл plan/worktree/этапы/ревью на скиллах Matt вместо Superpowers |
| [dadiogaosai/gogodev](https://github.com/dadiogaosai/gogodev) | Тонкий плагин-клей для Claude Code и Codex: «процесс Matt, артефакты OpenSpec» |

**Addy Osmani × OpenSpec:** готовой схемы или моста нет. Есть [dkpapadopoulos/auto-claude-skills](https://github.com/dkpapadopoulos/auto-claude-skills), где через собственный OpenSpec change `adopt-addy-mechanics` берут отдельные механики, а плагин Addy как зависимость отвергают: `using-agent-skills` — конкурирующий роутер, около 18 из 24 скиллов дублируют своё. Плюс сравнительные подборки: `ValorVie/custom-skills`, `robmab/one-agent-harness`, `moovaio/sdd-toolkit`.

**Техническая граница, подтверждённая и в коде, и у AlanSquid.** `rules` в `openspec/config.yaml` выбираются по `artifactId` (`dist/core/artifact-graph/instruction-loader.js`), а `apply` не артефакт: в 1.4.1 ключа `operations` нет вовсе. Значит дисциплину apply, ревью и архива несут наши скиллы, а `rules` годятся только для proposal/specs/design/adr/tasks. `operations.apply.guidance` — только 2.x.

**Что взять, а что нет:** идея golden-файлов в `docs/specs/` (psm8) нам не подходит — источником правды остаются `openspec/specs/`, иначе теряется архивная механика. Полезны: гейт «меняется ли SHALL/MUST» и таблица «скилл → артефакт» (shaokeyibb), явные approval-гейты и запрет коммита без разрешения (omni-skills), подтверждение, что дисциплина apply живёт в скилле/AGENTS.md, а не в `rules`.

---

## 3. Три источника практик

### 3.1 obra/superpowers — https://github.com/obra/superpowers

Философия: набор composable skills + бутстрап, который заставляет агента ими пользоваться.

Ключевой файл `skills/using-superpowers/SKILL.md`: «если есть хоть 1% шанс, что скилл
применим — ты ОБЯЗАН его вызвать», таблица «Red Flags» (самооправдания вида «это же просто
вопрос»), «process skills first, then implementation skills».

Практики, которые стоит взять:

- `brainstorming` — обязателен до любой творческой работы (spec из диалога, кусками, с подписью).
- `writing-plans` — план «для энтузиаста-джуна без вкуса»: какие файлы, какие имена/сигнатуры,
  какие значения из спеки, какой тест доказывает каждый шаг; шаг = одно проверяемое действие.
- `subagent-driven-development` / `executing-plans` — исполнение плана субагентами с ревью.
- `test-driven-development`, `systematic-debugging`, `verification-before-completion`
  («нельзя говорить *готово*, не запустив проверку»), `requesting/receiving-code-review`,
  `finishing-a-development-branch`, `using-git-worktrees`.

**Как это ставится в pi** (это самый важный технический образец):

```json
// package.json
{ "keywords": ["pi-package"],
  "pi": { "extensions": ["./.pi/extensions/superpowers.ts"], "skills": ["./skills"] } }
```

`.pi/extensions/superpowers.ts` ~120 строк: на `session_start`/`session_compact` ставит флаг,
и на **каждом** событии `context` подмешивает бутстрап-сообщение в запрос (не в историю),
проверяя маркер, чтобы не дублировать, и вставляя после `compactionSummary`. Плюс
`piToolMapping()` — текстом объясняет модели, что в pi нет `Skill`/`Task`/`TodoWrite`,
а есть `read`, `bash`, `pi-subagents`, todo-инструмент. Дешёвый и надёжный способ
«включить режим» без правки системного промпта.

### 3.2 mattpocock/skills — https://github.com/mattpocock/skills

Категории `engineering/`, `productivity/`, `misc/`, `in-progress/`. Что релевантно:

- `productivity/grilling` (и обёртка `grill-me` с `disable-model-invocation: true`):
  интервью как **design tree**, «frontier» = вопросы, чьи предпосылки уже решены; раунд =
  все вопросы frontier сразу, каждый с рекомендацией; факты добывает агент субагентом,
  а не спрашивает у человека; сессия кончается, когда frontier пуст.
- `engineering/implement-spec`: тикеты = **task graph с блокировками**, а не список шагов;
  всегда есть frontier готовых тикетов; интеграционная ветка, имплементер-субагент на тикет
  в своём worktree, отдельный merger-субагент; общение через **context pointers** (спека,
  тикеты, коммиты), а не пересказ.
- `engineering/review`, `codebase-design`, `domain-modeling`, `diagnosing-bugs`, `pr`,
  `writing-for-agents` (как писать инструкции для агента: пиши для агента, не для человека).

### 3.3 addyosmani/agent-skills — https://github.com/addyosmani/agent-skills

Структура: 26 скиллов + 5 субагентов (`code-reviewer`, `security-auditor`, `test-engineer`,
`accessibility-auditor`, `web-performance-auditor`) + `commands/*.toml` (Gemini-CLI-стиль).

- `using-agent-skills` — **мета-скилл-роутер**: дерево «что пришло → какой скилл»
  (`нет понимания → interview-me`, `новая фича → spec-driven-development`,
  `нет планки качества → constraint-driven-development`, `есть спека → planning-and-task-breakdown`,
  `кодинг → incremental-implementation`, `сломалось → debugging-and-error-recovery`, …)
  + «Core Operating Behaviors» (озвучивай допущения, не поднимай планку тихо).
- `constraint-driven-development` — письменный `CONSTRAINTS.md` с числами; следит за диффом,
  который **тихо ослабляет планку** (`@ts-ignore`, `eslint-disable`, скипнутые/удалённые тесты,
  вырезанные ассерты, заглушки, снижённые пороги). Плюс `Floor` — разумные дефолты, когда
  у пользователя нет чисел.
- `doubt-driven-development` — «свежий контекст, настроенный опровергать» для любого
  нетривиального решения (ветвление, пересечение границ модулей, необратимый blast radius);
  есть список «когда НЕ надо» (механика, однозначная инструкция, одна строка).
- `spec-driven-development` — SPEC.md + **delta spec** (`SPEC-<slug>.md`) при изменении
  существующей спеки; `commands/spec.toml` — готовый prompt с обеими ветками.

Это ровно та пара «маленькое vs большое», которую просил пользователь: constraint/doubt —
дешёвые проверки, spec-driven — тяжёлая артиллерия.

### 3.4 intent-driven-dev/intent-driven-template — https://github.com/intent-driven-dev/intent-driven-template

Шаблон-надстройка над OpenSpec (2.0): `proposal → specs → design → adr → tasks`, общий `.agents/`
для нескольких CLI, бандл `intent-driven` схемы, «openspec git discipline» (планирование
коммитится в `main` до apply; имплементация — до archive).

Что внутри (стоит переиспользовать как источник скиллов):

- `spec-as-source`, `gherkin-authoring`, `acceptance-test-authoring` (+ готовые раннеры
  Python behave / JS cucumber и `extract_gherkin` из OpenSpec-дельт!), `adversarial-authoring`
  + субагенты `adversarial-author`/`adversarial-reviewer`, `glossary`, `c4-diagrams`,
  `architectural-decision-records` (шаблоны Nygard/MADR/minimal/Y-statement), `test-driven-development`,
  `grill-me`, `openspec-git-discipline`, `openspec-bulk-apply-change`.
- Субагенты `senior-dev` / `senior-qa` и маршрутизация через `context` в `openspec/config.yaml`.

Это готовый «слой качества» к OpenSpec: Gherkin-сценарии → реальные приёмочные тесты,
ADR как долговременная память, glossary как общий язык.

---

## 4. Точки расширения pi (что технически доступно)

`~/.pi/agent/install/.../docs/extensions.md`, `packages.md`, `skills.md`,
`prompt-templates.md`, `rpc-extension-ui.md`.

| Возможность | API | Для чего в этой задаче |
|---|---|---|
| Пакет-поставка | `package.json` → `pi: { extensions, skills, prompts }`, keyword `pi-package`; `pi install npm:…` | Один пакет: расширение + скиллы стадий + промпт-шаблоны команд |
| Инъекция контекста | событие `context` (в запрос, не в историю) + маркер | «Текущая стадия OpenSpec и следующий шаг» в каждом запросе (образец: superpowers.ts) |
| Правка промпта на ход | `before_agent_start` (`systemPromptOptions.sections`, `.promptGuidelines`, `.skills`) | Включить режим планирования без замены всего промпта |
| Гейт на мутации | `tool_call` → `{block:true, reason}`; `event.input` мутабелен | «До approve пишем только в `openspec/**`» (образец: eospec) |
| Свои инструменты | `pi.registerTool` (+ `isToolCallEventType`) | `openspec_next`, `openspec_status`, `openspec_decide_schema` |
| Команды | `pi.registerCommand(name, {handler, completion})`; промпт-шаблоны `/name`; скиллы `/skill:name` | `/opsx-*` (уже генерятся CLI), плюс свои `/spec …` |
| Завершение хода | `agent_before_settle` (можно `continue:true`), `agent_settled`, `turn_end` | «Задачи отмечены? спека обновлена? — проверь до финального ответа» |
| UI | `ctx.mode`: `tui` / `rpc` / `json` / `print`; `ctx.hasUI`; диалоги `select/confirm/input/editor` работают и в RPC | approve-диалог работает в Orca-чате; `setWidget`/`custom()` — **только TUI** |
| Статус в Orca | Orca сам ставит managed-расширения (`// @orca-managed-pi-extension`), они постят хуки в `/hook/pi`; `ORCA_CHAT_SCRATCH_DIR` включает скилл `orca-chat-visuals` (HTML-визуал прямо в чате) | Индикатор стадии в Orca: либо `ctx.ui.setStatus` (RPC — fire-and-forget, клиент может проигнорировать), либо HTML-визуал в чате |
| Orca-плагин (другая поверхность) | `orca-plugin-authoring`: declarative / trusted-worker, панели, palette commands, `contributes.events` (workspace/agent status), `contributes.hooks` (можно менять/отклонять запуск агента и промпт), statusBarItems | Настоящий UI-дашборд стадий **внутри Orca**, если понадобится; тяжелее, отдельный манифест |

Ограничения, которые надо помнить: в RPC (`ctx.mode==="rpc"`) `custom()` → `undefined`,
`setWidget/setFooter/setHeader/pasteToEditor` — no-op, `getAllThemes()` → `[]`.
Значит один код должен иметь TUI-ветку и RPC-ветку, и «источник правды» — текст в чате
(сообщение/команда), а не виджет.

---

## 5. Что уже покрыто, а где реально нужен новый код

| Нужно | Есть из коробки | Чего нет |
|---|---|---|
| Формализовать большую фичу | схема `feature`/`spec-driven` + `openspec instructions … --json` | — |
| Не усложнять мелочь | `simple`, `skip_specs: true`, `spec-driven` с пропуском `design` | **автоматического решения «какая схема»** — сейчас это делает человек флагом `--schema` |
| Быстрый багфикс | нет отдельной схемы; eospec «declared» дверь | **схемы/ветки `fix`** (specs-не-нужны, tasks+test-first) и правила «когда багфикс вырастает в фичу» |
| Двигаться по стадиям | `status --json` → `artifacts[].status=ready`, `nextSteps[]`; `instructions <artifact>` | «прилипания» стадии к сессии: после каждого хода подсказка «следующий артефакт / можно apply» |
| Гейт «не кодить до плана» | — | перехват `tool_call` + путь-скоуп (eospec) |
| «Какой инструмент нужен» | скиллы-роутеры (`using-agent-skills`, `openspec`) | **роутер под мой набор**: grill / doubt-review / TDD / ADR / acceptance-tests — по типу изменения и риску |
| Видимость | TUI-виджет (pi-openspec-status) | в Orca-чате: компактный статус в ответе/HTML-визуал |
| Аудит | `archive` + `changes/archive/**` | ledger гейтов/receipt'ов, если хочется строгости |

---

## 6. Варианты архитектуры (не выбор — материал для решения)

**A. Тонкий роутер стадий (наименьший код).**
Пакет: 3–4 скилла (`opsx-stage-router`, `opsx-small-change`, `opsx-bugfix`, `opsx-review-gate`)
+ расширение на 200–300 строк: на `session_start`/`before_agent_start` дергает
`openspec status --all --json` и `openspec list --specs --json`, инжектит в `context` строку
«активное изменение / артефакт `ready` / следующий шаг», плюс команда `/spec <описание>` →
классификация размера (fix / small / feature) → `openspec new change --schema …`.
Использует уже существующие `simple`/`feature`. Гейтов на запись нет.
*Плюсы:* мало кода, работает и в консоли, и в Orca-чате (только текст/диалоги).
*Минусы:* дисциплина держится на промпте, а не на запрете.

**B. A + гейт на мутации (eospec-стиль).**
Добавить `tool_call`-перехват: пока `openspec status` не показывает `isPlanningComplete=false`
(или пока нет approve), писать можно только в `openspec/**`, `docs/**`; отказ — с точной
инструкцией и «фразой-дверью» для быстрого фикса. Approve — human-only: диалог `ctx.ui.confirm`
(работает в RPC) + запись `.openspec.yaml`/ledger. Задачи закрываются только вместе с
прогоном проверок (`agent_before_settle` с `continue:true`).
*Плюсы:* реально не даёт «сразу кодить»; в Orca-чате работает (confirm есть в RPC).
*Минусы:* риск раздражать; нужен аккуратный список «разрешённых путей» и режим off.

**C. B + субагентные роли (planner / reviewer) и plan-review гейт.**
Как pi-openspec-x: `/opsx-plan` в sandbox-профиле (запись только `openspec/**`),
субагент gap-analysis, субагент plan-review с вердиктом, лог гейтов в JSONL.
*Плюсы:* качество плана до кода.
*Минусы:* зависит от `pi-subagents`/sandbox; больше кода; в Orca-чате роли надо явно
показывать в тексте.

**D. Orca-плагин для дашборда стадий.**
Отдельный `orca-plugin` (панель/statusBarItem, `contributes.events`), читает
`openspec status --all --json`. *Плюсы:* настоящий UI там, где пользователь живёт.
*Минусы:* вторая кодовая база, второй формат; не работает в консольном клиенте.

Ортогонально: `intent-driven`-слой качества (Gherkin-спеки → приёмочные тесты, ADR,
glossary, adversarial review) — берётся как скиллы, а не как код.

---

## 6.5 Режим Б: метарепозиторий (`ai-metarepo`)

Репо: https://github.com/hexlet-boilerplates/ai-metarepo (клон прочитан целиком).

### Как он устроен

```text
ai-metarepo/          git метарепозитория
├── AGENTS.md         правила для агента (+ навигационная таблица)
├── GLOSSARY.md CODING_STANDARDS.md
├── docs/agents/      подробные правила (раскладка, worktrees, tooling, настройки агента)
├── docs/adr/         ADR, действующие на все клоны
├── specs/            общие спеки-контракты (требование + причина + способ проверки)
├── ast-grep/         правила, которые проверяются кодом (+ тесты)
├── mise-tasks/       setup·clone·pull·status·check·lint·worktree·agent
└── repos/            клоны (в .gitignore), у каждого свой git и свой AGENTS.md
```

Что важно знать до дизайна (это уже зафиксированные инварианты репозитория):

- **Git — внутри клона**: `git -C repos/<имя> …`; перед правкой `git branch --show-current` и
  `git pull --rebase --autostash` в каждом затрагиваемом репозитории.
- **Коммит — только по явному подтверждению**, push — отдельным запросом; сообщение Conventional
  Commits, scope = имя шаблона (`fix(nodejs-package): …`).
- **Параллельные задачи — в worktrees**: `mise run worktree <repo> <branch>` создаёт
  `.worktrees/<repo>-<branch>` внутри метарепозитория (намеренно внутри: тогда агент, запущенный
  там, поднимается по каталогам до `AGENTS.md` корня).
- **Проверка кодом**: `mise run check` = тесты правил ast-grep + `ast-grep scan --no-ignore parent`
  по клонам + контракт из `specs/` (напр. «в каждом шаблоне есть `make install`»). Плюс
  `mise run lint` (rumdl, typos, jactionlint, agnix).
- **Спека без проверки не считается фактом** — в `specs/README.md` это правило записано прямо.
- **Агент запускается из корня**, `mise run agent` сейчас запускает именно `claude --add-dir
  repos/*` (для загрузки скиллов клонов). Для pi эта задача не адаптирована.

### Почему `openspec workspace` в этом случае не нужен

`workspace`/`store` решают одну задачу: **планирование отдельно от кода**, когда артефакты лежат
в отдельном репозитории и несколько кодовых репо должны их шейрить (`--store <id>`, `--link`,
`relink`, `doctor`, `context-store`, `initiative`). У тебя артефакты и так живут в одном месте —
в корне метарепозитория. Значит `openspec/` в корне метарепо — это **обычный
single-repo setup**, и вся механика ссылок/сторов/докторов лишняя.

Что даёт `workspace` по сути и как это получить бесплатно:

| Что даёт workspace | Чем заменяется |
|---|---|
| Реестр связанных репозиториев и `doctor` | `[bootstrap.repos]` в `mise.toml` + `mise run clone` + `mise doctor project` — уже есть |
| Секция `Affected Areas` в proposal | та же секция в `proposal.md`, это просто текст; путь не важен |
| `specs/<area-or-repo>/<capability>/spec.md` | **вложенные capability-пути работают и в `spec-driven`** (`user-auth` или `identity/user-auth` — документированный пример) |
| `actionContext.allowedEditRoots` → гейт по областям | расширение читает `Affected Areas` из `proposal.md` активного изменения и держит гейт по путям (`repos/<x>/**`) — 10 строк вместо CLI-модели |
| Открыть агента в воркспейсе | `mise run agent` / обычный запуск pi из корня |

Итого: `openspec init --tools …` в корне метарепо, `openspec/` рядом с `specs/`, `ast-grep/`,
`docs/`; области — соглашением в `proposal.md` + гейтом в расширении. Модель `workspace`
держать в голове как запасной вариант, если когда-нибудь артефакты уедут в отдельный репо.

Про `--tools`: в метарепо уже есть `.agents/skills` (общий каталог для Claude/Codex/pi),
поэтому `--tools agents` лучше, чем `--tools pi` — одни и те же `openspec-*` скиллы увидят
все агенты, а pi читает `.agents/skills` нативно.

### Трения, которые придётся решить

| Трение | Суть | Варианты |
|---|---|---|
| Два `specs/` | В метарепо `specs/` = контракты с проверками (требование+причина+проверка). В OpenSpec `openspec/specs/` = поведение (requirement+scenario) | (а) `openspec/specs/` — поведение, корневой `specs/` — контракты с проверкой; (б) перенести всё в `openspec/specs/` и добавить в шаблон секцию «Как проверяется»; (в) не заводить OpenSpec в метарепо, только в клонах |
| Владелец worktree | `mise run worktree` уже есть; Orca тоже создаёт worktrees | (а) планирование/правила — worktree метарепо, правки — mise-worktree клона; (б) всё через Orca (`orca worktree create --agent pi`); (в) mise для клонов, Orca только для чатов |
| Где живёт изменение | 17 клонов, каждый со своим git; `repos/` в `.gitignore` | план — в метарепо (`openspec/changes/…`), код — в клонах; артефакты клонов в метарепо не коммитятся |
| Верификация | `mise run check` — реальная проверка, но по всем клонам и медленно | в `tasks.md` каждая задача называет узкую проверку (`ast-grep scan repos/<x>`, тесты клона), а группа — `mise run check` |
| Запуск агента | `mise run agent` заточен под `claude --add-dir` | добавить задачу `agent-pi` (или пусть расширение само подмешивает карту клонов в контекст) |

### Что в этом режиме делает расширение

1. Резолвит роль каталога (одиночный репозиторий / корень метарепо / клон внутри `repos/`) и
   подмешивает это в `context`: «ты в корне метарепо, правки — только в объявленных областях».
2. Читает `proposal.md → Affected Areas` и держит **гейт по путям**: вне объявленных областей —
   только чтение (или явная фраза-дверь).
3. Гигиена git по каждому затронутому клону: напоминание/проверка `pull --rebase --autostash`
   до правки, `git -C repos/<x>`, Conventional Commits со scope.
4. Статус по нескольким областям: какие клоны тронуты, где остались незакоммиченные правки
   (аналог `mise run status`, но в контексте изменения).

---

## 6.6 Hermes как оркестратор, pi как исполнитель

- Репо: https://github.com/NousResearch/hermes-agent, доки: https://hermes-agent.nousresearch.com/docs
- Python-агент от Nous Research: TUI + десктоп + IDE/мессенджеры, `~/.hermes/` (`config.yaml`,
  `SOUL.md`, `memories/`, `skills/`, `sessions/`), скилл = `SKILL.md` и автоматически слэш-команда.
- Скиллы: `hermes skills list`, проект-локальные — через `skills.external_dirs` в `config.yaml`
  (именно так OpenSpec предлагает подключать `.hermes/skills/openspec-*`);
  плагины: `hermes plugins install owner/repo --enable` (портативные Agent Plugins v1 + stdio MCP).
- Субагенты: встроенный `delegate_task` (свой контекст, свой терминал, наружу только summary).
- Уже есть готовые скиллы-«вёл-другой-CLI»: `skills/autonomous-ai-agents/{claude-code,codex,opencode,hermes-agent}`.
  Канон там такой: **Mode 1 print** (`claude -p '<task>'`, без диалогов, лучший путь для автоматизации)
  и **Mode 2 tmux PTY** (многошаговая сессия, разбор диалогов через `tmux send-keys`/`capture-pane`).

### Два реальных моста Hermes → pi

1. **Subprocess (просто, работает всегда).** Из `terminal`-тула Hermes:
   `pi -p '<task>'` — печатает финальный текст и выходит; либо `pi --mode json '<task>'` — JSONL-события
   для разбора прогресса; `pi --mode rpc` — если нужен долгий диалог по протоколу.
   Аналог Mode 1/2 из скилла `claude-code`; для pi нужен свой скилл `pi-orchestration`
   (в стиле существующих: требования, `pi --version`, деградации, что делать с trust-промптом).
2. **Через Orca (нативно, если работа идёт в Orca).** `orca agent installed --json` на этой машине
   знает **и `pi` (default), и `hermes`** → `orca worktree create --name <t> --agent pi --prompt '<brief>' --json`
   поднимает pi как сессию Orca (чат или терминал по настройке пользователя, `--surface chat|terminal`
   для разового выбора). Дальше — шина Orca: `orca orchestration send --to <handle>
   --type question|dispatch|merge_ready|handoff`, `orca orchestration check --wait`,
   `orca worktree ps --agent-wait --json`. Full handoff заканчивается на доставке промпта,
   supervised orchestration — на `check --wait`.

### Что это значит для расширения

- Тот же пакет должен работать **без диалогов**: в `pi -p` — `ctx.mode="print"`, `ctx.hasUI=false`
  (в RPC у Orca — `ctx.mode="rpc"`, `hasUI=true`, диалоги живы). Значит approve-гейт не может
  быть только диалогом: нужен режим «гейт по путям + внешний approve» (файл/CLI-команда, как
  `eospec approve`), иначе Hermes-ветка упрётся в блокировку.
- Статус должен быть машиночитаемым: короткий блок в ответе + `--json`-совместимый инструмент
  (`openspec_status`), чтобы Hermes читал это как данные, а не парсил прозу.
- Project trust: при запуске pi в незнакомом каталоге (клон, worktree) сработает
  `defaultProjectTrust` (`~/.pi/agent/trust.json`, `settings.defaultProjectTrust`, по умолчанию «ask»);
  в `-p` промпта нет — нужен заранее сохранённый trust или `defaultProjectTrust: "always"` там, где это безопасно.
- Не плодить двух оркестраторов: либо Hermes рулит через `orca orchestration` (тогда pi-сессии — воркеры
  Orca и видны в UI), либо Hermes рулит напрямую через `pi -p` (тогда Orca только как рабочее место).
  Смешивать оба в одном сценарии — источник двойных запусков.

---

## 7. Открытые вопросы к решению перед дизайном

1. **Границы «маленького».** Три класса (`fix` / `small` / `feature`) или два? Кто решает —
   эвристика расширения (по диффу/описанию) или всегда спрашиваем диалогом?
2. **Гейт: запрет или напоминание.** Блокировать запись вне `openspec/**` до approve
   (B) или только подсказывать (A)? Нужна ли «фраза-дверь» для срочных правок?
3. **Схемы: свои или community.** Форк `superpowers-bridge`/`intent-driven` + локальные
   `simple`/`feature` — или единая новая схема с тремя «толщинами»?
4. **Совместимость с `openspec init --tools pi`.** Расширение берёт скиллы из CLI динамически
   (pi-openspec-x) или мы поставляем свои и просим убрать статические `.pi/skills/openspec-*`?
5. **Orca.** Достаточно текста+диалогов в чате (работает везде), или нужен отдельный
   orca-плагин с панелью стадий?
6. **Локальная версия CLI 1.4.1 vs 2.2.0.** Апгрейд (`store`, `doctor`, `workspace*` → другие
   команды) или фиксируемся на 1.4.1-контракте? От этого зависит набор вызываемых JSON-команд.
7. **Метарепо: два `specs/`.** `openspec/specs/` — поведение (requirement+scenario), корневой
   `specs/` — контракты с проверкой (требование+причина+как проверяется). Соседние каталоги,
   перенос или отказ от OpenSpec-спек в метарепо?
8. **Метарепо: владелец worktree.** `mise run worktree` (уже есть, `.worktrees/` внутри метарепо)
   или `orca worktree create` (даёт агент-сессию и чат)? Кто из них источник истины при параллельных задачах?
9. **Области: откуда берутся.** `Affected Areas` пишет человек/модель в `proposal.md`, или
   расширение выводит их из диффа и задач и просит подтвердить?
9. **Hermes: кто оркестратор.** Hermes дёргает `pi -p` напрямую, или Hermes рулит через
   `orca orchestration` + pi-сессии как воркеры Orca? От этого зависит, нужен ли режим внешнего
   approve (файл/CLI) вместо диалога.
10. **Один пакет или три.** Логика одна на оба режима работы и оба оркестратора — или
    отдельные пакеты/скиллы `opsx-solo` и `opsx-metarepo` (проще объяснять модели, дороже в поддержке)?

---

## 8. Ссылки (собрано в одном месте)

OpenSpec: [repo](https://github.com/Fission-AI/OpenSpec) ·
[concepts](https://github.com/Fission-AI/OpenSpec/blob/main/docs/concepts.md) ·
[agent contract](https://github.com/Fission-AI/OpenSpec/blob/main/docs/agent-contract.md) ·
[workflows](https://github.com/Fission-AI/OpenSpec/blob/main/docs/workflows.md) ·
[customization/schemas](https://github.com/Fission-AI/OpenSpec/blob/main/docs/customization.md) ·
[supported tools (pi)](https://github.com/Fission-AI/OpenSpec/blob/main/docs/supported-tools.md) ·
[how commands work](https://github.com/Fission-AI/OpenSpec/blob/main/docs/how-commands-work.md) ·
[pi adapter](https://github.com/Fission-AI/OpenSpec/blob/main/src/core/command-generation/adapters/pi.ts) ·
[docs site](https://openspec.dev/docs)

Community-схемы: [intent-driven](https://github.com/intent-driven-dev/openspec-schemas/tree/main/openspec/schemas/intent-driven) ·
[superpowers-bridge](https://github.com/JiangWay/openspec-schemas/tree/main/superpowers-bridge) ·
[anvil](https://github.com/jikkujoyce/openspec-schemas/tree/main/schemas/anvil) ·
[epic-driven](https://github.com/IvanFeric/openspec-epic-driven)

pi-пакеты: [gate/eospec](https://pi.dev/packages/@aemonge-dev/pi-openspec-gate) ·
[x](https://pi.dev/packages/@xzzpig/pi-openspec-x) ·
[omp-opsx-addon](https://pi.dev/packages/@genee/omp-opsx-addon) ·
[status](https://pi.dev/packages/pi-openspec-status) ·
[specpow](https://pi.dev/packages/@specpow/framework) ·
[respecpow](https://pi.dev/packages/respecpow)

Практики: [obra/superpowers](https://github.com/obra/superpowers) ·
[mattpocock/skills](https://github.com/mattpocock/skills) ·
[addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) ·
[intent-driven-template](https://github.com/intent-driven-dev/intent-driven-template)

pi: `docs/extensions.md`, `packages.md`, `skills.md`, `prompt-templates.md`,
`rpc-extension-ui.md` в `~/.pi/agent/install/releases/1.6.1/node_modules/@earendil-works/pi-coding-agent/docs/`

Orca: `orca skills get orca-plugin-authoring`, `orca skills get orca-cli`,
`orca agent-context --json`, `orca agent installed --json`, `orca artifacts --help`

Метарепо: https://github.com/hexlet-boilerplates/ai-metarepo — `AGENTS.md`,
`docs/agents/repository-layout.md`, `docs/agents/worktrees.md`, `specs/README.md`, `mise-tasks/`

Hermes: [repo](https://github.com/NousResearch/hermes-agent) ·
[docs](https://hermes-agent.nousresearch.com/docs) ·
[delegation](https://hermes-agent.nousresearch.com/docs/guides/delegation-patterns) ·
[toolsets](https://hermes-agent.nousresearch.com/docs/reference/toolsets-reference) ·
[build a plugin](https://hermes-agent.nousresearch.com/docs/guides/build-a-hermes-plugin) ·
эталонный скилл-делегат:
[`skills/autonomous-ai-agents/claude-code/SKILL.md`](https://github.com/NousResearch/hermes-agent/blob/main/skills/autonomous-ai-agents/claude-code/SKILL.md)

OpenSpec мультирепо: `docs-lab/multi-repo/stores.md`, `docs-lab/multi-repo/worksets.md`,
`docs/stores-beta/` в репозитории; в 1.4.1 — `openspec workspace --help`,
`schemas/workspace-planning/schema.yaml` в установленном пакете.
