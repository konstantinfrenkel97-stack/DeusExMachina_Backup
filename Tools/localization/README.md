# Перевод игры (RU → EN, ES)

## Как устроено
- Ключ перевода — сам русский текст. Переводы лежат в `Localization/en.po` и `Localization/es.po`
  (встроенный механизм Godot, подключены в `project.godot`).
- В коде текст для игрока — через `Tr.t("…")`; текст из ресурсов — `get_display_name()` /
  `Localization.text_from(ресурс, "поле")`. Переводится в момент показа.
- **Логика от языка не зависит.** Способности, заклинания, бойцы, предметы и эссенции имеют
  неизменяемый `id` (поле в .tres); код сравнивает и хранит только id (`GameRegistry`,
  `GameIds`, источники эффектов — `EffectSource`). Никогда не сравнивать с текстом и не
  хранить текст в сохранениях. Это проверяет `_test/language_independence_test`.
- Язык можно сменить в любой момент (Настройки → Игра → Язык): открытые экраны
  перерисовываются сразу.

## Новый ресурс (способность, бог, враг, предмет, заклинание)
1. Создать .tres как обычно.
2. `python3 Tools/ids/assign_ids.py` — выдаст ему id и обновит индекс `Scripts/resource_ids.gd`.
   Уже выданный id не меняется, даже если файл переименовать или перенести.

## Пополнение перевода
Рабочие файлы — `Localization/work/` (в игру не попадают: `.gdignore`).
1. `python3 Tools/localization/extract.py` и `python3 Tools/localization/code_strings.py scan` —
   собрать все русские строки (ресурсы и `Tr.t` в коде) в каталог.
2. Перевести новые строки в `Localization/work/tr/*.json`
   (`python3 Tools/localization/work.py add <файл.json>`).
3. `python3 Tools/localization/build_po.py` — пересобрать `en.po`/`es.po`.
4. Описания способностей — `Localization/work/ability_descriptions_*.json` →
   `python3 Tools/localization/apply_ability_descriptions.py`.
5. `_test/translation_coverage_test` проверяет, что у каждой строки есть перевод.
