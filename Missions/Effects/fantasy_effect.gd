extends MissionEffect
class_name FantasyEffect

## Изменение фантазии игрока. Что именно меняется — поле kind:
##   NEXT_BATTLE    — одноразово, в следующем бою (бывшее MissionOutcome.fantasy_delta);
##   MAX_BONUS      — максимум фантазии на всю кампанию (бывшее max_fantasy_bonus_delta);
##   REGEN_PER_TURN — восстановление за ход в каждом бою до конца миссии
##                    (бывшее mission_fantasy_regen_per_turn_bonus).

enum Kind { NEXT_BATTLE, MAX_BONUS, REGEN_PER_TURN }

@export var kind: Kind = Kind.NEXT_BATTLE
@export var amount: int = 0


func apply() -> void:
	if amount == 0:
		return
	match kind:
		Kind.NEXT_BATTLE:
			CombatManager.battle.fantasy_delta += amount
		Kind.MAX_BONUS:
			CampaignState.library_max_fantasy_bonus = maxi(0, CampaignState.library_max_fantasy_bonus + amount)
		Kind.REGEN_PER_TURN:
			CombatManager.mission_fantasy_regen_per_turn += amount


## Ошибки в данных этого эффекта (пустые ссылки, неизвестные id, нулевые значения) — для
## быстрой проверки всех исходов без прогона сцен (_test/mission_data_test).
func validate() -> Array[String]:
	var out: Array[String] = []
	if amount == 0: out.append_array(["нулевое изменение фантазии"])
	return out

func describe() -> Array[Dictionary]:
	if amount == 0:
		return []
	var text := ""
	match kind:
		Kind.NEXT_BATTLE: text = Tr.t("%s фантазии в следующем бою")
		Kind.MAX_BONUS: text = Tr.t("%s к максимуму фантазии")
		Kind.REGEN_PER_TURN: text = Tr.t("%s фантазии за ход до конца миссии")
	return [{"icon": MissionEffect.STAT_ICONS.fantasy, "text": text % MissionEffect.signed(amount)}]
