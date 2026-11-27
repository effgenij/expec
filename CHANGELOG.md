# История версий

## 0.1.0

Первая версия: установщик и две схемы.

- `schemas/matt` — полный маршрут: `proposal` → дельты → `design` → `tasks` →
  apply. `design` требует дельты, чтобы решения опирались на согласованное
  поведение.
- `schemas/matt-lite` — короткий маршрут: `proposal` → дельты → `tasks` (одна
  задача). Эскалация в `matt` правкой `schema:` в `.openspec.yaml`.
- `install.sh` — копирует схемы, ставит `schema: matt`, валидирует; `--dry-run`,
  `--force`, работает из клона и по сети.
- `test/install.test.sh` — смоук-тест: установка, идемпотентность, `--force`,
  `--dry-run`, отказ вне openspec-проекта.
- Документы: `docs/workflow-design.md` (процесс), `docs/storage-map.md` (что где
  хранить), `docs/research.md` (исследование), `docs/skills-audit.md` (аудит 100
  скиллов и автоматизации).
