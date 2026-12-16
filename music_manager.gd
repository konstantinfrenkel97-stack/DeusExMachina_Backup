extends Node
## Автозагрузчик — фоновая музыка кампании и миссий. Переживает смену сцен
## (get_tree().change_scene_to_file), поэтому логика "продолжать/прервать между
## экранами" живёт здесь, а не в конкретных screen-скриптах, которые сами
## пересоздаются при каждом переходе.
##
## Правила (по просьбе):
## - Кампания (Campaign_background.mp3): играет на экране кампании, СНАЧАЛА при
##   каждом входе (не бесшовно) — см. play_campaign(). Останавливается ровно в
##   момент выбора локации за дверью — см. stop_campaign() (Doors/doors.gd).
## - "non_battle" трек локации: играет с момента входа в меню выбора миссии
##   (Missions/mission_select.gd) — see play_mission_non_battle() — и не
##   прерывается на всём протяжении сцен/выборов миссии, пока не начнётся бой.
## - "battle" трек локации: только на время самого боя в этой локации — см.
##   play_battle() (battle_scene.gd::_ready()). После боя non_battle трек
##   возобновляется с той же позиции, где был прерван — см.
##   resume_mission_non_battle() (battle_scene.gd::_exit_tree()).
## - stop_mission() — полная остановка при завершении миссии/возврате в кампанию
##   (Missions/mission_scene.gd::_complete_mission_return()).

const CAMPAIGN_MUSIC := "res://Sounds/Music/Campaign_background.mp3"

## «Danger»: играет без перерыва от конца первого диалога «Новой игры» (main_menu.gd)
## до победы в стартовой битве (on_mission_finished). Пока идёт эта фаза, все остальные
## вызовы (кампания, подготовка отряда, бой, возврат из боя, остановки) не перебивают его.
## Фаза выводится из CampaignState.first_battle_completed, поэтому сохранения, сделанные
## до стартовой битвы, после загрузки тоже звучат с «Danger».
const DANGER_MUSIC := "res://Sounds/Music/Danger.mp3"
const FIRST_BATTLE_MISSION_PATH := "res://Missions/First_battle.tres"

var _player: AudioStreamPlayer = null
## Путь non_battle-трека, логически активного для текущей миссии — используется,
## чтобы после боя возобновить именно его (resume_mission_non_battle()).
var _mission_non_battle_path: String = ""
## Позиция non_battle-трека на момент, когда его прервали ради боевой музыки.
var _mission_non_battle_position: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	add_child(_player)

## Фаза «Danger» включается ТОЛЬКО явно: концом первого диалога (play_danger) или входом
## в кампанию из сохранения, сделанного до стартовой битвы (play_campaign). Сама по себе
## она никогда не стартует — ни в главном меню, ни в пробных боях с экрана выбора битвы.
var _danger_active := false
# Стартовая битва выиграна в этом заходе: при возврате в кампанию (где first_battle_completed
# ещё не успели выставить) фаза не должна включиться заново.
var _first_battle_won := false

func _is_playing(path: String) -> bool:
	return _player.playing and _player.stream != null and _player.stream.resource_path == path

## Если идёт фаза «Danger» — гарантирует, что он играет, и возвращает true (вызывающий
## тогда ничего больше не делает).
func _keep_danger() -> bool:
	if not _danger_active:
		return false
	if CampaignState.first_battle_completed:
		_danger_active = false
		return false
	if not _is_playing(DANGER_MUSIC):
		_set_stream(DANGER_MUSIC, 0.0)
	return true

## Конец первого диалога «Новой игры».
func play_danger() -> void:
	_danger_active = true
	_first_battle_won = false
	_mission_non_battle_path = ""
	_mission_non_battle_position = 0.0
	if not _is_playing(DANGER_MUSIC):
		_set_stream(DANGER_MUSIC, 0.0)

## Выход в главное меню (main_menu.gd::_ready) — «Danger» там не звучит.
func stop_danger() -> void:
	_danger_active = false
	_first_battle_won = false
	if _is_playing(DANGER_MUSIC):
		_stop()

## Завершение миссии (Missions/mission_scene.gd::_finish_mission): победа в стартовой
## битве заканчивает фазу «Danger».
func on_mission_finished(mission_path: String, victory: bool) -> void:
	if victory and mission_path == FIRST_BATTLE_MISSION_PATH:
		_first_battle_won = true
		_danger_active = false
		if _is_playing(DANGER_MUSIC):
			_stop()

func play_campaign() -> void:
	if not CampaignState.first_battle_completed and not _first_battle_won:
		_danger_active = true
	if _keep_danger():
		return
	_mission_non_battle_path = ""
	_mission_non_battle_position = 0.0
	_set_stream(CAMPAIGN_MUSIC, 0.0)

## Обычная музыка помещения с комнатами прямо сейчас, даже в фазе «Danger» — для
## стартовых диалогов: после смены фона World → Campaign_Background звучит музыка
## кампании, а Danger возвращается репликой с music_cue «Опасность» (play_danger).
func play_campaign_calm() -> void:
	_danger_active = false
	_mission_non_battle_path = ""
	_mission_non_battle_position = 0.0
	if not _is_playing(CAMPAIGN_MUSIC):
		_set_stream(CAMPAIGN_MUSIC, 0.0)

func stop_campaign() -> void:
	if _keep_danger():
		return
	if _player.stream != null and _player.stream.resource_path == CAMPAIGN_MUSIC:
		_stop()

func play_mission_non_battle(location_id: String) -> void:
	if _keep_danger():
		return
	var loc := Locations.find(StringName(location_id))
	var path: String = loc.non_battle_music_path if loc != null else ""
	# Идемпотентно: экран выбора миссии локации (Doors/mission_choice_screen.gd) и экран
	# подготовки отряда (Missions/mission_select.gd) оба вызывают это при входе — если
	# трек этой же локации уже играет без перерыва, повторный вызов не должен рвать и
	# перезапускать его с нуля (это нарушило бы "не прекращается, пока не начнётся бой").
	if path != "" and _mission_non_battle_path == path and _player.playing and _player.stream != null and _player.stream.resource_path == path:
		return
	_mission_non_battle_path = path
	_mission_non_battle_position = 0.0
	if path == "":
		_stop()
		return
	_set_stream(path, 0.0)

func play_battle(location_id: String) -> void:
	if _keep_danger():
		return
	if _player.playing:
		_mission_non_battle_position = _player.get_playback_position()
	var loc := Locations.find(StringName(location_id))
	var path: String = loc.battle_music_path if loc != null else ""
	if path == "":
		_stop()
		return
	_set_stream(path, 0.0)

func resume_mission_non_battle() -> void:
	if _keep_danger():
		return
	if _mission_non_battle_path == "":
		_stop()
		return
	_set_stream(_mission_non_battle_path, _mission_non_battle_position)

func stop_mission() -> void:
	if _keep_danger():
		return
	_mission_non_battle_path = ""
	_mission_non_battle_position = 0.0
	_stop()

func _set_stream(path: String, position: float) -> void:
	if not ResourceLoader.exists(path):
		_stop()
		return
	var stream := load(path) as AudioStream
	if stream == null:
		_stop()
		return
	# Зацикливаем сам поток — не полагаемся на сигнал finished/ручной replay, так
	# нет крошечного разрыва звука между повторами.
	if "loop" in stream:
		stream.loop = true
	_player.stream = stream
	_player.play(position)

func _stop() -> void:
	_player.stop()
	_player.stream = null
