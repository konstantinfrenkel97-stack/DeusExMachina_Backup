extends Resource
class_name MissionEffect

## Базовый класс одного эффекта исхода сцены (MissionOutcome.effects).
##
## Зачем это нужно: раньше каждый новый эффект исхода ("+10 брони случайному богу",
## "−15% здоровья отряда", "бафф конкретному богу до конца миссии"...) добавлялся как ещё
## одно плоское поле в MissionOutcome (hero_hp_percent_delta, target_god, target_buffs,
## target_random_hero_buffs, random_hero_hp_percent_delta, ...). За пару лет это превратилось
## в ресурс на полсотни полей, где "кому" и "насколько долго" закодированы ИМЕНЕМ поля, а не
## настройкой — т.е. каждая новая комбинация "цель × длительность" требует нового поля и нового
## куска кода в mission_scene.gd.
##
## Новый подход: MissionOutcome.effects — это Array[MissionEffect], список самостоятельных
## под-ресурсов. Каждый сам знает, как себя применить (apply()). Новый вид эффекта = новый
## файл-наследник, а не новое поле на MissionOutcome и не правка диспетчера в mission_scene.gd
## (MissionOutcome.apply_effects() просто вызывает effect.apply() по очереди).
##
## Все механические поля MissionOutcome перенесены сюда (последняя волна — код-ревью
## «новые замечания»): в самом MissionOutcome остались только текст, переходы, награды и
## постбоевые флаги своего боя. Список классов — Missions/Effects/README.md.

## Выполняет эффект. Вызывается из MissionOutcome.apply_effects() (через mission_scene.gd::
## _apply_outcome_state) при нажатии «Продолжить», эффекты исхода — по порядку списка.
func apply() -> void:
	push_warning("MissionEffect.apply() не переопределён в %s" % resource_path)


## Механика исхода для игрока — строки под текстом исхода (владелец: награды и прочие
## не художественные последствия пишутся не в тексте, а отдельно внизу, с иконками).
## Каждая строка: {"icon": путь к иконке или "", "text": "+10 величия — весь отряд"}.
## Чистое описание: ничего не меняет, случайную цель не выбирает.
## Ошибки в данных эффекта: [] — всё в порядке. Переопределяется в каждом виде эффекта;
## _test/mission_data_test вызывает её для каждого эффекта каждого исхода.
func validate() -> Array[String]:
	return []


## Общая проверка баффа из данных: не пустой и ненулевой.
static func validate_buffs(list: Array, what: String) -> Array[String]:
	var out: Array[String] = []
	for b in list:
		if b == null: out.append("%s: пустой бафф в списке" % what)
		elif b.value == 0 and b.stat != BuffEntry.Stat.STUN: out.append("%s: бафф со значением 0" % what)  # у оглушения значения нет
	return out

func describe() -> Array[Dictionary]:
	return []

const STAT_ICONS := {
	"attack": "res://Icons/Stats/Attack.png", "armor": "res://Icons/Stats/Armor.png",
	"initiative": "res://Icons/Stats/Initiative.png", "accuracy": "res://Icons/Stats/Accuracy.png",
	"evasion": "res://Icons/Stats/Evasion.png", "luck": "res://Icons/Stats/Luck.png",
	"health": "res://Icons/Stats/Health.png", "glory": "res://Icons/Stats/Glory.png",
	"fantasy": "res://Icons/fantasy_icon.png",
}

static func signed(v: int) -> String:
	return ("+%d" % v) if v > 0 else str(v)

## Описание одного BuffEntry: иконка характеристики + точное значение.
static func describe_buff(buff: BuffEntry) -> Dictionary:
	var icon := ""
	var text := ""
	match buff.stat:
		BuffEntry.Stat.DAMAGE: icon = STAT_ICONS.attack; text = signed(buff.value)
		BuffEntry.Stat.LUCK, BuffEntry.Stat.CRIT: icon = STAT_ICONS.luck; text = signed(buff.value)
		BuffEntry.Stat.ACCURACY: icon = STAT_ICONS.accuracy; text = signed(buff.value)
		BuffEntry.Stat.EVASION: icon = STAT_ICONS.evasion; text = signed(buff.value)
		BuffEntry.Stat.ARMOR: icon = STAT_ICONS.armor; text = signed(buff.value)
		BuffEntry.Stat.INITIATIVE: icon = STAT_ICONS.initiative; text = signed(buff.value)
		BuffEntry.Stat.STUN: text = Tr.t("оглушение")
		BuffEntry.Stat.REGENERATION: icon = STAT_ICONS.health; text = Tr.t("регенерация %d%%") % buff.value
		BuffEntry.Stat.PERIODIC_DAMAGE: text = Tr.t("периодический урон %d%s") % [buff.value, "% HP" if buff.percent_of_max_hp else ""]
		BuffEntry.Stat.MAJESTY_PER_TURN: icon = STAT_ICONS.glory; text = Tr.t("%s за ход") % signed(buff.value)
	if buff.duration > 0:
		text += Tr.t(" (%d ход.)") % buff.duration
	return {"icon": icon, "text": text}
