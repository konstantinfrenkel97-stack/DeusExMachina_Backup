## ════════════════════════════════════════════════════════════════
##  CampaignHelp — окно справки (кнопка "Помощь" в главном меню кампании).
##  Выделено из campaign_screen.gd (рефакторинг архитектуры, тот же приём,
##  что battle_marks.gd/battle_locations.gd в battle_scene.gd). Вся логика
##  перенесена 1:1; поведение не изменено.
##
##  campaign_screen делегирует показ справки этому объекту (`help`,
##  инициализируется в _ready()) и обращается к нему через `help.show_topics()`
##  и `help.handle_back()` (последний вызывается из _try_close_top_overlay()).
## ════════════════════════════════════════════════════════════════
extends RefCounted
class_name CampaignHelp

# Ссылка на экран кампании — нужна только для add_child() (оверлей вешается на сцену).
var _scene  # намеренно без типа — динамическая диспетчеризация как в battle_marks.gd

var overlay: HelpWindow = null


func _init(scene) -> void:
	_scene = scene


func topics() -> Dictionary:
	return {
		"Кампания": Tr.t("На экране кампании выбираются разделы замка, создаются и просматриваются боги, открываются миссии и проверяются ресурсы."),
		"Миссии": Tr.t("В миссиях выбирается отряд богов. Сцены идут по порядку: выбор, результат, возможный бой, затем следующая сцена."),
		"Бой": Tr.t("Бой идет по очереди. Выберите способность или заклинание, затем цель, если она нужна. Правая кнопка мыши отменяет текущий выбор."),
		"Способности": Tr.t("Способности имеют позиции применения, цели, стоимость величия и эффекты. Наведение показывает подробное описание."),
		"Заклинания": Tr.t("Заклинания тратят фантазию. Часть заклинаний зависит от выбранной локации."),
		"Эффекты": Tr.t("Баффы, дебаффы, стойки и уникальные метки отображаются иконками возле персонажа. Наведение на иконку показывает подробности."),
		"Создание богов": TutorialTexts.GOD_CREATION_HINT,
		"Комнаты кампании": "\n\n".join(TutorialTexts.room_hints()),
		"Обучение бою": "\n\n".join(TutorialTexts.battle_intro_hints() + TutorialTexts.battle_targeting_hints()),
		"Локации": TutorialTexts.LOCATION_PROPERTIES_HINT,
		TutorialTexts.REQUIRED_GOD_HELP_TITLE: TutorialTexts.REQUIRED_GOD_HELP_TEXT,
		TutorialTexts.POSITION_PRIORITY_HELP_TITLE: TutorialTexts.POSITION_PRIORITY_HELP_TEXT,
	}


func show_topics() -> void:
	clear_overlay()
	var w := HelpWindow.create(topics(), "campaign")
	w.tree_exited.connect(func(): if overlay == w: overlay = null)
	overlay = w
	SystemUI.add(_scene, w)


func handle_back() -> bool:
	if overlay == null or not is_instance_valid(overlay):
		return false
	return overlay.handle_back()


func clear_overlay() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = null
