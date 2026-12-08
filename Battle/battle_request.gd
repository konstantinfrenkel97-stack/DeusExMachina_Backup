extends RefCounted
class_name BattleRequest
## Код-ревью п.13: всё, что экран миссии (или выбор боя) передаёт СЛЕДУЮЩЕМУ бою, — одним
## объектом CombatManager.battle вместо ~15 глобальных pending_* в CombatManager.
## Бой (Battle/battle_start.gd, battle_outcome.gd) читает отсюда и расходует одноразовое.
##
## Состояние, которое живёт всю МИССИЮ (отряд, павшие, иммунитеты локаций, баффы до конца
## миссии, реген фантазии), остаётся в CombatManager: оно не про один бой.

## Состав боя: пути .tres героев и врагов по позициям 0..3 ("" — пусто).
var heroes: Array[String] = ["", "", "", ""]
var enemies: Array[String] = ["", "", "", ""]
## Враги из файла Построения миссии — battle_setup подставит их и заблокирует редактирование.
var formation_enemies: Array[String] = ["", "", "", ""]
## Локация из миссии; не пусто — battle_setup применит её и заблокирует кнопку.
var location_id: String = ""
## Модификаторы юнитов этого боя (Array[UnitModifier]), применяются после спавна.
var enemy_modifiers: Array = []
var hero_modifiers: Array = []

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

## Сброс эффектов сцен миссии и постбоевых флагов (при старте/конце миссии). Состав боя,
## построение и локация не трогаются — как прежний CombatManager.reset_mission().
func clear_mission_effects() -> void:
	enemy_modifiers = []
	hero_modifiers = []
	fantasy_delta = 0
	hero_buffs = []
	enemy_buffs = []
	target_effects = []
	zero_hero_majesty_after = false
	restore_hero_hp_after = false
	hero_hp_snapshot = {}
	rum_spell_whole_team = false

## Полный сброс (CombatManager.clear_selection()).
func clear() -> void:
	clear_mission_effects()
	heroes = ["", "", "", ""]
	enemies = ["", "", "", ""]
	formation_enemies = ["", "", "", ""]
	location_id = ""
