extends Node
## Код-ревью п.12: ресурсы, на которые код ссылается по пути (GameIds), и константы комнат
## храма — на настоящих ресурсах проекта.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready():
	get_tree().current_scene = null
	for p in GameIds.problems(): _f(p)
	# «Ром»: имя для эффектов берётся из самого ресурса; улучшенная копия опознаётся.
	var rum := load(GameIds.RUM_SPELL) as SpellResource
	if GameIds.rum_spell_name() != rum.spell_name: _f("rum_spell_name() не совпадает с ресурсом")
	var upgraded := rum.duplicate() as SpellResource
	upgraded.origin_path = rum.get_source_path()
	if not GameIds.is_spell(upgraded, GameIds.RUM_SPELL): _f("копия «Рома» не опознаётся")
	# Индиго и Леший: способности в настоящем ресурсе бойца (как его грузит кампания).
	for pair in [["res://Enemies/Dungeon/Helheim/Indigo/indigo.tres", [GameIds.INDIGO_HUNT, GameIds.INDIGO_TEAR]],
			["res://Enemies/Forest/Marsh/Leshy/leshy.tres", [GameIds.LESHY_NI_SHAGU]]]:
		var res := CampaignState.gods.load_character_resource(pair[0])
		for ab_path in pair[1]:
			var found := false
			for ab in res.active_abilities:
				if GameIds.is_ability(ab, ab_path): found = true
			if not found: _f("%s: у бойца нет способности %s" % [pair[0].get_file(), ab_path])
	# Комнаты храма: каждая константа есть в таблице комнат, у каждой — маска.
	var sections := []
	for room in CampaignMap.ROOMS:
		sections.append(room.section)
		if not ResourceLoader.exists(room.mask): _f("нет маски %s" % room.mask)
	for c in [CampaignMap.SECTION_LIBRARY, CampaignMap.SECTION_MEMORY_WELL, CampaignMap.SECTION_ALTAR, CampaignMap.SECTION_GATES,
			CampaignMap.SECTION_CREATION_GARDEN, CampaignMap.SECTION_DECORATION_HALLS, CampaignMap.SECTION_SCALES]:
		if not sections.has(c): _f("комнаты «%s» нет в CampaignMap.ROOMS" % c)
	print("GAME IDS TEST FAILS=", fails)
	get_tree().quit(0)
