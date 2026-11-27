# Источники и атрибуция

Код и тексты Expec написаны заново. Ни один файл из перечисленных проектов не
скопирован и не вендорится. Ссылки ниже нужны, чтобы было видно, откуда взяты
идеи, и чтобы читатель мог сверить подходы.

| Проект | Лицензия | Что взято по смыслу |
|---|---|---|
| [psm8/openspec-mattpocock-bridge](https://github.com/psm8/openspec-mattpocock-bridge) | Apache-2.0 | Две схемы вместо одной, грилл до письма, порядок установки. Отличие: спеки остаются в `openspec/specs/`, поэтому нет своего мержа, отпечатков историй и линта |
| [mattpocock/skills](https://github.com/mattpocock/skills) | MIT | Метод, на который ссылаются схемы: `grilling`, `domain-modeling`, `tdd`, `code-review`. Скиллы ставятся отдельно и здесь не вендорятся |
| [Fission-AI/OpenSpec](https://github.com/Fission-AI/OpenSpec) | MIT | Движок: артефакты, дельты, статусы, архив |
| [obra/superpowers](https://github.com/obra/superpowers) | MIT | Отдельные приёмы дисциплины исполнения: изоляция работы, свежий контекст на задачу, проверка перед словом «готово» |
| [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) | MIT | Приёмы диагностики и планки качества, разобранные в `docs/skills-audit.md` |
| [intent-driven-dev/intent-driven-template](https://github.com/intent-driven-dev/intent-driven-template) | MIT | Идея ADR как долговечной памяти рядом со спеками, разобрана в `docs/skills-audit.md` |

Оценки «взять / адаптировать / отложить» для каждого источника — в
[аудите](docs/skills-audit.md).
