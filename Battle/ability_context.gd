extends RefCounted
class_name AbilityContext

## Состояние одного применения способности для обработчиков маркеров
## (Battle/ability_marker_handlers.gd). Заполняется в BattleAbilities._use_ability()
## перед вызовом обработчика текущей цели; изменённые обработчиком значения
## (total_damage_dealt, attack_landed, ...) после вызова переносятся обратно.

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

## Управление циклом по целям из обработчика (бывшие return/continue/break).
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

## Текущая цель и состояние цикла по целям — перед вызовом обработчика.
func load_target(p_target: Combatant, p_target_idx: int, p_deals_damage: bool, p_attack_landed: bool, p_is_crit_landed: bool, p_total_damage_dealt: int, p_kraken_ink_bonus_given: bool) -> void:
	target = p_target
	target_idx = p_target_idx
	deals_damage = p_deals_damage
	attack_landed = p_attack_landed
	is_crit_landed = p_is_crit_landed
	total_damage_dealt = p_total_damage_dealt
	_kraken_ink_bonus_given = p_kraken_ink_bonus_given

## Расчёт урона текущего попадания — перед модификаторами урона (фазы damage_*).
func load_hit(p_is_crit: bool, p_raw_damage: int, p_final_damage: int, p_dmg_result: Dictionary) -> void:
	is_crit = p_is_crit
	raw_damage = p_raw_damage
	final_damage = p_final_damage
	dmg_result = p_dmg_result
