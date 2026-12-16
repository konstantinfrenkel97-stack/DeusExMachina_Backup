extends RefCounted
class_name BattleRequest
## Код-ревью п.13: всё, что экран миссии (или выбор боя) передаёт СЛЕДУЮЩЕМУ бою, — одним
## объектом CombatManager.battle вместо ~15 глобальных pending_* в CombatManager.
## Бой (Battle/battle_start.gd, battle_outcome.gd) читает отсюда и расходует одноразовое.
##
## Запрос живёт один бой: CombatManager.new_battle_request() создаёт новый (при старте и конце
## миссии, на экране выбора боя и после каждого боя) — методов сброса нет, перетекать нечему.
## Состояние на всю миссию — в MissionState.run (MissionRun).

## Бой запущен из миссии (после него — возврат в миссию, павшие выбывают до её конца).
var from_mission: bool = false

## Состав боя: пути .tres героев и врагов по позициям 0..3 ("" — пусто).
var heroes: Array[String] = ["", "", "", ""]
var enemies: Array[String] = ["", "", "", ""]
## Враги из файла Построения миссии — battle_setup подставит их и заблокирует редактирование.
var formation_enemies: Array[String] = ["", "", "", ""]
## Локация из миссии; не пусто — battle_setup применит её и заблокирует кнопку.
var location_id: String = ""
## Модификаторы юнитов этого боя (из BattleConfig миссии), применяются после спавна.
var enemy_modifiers: Array[UnitModifier] = []
var hero_modifiers: Array[UnitModifier] = []

## ── Одноразовые эффекты сцен миссии, применяются в следующем бою после спавна отряда ──
var fantasy_delta: int = 0
var hero_buffs: Array = []
var enemy_buffs: Array = []
var target_effects: Array = []
## Заклинание «Ром» бьёт не только выбранную цель, но и всю её команду.
var rum_spell_whole_team: bool = false

## ── Постбоевые эффекты ЭТОГО боя (MissionOutcome.zero_hero_majesty_after_battle /
## restore_hero_hp_to_pre_battle_after_battle). Срабатывают только при ПОБЕДЕ. ──
var zero_hero_majesty_after: bool = false
var restore_hero_hp_after: bool = false
## Снимок HP героев перед боем (path -> HP) для restore_hero_hp_after.
var hero_hp_snapshot: Dictionary = {}
