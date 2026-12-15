extends Node
## Настройки не пишутся на диск на каждый шаг ползунка. Настоящее окно настроек, ползунок
## «Общая громкость»: 50 значений подряд (как при перетаскивании) — громкость шины меняется
## сразу, файл на диске за это время не перезаписывается; через SAVE_DELAY_SEC в файле —
## последнее значение.
var fails := 0
func _f(m): fails += 1; print("FAIL: ", m)

func _ready():
	get_tree().current_scene = null
	_run.call_deferred()

func _run():
	var original := GameSettings.master_volume
	var panel := SettingsPanel.new()
	add_child(panel)
	await get_tree().process_frame
	var slider: HSlider = panel._master_slider
	GameSettings.flush_save()
	var before := FileAccess.get_file_as_string(GameSettings.SETTINGS_PATH)
	var bus := AudioServer.get_bus_index("Master")
	for i in 50:
		slider.value = slider.min_value + (slider.max_value - slider.min_value) * float(i) / 49.0 * 0.5
	var target := GameSettings.master_volume
	print("громкость после 50 шагов: %.3f, шина %.1f дБ" % [target, AudioServer.get_bus_volume_db(bus)])
	if absf(target - original) < 0.0001 and absf(target - 0.5) > 0.01: _f("ползунок не изменил громкость")
	var mid := FileAccess.get_file_as_string(GameSettings.SETTINGS_PATH)
	if mid != before: _f("файл настроек переписан сразу, во время перетаскивания")
	await get_tree().create_timer(GameSettings.SAVE_DELAY_SEC + 0.3).timeout
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.SETTINGS_PATH)
	var saved := float(cfg.get_value("audio", "master_volume", -1.0))
	print("в файле после паузы: %.3f" % saved)
	if absf(saved - target) > 0.0001: _f("в файле %.3f, ожидалось %.3f" % [saved, target])
	GameSettings.set_master_volume(original)
	GameSettings.flush_save()
	print("SETTINGS SAVE TEST FAILS=%d" % fails)
	get_tree().quit(fails)
