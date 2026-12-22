extends RefCounted
class_name AbilityContext

## Состояние одного применения способности — единственное: BattleAbilities.use_ability()
## и все его фазы (_resolve_target, _compute_hit_damage, …) и обработчики маркеров
## (Battle/ability_marker_handlers.gd) читают и меняют одни и те же поля, без копий туда-обратно.

var attacker: Combatant
var defender: Combatant
var ability: AbilityResource
## Все цели этого применения (тот же массив, что в _use_ability — изменения видны там).
var targets: Array
var log_lines: Array[String]
var voodoo_effect_snapshot: Array

## Текущая цель цикла и её индекс.
var target: Combatant
var target_idx: int = 0
var deals_damage: bool = false
var attack_landed: bool = false
var is_crit_landed: bool = false
## Расчёт урона текущего попадания (фазы damage_* / after_damage).
var is_crit: bool = false
var raw_damage: int = 0
var final_damage: int = 0
var dmg_result: Dictionary = {}
## Суммарный урон, нанесённый этим применением.
var total_damage_dealt: int = 0
## «Облако чернил» Кракена: бонус величия уже выдан в этом применении.
var _kraken_ink_bonus_given: bool = false
## Блок «Звёзд»: обработчик выполняется один раз за применение (первая цель).
var _stars_run_once: bool = false

## Управление циклом по целям из обработчика (аналоги return/continue/break).
var abort: bool = false
var skip_target: bool = false
var stop_targets: bool = false

func _init(p_attacker: Combatant, p_defender: Combatant, p_ability: AbilityResource, p_targets: Array, p_log_lines: Array[String], p_voodoo_snapshot: Array) -> void:
	attacker = p_attacker
	defender = p_defender
	ability = p_ability
	targets = p_targets
	log_lines = p_log_lines
	voodoo_effect_snapshot = p_voodoo_snapshot
