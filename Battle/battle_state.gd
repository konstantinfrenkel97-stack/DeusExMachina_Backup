extends RefCounted
class_name BattleState

## Состояние партии боя: всё, что относится к самому бою, а не к его
## показу, — команды, очередь ходов, активный юнит, раунд, фантазия и заклинания,
## кладбища, счётчики локаций и разовых механик. Кнопки, панели, спрайты, ожидание
## ввода игрока остаются в BattleScene.
##
## Модули боя обращаются к состоянию явно — `_state.<поле>` (ссылку отдаёт сцена:
## BattleScene.state), а не через поля сцены.

## Команды по позициям 0–3; null — пустая клетка. Большой юнит занимает две клетки.
var heroes_team: Array[Combatant] = [null, null, null, null]
## Комбинация «Живущие под солнцем»: чистый урон всем врагам в начале каждого раунда.
var combo_enemy_damage_per_round: int = 0
var enemies_team: Array[Combatant] = [null, null, null, null]
## Для паузы HERO_TO_ENEMY_TURN_DELAY_SEC — true, если последний закончивший ход
## юнит был героем (см. _next_turn()); сбрасывается в false, как только пауза
## перед следующим враждебным ходом использована.
var last_turn_was_hero: bool = false
var turn_order = []
var active_unit: Combatant = null
var current_round: int = 1
var battle_running: bool = true
## Предохранитель: возврат в меню запланирован ровно один раз
var battle_ending: bool = false
var wait_counter: int = 0
var max_fantasy: int = 20
var current_fantasy: int = 20
## Ход игрока: бой ждёт выбора способности/цели. Сбрасывается концом боя (BattleOutcome) и
## началом хода врага — поэтому это состояние боя, а не поле экрана.
var waiting_for_player: bool = false
var available_spells: Array[SpellResource] = []
var spells_used_this_round: int = 0
var max_spells_per_round: int = 1
## Вырвать страницу (ур. 2): убийство возвращает использование заклинания
var pending_spell_refund: bool = false
## Если true (см. CombatManager.battle.rum_spell_whole_team) — заклинание «Ром»
## в этом бою применяется не только к выбранной цели, но и ко всей её команде.
var rum_spell_whole_team_active: bool = false
## Локации (id, см. Locations), от эффекта которых отряд героев защищён в этом бою целиком:
## иммунитеты из MissionState.run.location_immunities, израсходованные при старте боя
## (награды «запас воды из оазиса» и т.п.).
var immune_locations: Dictionary[StringName, bool] = {}

func is_location_immune(location_id: StringName) -> bool:
	return immune_locations.has(location_id)
## Хельхейм: текущий раунд туманный
var is_fog_round: bool = false
## Топь: юнит на первой позиции
var swamp_tracked_unit: Combatant = null
## Топь: сколько ходов подряд юнит под эффектом локации (для пассивки Водяного)
var swamp_consecutive_rounds: int = 0
## Топь/Утопленница: юнит покинул позицию 1, но дебафф ещё держится
var swamp_grace_unit: Combatant = null
## Топь/Утопленница: сколько ходов осталось до полного снятия
var swamp_grace_turns_left: int = 0
## Жрец Ра: «Слава солнцу» — урон Пустыни по врагам x2
var ra_sun_glory_active: bool = false
## Погибшие враги (для воскрешения Жрецом Анубиса)
var enemy_graveyard: Array = []
## Погибшие герои (для воскрешения)
var hero_graveyard: Array = []
## Замок: Рыцарь «Отважный удар»
var heroes_died_this_round: bool = false
## Замок: Рыцарь «Отважный удар»
var enemies_died_this_round: bool = false
var duna_turn_heal: int = 0
## Номер текущего хода (растёт с каждым ходом любого юнита). Асинхронный ход врага сверяет его
## после паузы: у юнита с несколькими ходами за раунд «устаревший» вызов завершения прошлого
## хода иначе закрыл бы его следующий ход раньше времени.
var turn_serial: int = 0
var orochi_death_shields: int = 0


# ═══ Общие запросы к состоянию боя ═══

func is_player_hero(unit: Combatant) -> bool:
	return not unit.is_enemy

func is_on_enemies_team(unit: Combatant) -> bool:
	return unit.is_enemy

## Живой юнит на позиции pos (0..3) команды team, иначе null.
func get_unit_at_position(team: Array, pos: int) -> Combatant:
	if pos < 0 or pos > 3:
		return null
	if team[pos] and team[pos].current_hp > 0:
		return team[pos]
	return null

func has_effect_id(unit: Combatant, effect_id: String) -> bool:
	if unit == null:
		return false
	for eff in unit.active_effects:
		if eff.effect_id == effect_id:
			return true
	return false

## Число РАЗНЫХ дебаффов на юните (по источнику: способность / effect_id / стат).
func count_debuffs_on_unit(unit: Combatant) -> int:
	var debuff_sources := {}
	for eff in unit.active_effects:
		var val = eff.value
		if val < 0:
			var src = eff.source_id
			var eid = eff.effect_id
			var key = src if src != "" else eid
			if key != "":
				debuff_sources[key] = true
			else:
				debuff_sources[eff.stat] = true
	return debuff_sources.size()

## Число РАЗНЫХ баффов на юните (по источнику: способность / effect_id / стат).
func count_buffs_on_unit(unit: Combatant) -> int:
	var buff_sources := {}
	for eff in unit.active_effects:
		var val = eff.value
		if val > 0:
			var src = eff.source_id
			var eid = eff.effect_id
			var key = src if src != "" else eid
			if key != "":
				buff_sources[key] = true
			else:
				buff_sources[eff.stat] = true
	return buff_sources.size()
