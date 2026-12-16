# Effects — структурированные эффекты исходов

`MissionOutcome.effects: Array[MissionEffect]` — новый способ описывать побочные эффекты
исхода выбора (баффы, изменение HP/величия и т.п.), взамен добавления очередного плоского
поля в `MissionOutcome` на каждую комбинацию "кому / насколько долго".

Применяются по порядку списка в `MissionOutcome.apply_effects()` (её вызывает
`mission_scene.gd::_apply_outcome_state()` — и игра, и бот баланса). Диспетчер ничего не знает о
конкретных видах эффектов — каждый сам реализует `apply()` и `describe()` (строки «последствий»
под текстом исхода). Добавление нового вида эффекта = новый файл-наследник `MissionEffect`,
без правок диспетчера.

## Что уже перенесено сюда

| Эффект | Поле `target` | Заменяет старые поля MissionOutcome |
|---|---|---|
| `HeroBuffEffect` | TEAM / SPECIFIC / RANDOM / STRONGEST_ATTACK / STRONGEST_ARMOR | `hero_buffs(+until_mission_end)`, `target_god+target_buffs(+until_mission_end)`, `target_random_hero_buffs(+preferred_god, +until_mission_end)`, `strongest_hero_buffs` |
| `HeroHpDeltaEffect` | TEAM / SPECIFIC / RANDOM | `hero_heal_percent` (immediate=true + heal_item_bonus=true), `hero_hp_percent_delta`, `hero_hp_flat_delta`(только с `immediate=true`), `random_hero_hp_percent_delta`, `target_god+target_current_hp_percent_delta`, `target_god_immediate+target_god_immediate_hp_percent_delta` |
| `HeroMajestyDeltaEffect` | TEAM / SPECIFIC / RANDOM | `hero_majesty_delta` (immediate=true), `target_god+target_majesty_delta`, `target_god_immediate+target_god_immediate_majesty_delta` (immediate=true) |
| `EnemyBuffEffect` | — (всегда все враги, следующий бой) | `enemy_buffs` |

**Все перечисленные в таблице старые поля УДАЛЕНЫ из `MissionOutcome` и из `mission_scene.gd`;
все 107 сцен мигрированы на `effects`** (207 эффектов). Использовать старые имена больше нельзя.

"Кому" (`target`) и "насколько долго" (`duration` на `HeroBuffEffect` / `immediate` на
`HeroHpDeltaEffect`) — независимые настройки ОДНОГО эффекта, а не разные поля под каждую
комбинацию.

### WHO: `target` (на `HeroTargetEffect`, общий для всех трёх классов выше)

- `TEAM` — все живые боги отряда миссии.
- `SPECIFIC` — заранее выбранный бог (`specific_god`).
- `RANDOM` — случайный живой бог отряда; если задан `preferred_god` и он жив в отряде —
  приоритет ему.
- `STRONGEST_ATTACK` / `STRONGEST_ARMOR` — живой бог отряда с наибольшим БАЗОВЫМ
  `damage`/`armor` на `CharacterResource` (без учёта временных баффов боя — они ещё не
  наложены). При равенстве — первый по порядку в отряде.

**Важно про тайминг** (дизайнерское решение): все варианты `target`, включая
`STRONGEST_ATTACK`/`STRONGEST_ARMOR`, вычисляются В МОМЕНТ РАЗРЕШЕНИЯ ИСХОДА СЦЕНЫ (вызова
`apply()`), а не в момент старта следующего боя. Бывший `strongest_hero_buffs` (выбор по
живому `Combatant` на старте боя) мигрирован в `STRONGEST_ATTACK` + `UNTIL_MISSION_END` — это
осознанное изменение тайминга. `SPECIFIC` (как и legacy `target_god`) требует лишь, чтобы бог
не был мёртв, но НЕ обязательно состоял в отряде миссии.

`TEAM` + `ONE_BATTLE`/`UNTIL_MISSION_END` для `HeroBuffEffect` идёт тем же каналом, что и
legacy `hero_buffs` (`pending_mission_hero_buffs` / `mission_team_buffs` — бьёт всех бойцов
команды в бою), поэтому поведение идентично.

### HOW LONG: `duration` на `HeroBuffEffect`

- `ONE_BATTLE` (по умолчанию) — одноразово, в ближайшем следующем бою.
- `UNTIL_MISSION_END` — держится до конца миссии, применяется в каждом бою, пока цель жива;
  снимается, когда миссия заканчивается (как и раньше с `mission_team_buffs`/`mission_target_buffs`).
- `PERMANENT` — навсегда. Сохраняется в `CampaignState.permanent_god_buffs` (переживает
  сохранение/загрузку игры, см. `save_system.gd`), применяется в КАЖДОМ бою этого бога до
  конца игры (`Battle/battle_start.gd::_apply_pending_mission_party_effects()`), не снимается
  по завершении миссии. В отличие от `permanent_god_crit_bonus`/`permanent_god_max_hp_bonus`
  (узкие, встроенные прямо в `combatant.gd::_init()`, умеют только крит и макс. HP) — это
  общий канал для ЛЮБОГО `BuffEntry.Stat`, через тот же механизм применения баффов миссии,
  что и `mission_target_buffs`.

## Иммунитет локации — вариант стандартной награды, а не эффект сцены

Иммунитет к эффекту локации (Пустыня/Ад/Остров/туман Хельхейма) — не `MissionEffect`, а
**вид `Reward`** (`Reward.Kind.LOCATION_IMMUNITY` + `location_immunity_tags: Array[String]`,
теги `"desert"`/`"hell"`/`"island"`/`"helheim_fog"`), см. `Missions/reward.gd`. Добавляется в
`MissionOutcome.rewards`, как обычная награда — уже применяется существующим пайплайном
наград (`mission_scene.gd::_grant_and_record_reward`), без правок диспетчера.

Под капотом все 4 иммунитета — ОДНА очередь, `CombatManager.pending_location_immunities:
Array[String]`. Старые 4 булевых поля `MissionOutcome` (`grant_desert_immunity_next_battle`,
`grant_hell_immunity_next_battle`, `grant_island_immunity_next_battle`,
`skip_helheim_fog_first_round`) УДАЛЕНЫ; 4 сцены, где они использовались (`oasis_garden`,
`paranoia`, `whisper`, `maui`), переведены на `Reward.Kind.LOCATION_IMMUNITY`.

`"desert"`/`"hell"`/`"island"` расходуются целиком в начале СЛЕДУЮЩЕГО боя, независимо от его
локации (как и раньше). `"helheim_fog"` — особый случай: не трогается при старте боя, живёт в
массиве, пока его не заберёт `battle_locations.gd::_location_helheim()` в бою, где локация
реально Хельхейм (по одному заряду за туманный раунд — несколько зарядов = несколько записей
тега в массиве, как раньше `pending_helheim_skip_fog_rounds > 0`).

## Остальная механика исходов (перенесена второй волной, декабрь 2026)

В `MissionOutcome` механических полей больше нет. Всё ниже — классы в этой папке:

| Эффект | Настройки | Заменяет бывшие поля MissionOutcome |
|---|---|---|
| `FlagEffect` | `flag`, `scope` = MISSION / STORY | `set_mission_flag`, `set_story_flag` |
| `ForgettingDeltaEffect` | `amount` | `hero_forgetting_delta` |
| `FantasyEffect` | `kind` = NEXT_BATTLE / MAX_BONUS / REGEN_PER_TURN, `amount` | `fantasy_delta`, `max_fantasy_bonus_delta`, `mission_fantasy_regen_per_turn_bonus` |
| `RumWholeTeamEffect` | — | `rum_spell_whole_team_next_battle` |
| `ThoughtsDeltaEffect` | `amount` | `thoughts_delta` |
| `CheckDifficultyEffect` | `delta` | `next_check_difficulty_delta` |
| `PermanentEnemyAccuracyEffect` | `enemy` (ресурс, хранится по id), `amount` | `permanent_enemy_debuff_unit/_accuracy` |
| `GodBonusEffect` | `target` = SPECIFIC (`god`) / HIGHEST_ARMOR; `crit_bonus`, `max_hp_bonus` (навсегда), `hp_percent_now` | `permanent_god_crit_bonus_*`, `permanent_god_max_hp_bonus_*`, `highest_armor_hero_permanent_crit_bonus`, `highest_armor_hero_hp_percent_delta` |
| `NemesisHeroBuffEffect` | `location_id`, `all_heroes` / `god`, `majesty`, `buffs` | `nemesis_buff_god/_majesty/_stat/_extra_stats/_location_id/_all_heroes` |
| `NemesisEnemyEffect` | `location_id`, `nemesis_hp_percent`, `others_hp_percent`, `voodoo_curse_random`, `nemesis_buffs` | `nemesis_enemy_hp_percent`, `nemesis_others_hp_percent`, `nemesis_voodoo_curse_random`, `nemesis_enemy_buffs` |
| `RestCounterEffect` | `delta`, `reset`, `fail_threshold`, `fail_dialogue_path`, `initiative_penalty` | `rest_counter_*`, `apply_rest_counter_initiative_penalty` |

`GodBonusEffect.HIGHEST_ARMOR` выбирает бога так же, как раньше: живой бог отряда миссии с
наибольшей БАЗОВОЙ бронёй ресурса, при равенстве — первый по порядку. Немезис-эффекты ждут боя
с немезидом своей локации (не «следующего боя»), как и раньше.

Провал миссии из эффекта (`RestCounterEffect` при достижении порога) — флаг
`MissionState.outcome_forced_failure`, его читает `_apply_outcome_state()`.

### Что осталось полями MissionOutcome и почему

Это не механика, а структура исхода — что показать и куда идти дальше:

- `result_text` — текст;
- `next_scene`, `restart_current_scene`, `battle`, `end_mission_as_failure` — переход после исхода
  (следующая сцена / та же сцена / бой / провал миссии);
- `rewards` — награды, свой пайплайн с записью в итоги миссии (`Reward`);
- `effects` — сам список эффектов;
- `zero_hero_majesty_after_battle`, `restore_hero_hp_to_pre_battle_after_battle` — настройки боя
  из поля `battle` (срабатывают после ПОБЕДЫ в нём), а не действие в момент исхода.

## Миграция сцен (выполнена)

**Вторая волна** — `Tools/migrations/migrate_outcome_fields_to_effects.py`: 51 файл, 81 эффект.
Новые эффекты вставлены в НАЧАЛО `effects` в том порядке, в каком старый код применял поля
(поля шли раньше `effects`), так что порядок применения не изменился. Проверка: для каждого из 757
исходов всех сцен — применение на настоящем сохранении владельца (два стартовых значения счётчика
отдыха) старым кодом на старых данных и новым на мигрированных: состояние кампании, миссии и боя,
строки итога — 0 расхождений из 1514 прогонов.

**Первая волна:**

Скрипт переписал 107 файлов `Scenes/**/*.tres` (230 использований legacy-полей → 207 эффектов).
Правила: `hero_heal_percent` → `HeroHpDeltaEffect(immediate, heal_item_bonus)`; `hero_hp_*` →
`HeroHpDeltaEffect(TEAM, immediate)`; `random_hero_hp_percent_delta` → `RANDOM, immediate`;
`hero_majesty_delta` → `HeroMajestyDeltaEffect(TEAM, immediate)`; `target_*` → `SPECIFIC`
(+`UNTIL_MISSION_END` по флагу); `target_god_immediate*` → `SPECIFIC, immediate`;
`hero_buffs` → `HeroBuffEffect(TEAM)`; `enemy_buffs` → `EnemyBuffEffect`;
`strongest_hero_buffs` → `STRONGEST_ATTACK + UNTIL_MISSION_END`.

Проверка до удаления полей: headless-сравнение состояния (HP, величие, очереди баффов) для
694 исходов — эмуляция старой логики на исходных сценах против `effects.apply()` на
мигрированных — 0 расхождений (183 исхода с ненулевым эффектом).

## Как добавить новый вид эффекта

1. Новый файл в этой папке, `extends MissionEffect` (или `extends HeroTargetEffect`, если
   эффект тоже бьёт по "одному/нескольким/всем богам отряда" — переиспользуйте выбор цели).
2. Переопределить `apply() -> void`.
3. В сцене — `Add Element` в поле **Effects** ресурса `MissionOutcome` → New <ВашКласс>.

Ничего в `mission_scene.gd` менять не нужно.
