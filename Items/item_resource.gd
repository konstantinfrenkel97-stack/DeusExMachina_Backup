extends Resource
class_name ItemResource
## Неизменяемый id (не зависит от языка и места файла). Выдаётся Tools/ids/assign_ids.py.
## Логика игры ссылается на ресурс только по нему; текст — только для показа.
@export var id: StringName = &""

## Предмет — экипировка для бога.
## У каждого бога 3 слота: Оружие, Броня, Безделушка (по одному каждого типа).
## Предмет даёт бонусы к статам и может иметь уникальный эффект.

# Тип предмета (определяет, в какой слот надевается).
enum ItemType {
	WEAPON,    # Оружие
	ARMOR,     # Броня
	TRINKET    # Безделушка
}

# Редкость предмета.
enum Rarity {
	COMMON,    # Обычное
	RARE,      # Редкое
	LEGENDARY, # Легендарное
	UNIQUE,    # Уникальное
	EPIC       # Эпическое
}

# ─── Основные поля ─────────────────────────────────────────────

## Исходный русский текст — ключ перевода (в .tres хранится только он). Игроку не показывать.
@export var item_name_ru: String = "Предмет"
## Название предмета для показа — перевод при каждом чтении (смена языка видна сразу). Хранится
## исходное поле item_name_ru; присвоение пишет в него.
var item_name: String:
	get: return Tr.t(item_name_ru)
	set(value): item_name_ru = value

func get_display_name() -> String:
	return Tr.t(item_name_ru)
# Тип предмета (Оружие / Броня / Безделушка).
@export var item_type: ItemType = ItemType.WEAPON
# Редкость предмета.
@export var rarity: Rarity = Rarity.COMMON
# Иконка для интерфейса (необязательно).
@export var icon: Texture2D = null
# Описание / дополнительный текст.
@export_multiline var description: String = ""

# ─── Бонусы к статам (0 = не меняет) ──────────────────────────

# Здоровье (HP).
@export var bonus_max_hp: int = 0
# Урон.
@export var bonus_damage: int = 0
# Броня.
@export var bonus_armor: int = 0
# Инициатива.
@export var bonus_initiative: int = 0
# Точность.
@export var bonus_accuracy: int = 0
# Уклонение.
@export var bonus_evasion: int = 0
# Удача / Шанс крита (в долях, 0.05 = +5%).
@export var bonus_crit_chance: float = 0.0
# Величие.
@export var bonus_majesty: int = 0
# Периодический урон, наносимый владельцем (яды/поджоги/кровотечения и т.п.), в %
# (0 = не меняет, 20 = +20% к величине каждого тика периодического урона).
@export var bonus_periodic_damage_percent: float = 0.0

# ─── Пассивная регенерация в бою ───────────────────────────────

# Восстановление фантазии в начале каждого раунда боя (0 = не даёт).
@export var fantasy_regen_per_turn: int = 0
# Восстановление величия в начале каждого раунда боя (0 = не даёт).
@export var majesty_regen_per_turn: int = 0
# Восстановление HP в начале каждого раунда боя, в % от max_hp (0 = не даёт).
@export var hp_regen_percent: float = 0.0

# ─── Ограничение по богу ────────────────────────────────────────

# Путь к ресурсу бога (CharacterResource), единственного кто может это надеть.
# Пусто = нет ограничения, любой бог может использовать.
@export var restricted_god_path: String = ""

# ─── Уникальный эффект ─────────────────────────────────────────

# Код уникального эффекта (как special_effect_type у персонажей).
# Пусто = нет уникального эффекта, только бонусы к статам.
# Примеры кодов (можно добавлять свои):
# "lifesteal"          — лечит на % от нанесённого урона
# "thorns"             — отражает часть полученного урона
# "cleanse_on_turn"    — снимает 1 дебафф в начале хода
# "extra_action"       — +1 действие (один раз за бой)
# "regen_aura"         — союзники рядом регенерируют HP
@export var effect: String = ""

# Расходуемый артефакт: надетый на бога, сгорает после конца миссии, в которой этот
# бог участвовал, или сразу при его смерти в ней (см. CampaignState.consume_single_mission_items).
@export var single_mission_use: bool = false

## Путь исходного .tres для копий: улучшенный на Весах артефакт — duplicate() шаблона
## (у копии resource_path пустой, шаблон на диске не меняется). См. ItemRef.
var origin_path: String = ""

## Путь шаблона .tres — и для самого шаблона, и для его улучшенной копии.
func get_source_path() -> String:
	return resource_path if resource_path != "" else origin_path


## Возвращает название типа по-русски.
func get_type_name() -> String:
	match item_type:
		ItemType.WEAPON: return Tr.t("Оружие")
		ItemType.ARMOR: return Tr.t("Броня")
		ItemType.TRINKET: return Tr.t("Безделушка")
	return "?"

## Возвращает название редкости по-русски.
func get_rarity_name() -> String:
	match rarity:
		Rarity.COMMON: return Tr.t("Обычное")
		Rarity.RARE: return Tr.t("Редкое")
		Rarity.LEGENDARY: return Tr.t("Легендарное")
		Rarity.UNIQUE: return Tr.t("Уникальное")
		Rarity.EPIC: return Tr.t("Эпическое")
	return "?"

## Возвращает true если предмет даёт хотя бы один бонус к статам.
func has_stat_bonuses() -> bool:
	return bonus_max_hp != 0 or bonus_damage != 0 or bonus_armor != 0 \
		or bonus_initiative != 0 or bonus_accuracy != 0 or bonus_evasion != 0 \
		or bonus_crit_chance != 0.0 or bonus_majesty != 0

## Возвращает строку со списком всех бонусов (для интерфейса/отладки).
func get_bonuses_text() -> String:
	var parts: Array = []
	if bonus_max_hp != 0:
		parts.append("HP %s%d" % ["+" if bonus_max_hp > 0 else "", bonus_max_hp])
	if bonus_damage != 0:
		parts.append(Tr.f("Урон %s%d", ["+" if bonus_damage > 0 else "", bonus_damage]))
	if bonus_armor != 0:
		parts.append(Tr.f("Броня %s%d", ["+" if bonus_armor > 0 else "", bonus_armor]))
	if bonus_initiative != 0:
		parts.append(Tr.f("Иниц. %s%d", ["+" if bonus_initiative > 0 else "", bonus_initiative]))
	if bonus_accuracy != 0:
		parts.append(Tr.f("Точн. %s%d", ["+" if bonus_accuracy > 0 else "", bonus_accuracy]))
	if bonus_evasion != 0:
		parts.append(Tr.f("Уклон. %s%d", ["+" if bonus_evasion > 0 else "", bonus_evasion]))
	if bonus_crit_chance != 0.0:
		parts.append(Tr.f("Удача %s%.0f%%", ["+" if bonus_crit_chance > 0 else "", bonus_crit_chance * 100]))
	if bonus_majesty != 0:
		parts.append(Tr.f("Величие %s%d", ["+" if bonus_majesty > 0 else "", bonus_majesty]))
	if bonus_periodic_damage_percent != 0.0:
		parts.append(Tr.f("Периодический урон %s%.0f%%", ["+" if bonus_periodic_damage_percent > 0 else "", bonus_periodic_damage_percent]))
	if fantasy_regen_per_turn != 0:
		parts.append(Tr.f("Фантазия %s%d/ход", ["+" if fantasy_regen_per_turn > 0 else "", fantasy_regen_per_turn]))
	if majesty_regen_per_turn != 0:
		parts.append(Tr.f("Величие %s%d/ход", ["+" if majesty_regen_per_turn > 0 else "", majesty_regen_per_turn]))
	if hp_regen_percent != 0.0:
		parts.append(Tr.f("Регенерация %s%.0f%%/ход", ["+" if hp_regen_percent > 0 else "", hp_regen_percent]))
	return ", ".join(parts)
