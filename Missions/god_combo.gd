extends Resource
class_name GodCombo
## Комбинация богов: если в отряде миссии есть ВСЕ боги из gods, на всю миссию действует
## её эффект. Показывается на экране подготовки (картинка над слотами отряда, подсказка —
## название и описание), применяется в каждом бою миссии (battle_start.gd::_apply_mission_combos).
## Эффекты — по полям ниже; живым богам отряда / живым членам комбинации / врагам.

@export var title: String = ""
@export_multiline var description: String = ""
## Картинка комбинации (над слотами отряда). Нет картинки — показывается название.
@export var icon: Texture2D = null
## Боги, которые все должны быть в отряде.
@export var gods: Array[CharacterResource] = []

@export_group("Весь отряд")
## Баффы всем живым богам отряда на весь бой (BuffEntry: урон, удача, уклонение, величие за ход...).
@export var team_buffs: Array[BuffEntry] = []
## Урон богов отряда, % (20 = +20%).
@export var team_damage_percent: int = 0
## Боги отряда не получают величия.
@export var team_no_majesty: bool = false
## Каждый раунд живые боги отряда восстанавливают столько HP.
@export var team_hp_per_round: int = 0
## Крит бога восстанавливает ему % от максимального здоровья.
@export var team_crit_heal_percent: int = 0

@export_group("Враги")
## Баффы/дебаффы всем врагам на весь бой (напр. периодический урон, −точность).
@export var enemy_buffs: Array[BuffEntry] = []
## В начале каждого раунда живые враги получают столько чистого урона.
@export var enemy_pure_damage_per_round: int = 0

@export_group("Члены комбинации")
## Баффы только богам из gods.
@export var member_buffs: Array[BuffEntry] = []
## + к максимальному (и текущему) здоровью богов из gods в каждом бою.
@export var member_max_hp_bonus: int = 0
## Атаки богов из gods восстанавливают им HP: % от нанесённого урона.
@export var member_lifesteal_percent: int = 0
## Боги из gods действуют дважды за свой ход.
@export var member_double_action: bool = false
## Тор начинает бой с меткой Громового молота на столько ходов.
@export var thor_hammer_start_turns: int = 0
## Зевс начинает бой с таким числом меток Нескончаемого шторма.
@export var zeus_storm_start_marks: int = 0
## Каждый раз, когда бог из gods атакует (способность по врагам), остальные живые союзники
## получают столько урона до конца боя. Действует для attack_bonus_god (если задан) или всех из gods.
@export var member_attack_allies_damage: int = 0
@export var attack_bonus_god: CharacterResource = null

func god_paths() -> Array[String]:
	var out: Array[String] = []
	for g in gods:
		if g != null:
			out.append(g.resource_path)
	return out

## Все ли боги комбинации есть среди squad (пути ресурсов богов).
func is_active_for(squad: Array) -> bool:
	if gods.is_empty():
		return false
	for path in god_paths():
		if not squad.has(path):
			return false
	return true
