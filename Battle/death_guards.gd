extends RefCounted
class_name DeathGuards
## Щиты «вместо смерти» отдельных бойцов и предметов: Перо феникса, заряды жизни Кощея,
## щит Бессмертного. Раньше были веткой в Combatant.take_damage() и тремя отдельными
## сигналами; теперь — список проверок здесь и один сигнал Combatant.death_prevented(kind).
##
## Проверяются в Combatant.take_damage() ДО died.emit(): died синхронно обрабатывается боем
## как настоящая смерть (визуал уносится, очередь ходов чистится), и щит, проверенный позже,
## спас бы данные, но не то, что видит игрок. Порядок проверок — порядок списка GUARDS.
## Общий пул щитов команды (Яматано Орочи) — отдельно: Combatant.shared_death_shield_provider.

const PHOENIX_FEATHER := &"phoenix_feather"
const KOSCHEI_LIFE_CHARGE := &"koschei_life_charge"
const IMMORTAL_SHIELD := &"immortal_shield"

const GUARDS: Array[StringName] = [PHOENIX_FEATHER, KOSCHEI_LIFE_CHARGE, IMMORTAL_SHIELD]


## Первый сработавший щит спасает бойца (HP уже восстановлено, death_prevented отправлен).
static func try_prevent(unit: Combatant) -> bool:
	for kind in GUARDS:
		if _try(kind, unit):
			return true
	return false


static func _try(kind: StringName, unit: Combatant) -> bool:
	match kind:
		PHOENIX_FEATHER:
			# Предмет: один раз за бой гибель заменяется полным восстановлением HP.
			if not unit.has_item_effect("phoenix_feather") or unit.phoenix_feather_shield_used:
				return false
			unit.phoenix_feather_shield_used = true
			unit.current_hp = unit.max_hp
			unit.death_prevented.emit(kind)
			return true
		KOSCHEI_LIFE_CHARGE:
			# Кощей: пока есть заряды жизни — 50% HP вместо гибели.
			if unit.special_effect_type != Mechanics.KOSCHEI_LIFE_CHARGES or unit.life_charges <= 0:
				return false
			unit.life_charges -= 1
			unit.current_hp = int(unit.max_hp * 0.5)
			_reset_effects(unit)
			unit.death_prevented.emit(kind)
			if not unit.death_shield_voice_lines.is_empty():
				var line: VoiceLineResource = unit.death_shield_voice_lines[randi() % unit.death_shield_voice_lines.size()]
				if line != null and line.audio != null:
					unit.voice_line_used.emit(line.text, line.audio)
			return true
		IMMORTAL_SHIELD:
			# Бессмертный: впервые при HP = 0 — полное HP (одноразово за бой).
			if unit.special_effect_type != Mechanics.IMMORTAL_DEATH_SHIELD:
				return false
			for e in unit.active_effects:
				if e.effect_id == "immortal_shield_used":
					return false
			unit.current_hp = unit.max_hp
			_reset_effects(unit)
			unit.active_effects.append(BattleEffect.make("trigger_marker", 0, -1, "immortal_shield_used"))
			unit.death_prevented.emit(kind)
			return true
	return false


## Воскресший боец без эффектов. is_stunned сбрасывается только при истечении записи «stun»,
## а clear() её стирает — без явного сброса он пропускал бы все ходы до конца боя.
static func _reset_effects(unit: Combatant) -> void:
	unit.active_effects.clear()
	unit.is_stunned = false
