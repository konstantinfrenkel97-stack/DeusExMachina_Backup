## Централизованные таблицы текстовых данных.
## Извлечено из battle_scene.gd для повторного использования и упрощения кода.
## Все методы статические — не нужно инстанцировать класс.
class_name DataTables


## Человекочитаемое описание эффекта способности.
static func describe_effect(effect: String, val: int) -> String:
	match effect:
		"target_root": return Tr.t("Обездвиживает цель")
		"target_push_forward": return Tr.t("Толкает цель вперёд на %d") % val
		"target_pull_forward": return Tr.t("Притягивает цель вперёд на %d") % val
		"target_heal_percent": return Tr.t("Лечит цель на %d%% HP") % val
		"target_extend_location_effect": return Tr.t("Продлевает на цели текущий штраф или бонус от выбранной локации на %d ход.") % val
		"self_thor_hammer_of_lightning": return Tr.t("Метка Громового молота: после атак по врагу задевает всех противников")
		"self_thor_fight_me_heal": return Tr.t("Лечится на %d%% максимального здоровья при попадании по себе") % val
		"self_push_forward": return Tr.t("Продвигается вперёд на %d") % val
		"self_push_back": return Tr.t("Отходит назад на %d") % val
		"self_provocation_mark": return Tr.t("Получает метку провокации")
		"self_fog_accuracy": return Tr.t("+%d к точности в тумане") % val
		"self_damage_hp_percent": return Tr.t("Наносит себе %d%% от максимального здоровья") % val
		"self_damage_dealt_percent": return Tr.t("Наносит себе %d%% от нанесённого урона") % val
		"push_forward": return Tr.t("Продвигает вперёд на %d") % val
		"medusa_curse_initiative": return Tr.t("-%d к инициативе цели") % val
		"enemy_push_back": return Tr.t("Отталкивает врага назад на %d") % val
		"enemy_periodic_damage": return Tr.t("Периодический урон врагу: %d/ход") % val
		"crit_stun": return Tr.t("При критическом ударе оглушает цель")
		"ally_pull_forward": return Tr.t("Притягивает союзника вперёд на %d") % val
		"target_periodic_damage": return Tr.t("Периодический урон цели: %d/ход") % val
		"ally_buff_evasion": return Tr.t("+%d к уклонению союзнику") % val
		"asura_streak_debuff": return Tr.t("-%d к удаче цели") % val
		"raven_mark_accuracy": return Tr.t("После атаки отмеченной цели атакующий получает +%d к точности") % val
		"voodoo_mark": return Tr.t("50% полученного урона переносится на юнита позади")
		"chernobog_endless_horror": return Tr.t("Ужас не заканчивается после срабатывания")
		"copy_location_effect": return Tr.t("Копирует эффект текущей локации")
		"self_buff_damage": return Tr.t("+%d к атаке") % val
		"self_buff_armor": return Tr.t("+%d к броне") % val
		"self_buff_accuracy": return Tr.t("+%d к точности") % val
		"self_buff_evasion": return Tr.t("+%d к уклонению") % val
		"self_buff_crit": return Tr.t("+%d%% к удаче") % val
		"target_debuff_accuracy": return Tr.t("-%d к точности цели") % val
		"target_debuff_damage": return Tr.t("-%d к атаке цели") % val
		"target_debuff_armor": return Tr.t("-%d к броне цели") % val
		"target_lose_majesty": return Tr.t("Цель теряет %d величия") % val
		"target_stun_chance": return Tr.t("С вероятностью %d%% оглушает цель") % val
		"target_push_back": return Tr.t("Толкает цель назад на %d") % val
		"target_debuff_evasion": return Tr.t("-%d к уклонению цели") % val
		"self_heal_percent": return Tr.t("Лечение %d%% HP") % val
		"heal_flat": return Tr.t("Лечение %d HP") % val
		"dispel_buffs": return Tr.t("Снятие баффов")
		"dispel_debuffs": return Tr.t("Снятие дебаффов")
		"self_dispel_debuffs": return Tr.t("Снятие дебаффов с себя")
		"cleanse_all": return Tr.t("Очистка всех эффектов")
		"all_allies_dispel_debuffs": return Tr.t("Снятие дебаффов со всех союзников")
		"self_pull_forward": return Tr.t("Притягивание вперёд на %d") % val
		"push_back": return Tr.t("Отталкивание назад на %d") % val
		"pull_forward": return Tr.t("Притягивание вперёд на %d") % val
		"stun": return Tr.t("Оглушение")
		"periodic_damage": return Tr.t("Периодический урон: %d/ход") % val
		"regeneration": return Tr.t("Регенерация: %d%% HP/ход") % val
		"neverending_storm_mark": return Tr.t("Метка Вечной Бури")
		"innocence_mark": return Tr.t("Метка невинности")
		"dispel_accuracy_debuffs": return Tr.t("Снятие штрафов точности")
		"All_Allies_buff_accuracy": return Tr.t("+%d к точности всем союзникам") % val
		"random_stat_buff": return Tr.t("+%d к случайной характеристике") % val
		"steal_buffs": return Tr.t("Кража баффов")
		"restart_battle": return Tr.t("Начинает бой заново в тех же условиях")
		_:
			if effect.begins_with("dispel_") or effect.contains("_dispel_"):
				return _describe_dispel_effect(effect)
			if effect.contains("debuff"):
				var stat := _clean_effect_stat(effect, "debuff")
				return Tr.t("-%d к %s%s") % [absi(val), _effect_stat_name(stat), _effect_scope_text(effect)]
			if effect.contains("buff"):
				var stat := _clean_effect_stat(effect, "buff")
				return Tr.t("+%d к %s%s") % [absi(val), _effect_stat_name(stat), _effect_scope_text(effect)]
			return Tr.t("Особый эффект: ") + effect


static func _describe_dispel_effect(effect: String) -> String:
	if effect == "dispel_accuracy_debuffs" or effect == "dispel_accuracys":
		return Tr.t("Снимает штрафы точности")
	if effect.contains("debuff"):
		return Tr.t("Снимает дебаффы")
	if effect.contains("buff"):
		return Tr.t("Снимает баффы")
	return Tr.t("Снимает эффекты")


static func _effect_scope_text(effect: String) -> String:
	if effect.begins_with("All_Allies_") or effect.begins_with("all_allies_"):
		return Tr.t(" всем союзникам")
	if effect.begins_with("All_Enemies_") or effect.begins_with("all_enemies_"):
		return Tr.t(" всем врагам")
	if effect.begins_with("target_") or effect.begins_with("enemy_"):
		return Tr.t(" цели")
	if effect.begins_with("ally_"):
		return Tr.t(" союзнику")
	if effect.begins_with("self_"):
		return Tr.t(" себе")
	return ""


static func _clean_effect_stat(effect: String, kind: String) -> String:
	var stat := effect
	var prefixes := ["All_Enemies_", "All_Allies_", "all_enemies_", "all_allies_", "target_", "self_", "enemy_", "ally_"]
	for prefix in prefixes:
		stat = stat.replace(prefix, "")
	stat = stat.replace("_" + kind, "")
	stat = stat.replace(kind + "_", "")
	stat = stat.replace("accuracys", "accuracy")
	stat = stat.replace("crit_chance", "crit")
	return stat


static func _effect_stat_name(stat: String) -> String:
	match stat:
		"damage", "attack": return Tr.t("атаке")
		"armor": return Tr.t("броне")
		"accuracy": return Tr.t("точности")
		"evasion": return Tr.t("уклонению")
		"initiative": return Tr.t("инициативе")
		"crit", "crit_chance", "luck": return Tr.t("удаче")
		"health", "hp", "max_hp": return Tr.t("здоровью")
		"glory": return Tr.t("величию")
		_: return stat


static func normalize_description_text(text: String) -> String:
	return text.strip_edges().to_lower().replace("?", "?").replace("\r", "\n")


static func is_placeholder_description(text: String) -> bool:
	var normalized := normalize_description_text(text)
	return normalized == "" or normalized == "описание" or normalized == "название"


static func should_append_detail(existing_text: String, detail: String) -> bool:
	var normalized_detail := normalize_description_text(detail)
	if normalized_detail == "":
		return false
	var normalized_existing := normalize_description_text(existing_text)
	if normalized_existing.contains(normalized_detail):
		return false
	if normalized_existing.length() > 0 and normalized_detail.length() >= 24 and normalized_detail.contains(normalized_existing):
		return false
	return true


static func get_condition_name(condition: String) -> String:
	match condition:
		"OnCrit": return Tr.t("при критическом ударе")
		"OnMiss": return Tr.t("при промахе")
		"OnKill": return Tr.t("при убийстве")
		_: return condition


static func get_mark_type_name(mark_type: String) -> String:
	match mark_type:
		"once": return Tr.t("одноразовая")
		"persistent": return Tr.t("многоходовая")
		_: return mark_type


static func get_stance_effect_description(stance_effect_type: String) -> String:
	match stance_effect_type:
		"warrior_of_night_stance": return Tr.t("При входе в стойку получает +10 уклонения на 1 ход и даёт +10 уклонения золотым валькириям на 1 ход. В начале следующего хода получает +10 атаки, +10 точности и +10 удачи на 3 хода.")
		"warrior_of_day_stance": return Tr.t("При входе в стойку получает +10 уклонения на 1 ход и даёт +10 уклонения серебряным валькириям на 1 ход. В начале следующего хода получает +10 максимального HP навсегда, +10 брони и +10 уклонения на 3 хода.")
		"unicorn_grace": return Tr.t("Единорог получает +20 брони и +20 уклонения, пока активна стойка.")
		"titan_indestructible": return Tr.t("При входе в стойку получает метку провокации на 1 ход. Каждый раз, когда по титану атакуют, он получает +5 брони на 3 хода.")
		"titan_born_to_battle": return Tr.t("Каждый раз, когда по титану атакуют, он получает +10 атаки на 2 хода. В начале следующего хода наносит 80% урона целям на 1-2 позициях.")
		"sphinx_statue_form": return Tr.t("В начале следующего хода получает +30 брони на 1 ход и лечится на 20% максимального HP.")
		"smith_forge": return Tr.t("Ковать железо: получает жетон ковки. Каждый жетон удваивает бонус способности «Улучшить снаряжение».")
		"sea_power_stance": return Tr.t("В начале следующего хода все союзники получают +20 атаки на 1 ход.")
		"scarab_bury_in_sand": return Tr.t("В начале следующего хода получает +40% уклонения на 1 ход; случайный враг получает 40% урона скарабея и -15 точности на 1 ход.")
		"pegasus_arrow_rain": return Tr.t("В начале следующего хода выпускает дождь стрел по противникам.")
		"oni_flaming_rain": return Tr.t("В начале следующего хода наносит огненный удар по противникам.")
		"oboroten_ambush": return Tr.t("Следующий враг, совершивший действие, получает 150% урона оборотня.")
		"novice_training": return Tr.t("Даёт уклонение, пока стойка активна.")
		"nightmare_unforgettable": return Tr.t("В начале следующего хода получает щит от смерти на 1 ход.")
		"naga_universe": return Tr.t("Пока стойка активна, союзник при получении баффа получает +7 удачи на 1 ход и лечение на 7% HP.")
		"libra_balance": return Tr.t("Пока стойка активна, когда союзник получает урон, враги получают 25% этого урона чистым уроном.")
		"lava_boar_heart": return Tr.t("В начале следующего хода восстанавливает 10% HP и добавляет +5% к урону от пассивного отражения до конца боя.")
		"knight_magic_supremacy": return Tr.t("На время стойки получает +15 брони, а стоимость заклинаний противника увеличивается на 2.")
		"kirin_lightning_dodge": return Tr.t("Быстрый как молния: после атаки по нему получает +3 уклонения на 1 ход за каждую единицу разницы инициативы с атакующим.")
		"kikimora_beauty": return Tr.t("Пока стойка активна, при получении урона кикимора наносит 20% своего урона всем противникам.")
		"indigo_hunt_stance": return Tr.t("Отступает на 1 позицию при входе в стойку. В начале следующего хода атакует доступную цель на 2-3 позиции с 150% урона.")
		"immortal_my_battle_not_over": return Tr.t("В начале следующего хода, если щит смерти был потрачен, восстанавливает его; иначе получает 20 периодического урона на 2 хода.")
		"guardsman_halt": return Tr.t("При активации все враги получают -20 уклонения.")
		"giant_ceiling": return Tr.t("Обрушивает потолок в начале следующего хода.")
		"devil_abandon_hope": return Tr.t("Пока стойка активна, противники не получают баффы: вместо баффа получают 15% урона и теряют 10 величия.")
		"chernobog_no_hope": return Tr.t("Пока стойка активна, противники не получают баффы: вместо баффа получают 80% урона.")
		"bombardment_stance": return Tr.t("В начале следующего хода наносит 4 удара по случайным врагам, каждый удар наносит 50% урона.")
		"filibuster_double_hit": return Tr.t("В начале следующего хода наносит 2 удара по случайным врагам (не может промахнуться).")
		"centaur_suppressive_fire": return Tr.t("Пока стойка активна, каждый действующий противник получает 60% урона кентавра.")
		"cerberus_watchdog": return Tr.t("Пока стойка активна, каждый раз, когда противник совершает действие, он получает 50% урона Цербера.")
		"duna_harmony": return Tr.t("Пока стойка активна, союзники получают иммунитет к дебаффам; отменённый дебафф лечит цель на 10% HP.")
		"hoplite_shield_wall": return Tr.t("При входе в стойку получает +20 брони. Когда по гоплиту атакуют, он наносит атакующему 60% ответного урона.")
		"koschei_immortal": return Tr.t("При активации получает +30 брони и метку провокации на 1 ход.")
		"loki_ragnarok": return Tr.t("В начале следующего хода все враги получают 50% урона; текущая удача Локи удваивается на 1 ход.")
		"odin_foresight": return Tr.t("Пока стойка активна, все союзники получают +20 уклонения и +15 удачи.")
		"poseidon_calm": return Tr.t("Пока стойка активна, каждый противник при перемещении получает 70% урона Посейдона.")
		"ra_sun_glory": return Tr.t("Отступает на 2 линии; все союзники получают +10 уклонения на 2 хода; урон Пустыни по врагам удваивается.")
		"satyr_charm": return Tr.t("Пока стойка активна, в начале каждого раунда все враги теряют ещё 4 атаки. Эффект накапливается.")
		"set_true_king": return Tr.t("Пока стойка активна, величие союзников перехватывается Сетом; союзник вместо этого лечится на 10% HP и получает +10 брони на 1 ход.")
		"shiva_karma": return Tr.t("Пока стойка активна, атакующий получает 50% нанесённого урона обратно и копирует дебаффы Шивы.")
		"shiva_destruction_cycle": return Tr.t("Вперёд на 2. Пока стойка активна, при действии противника Шива наносит ему 70% урона; крит повторяет удар.")
		"wizard_armageddon": return Tr.t("В начале следующего хода наносит 80% урона всем остальным юнитам: союзникам и врагам.")
		_: return ""


static func describe_active_effect(effect_id: String, stat: String, value: int, source: String) -> String:
	var key := effect_id
	if key == "":
		key = stat
	match key:
		"cerberus_three_headed": return Tr.t("Три действия за раунд (со следующего раунда), величие за них не начисляется.")
		"orochi_death_shields": return Tr.t("Общий пул щитов смерти: %d из 8.") % value
		"thor_hammer_of_lightning": return Tr.t("Громовой молот: после способности по противнику все враги получают чистый урон от атаки Тора и могут быть оглушены.")
		"thor_fight_me_heal": return Tr.t("Тор лечится на 7% максимального здоровья каждый раз, когда по нему попадают атакой.")
		"neverending_storm_mark": return Tr.t("Нескончаемый шторм: эффект активен до конца боя. В начале хода владельца метки молния бьёт случайного противника.")
		"provocation_mark", "princess_provocation": return Tr.t("Метка провокации: одиночные атаки противников по союзникам этого бойца с шансом 50% уходят в него.")
		"cupid_innocence": return Tr.t("Метка невинности: атака может быть перенаправлена на случайного союзника цели.")
		"plant_poison_buff": return Tr.t("Растительный яд: 3 хода при попадании союзника по врагу накладывает периодический урон 20% от атаки Дану на 4 хода.")
		"voodoo_marked": return Tr.t("Кукла вуду: часть урона и наложенные дебаффы передаются связанному юниту.")
		"raven_marked": return Tr.t("Стая воронов: атака по отмеченной цели даёт атакующему точность.")
		"root_thorns": return Tr.t("Шипы корней: атакующий получает ответный урон при попадании по цели.")
		"duna_harmony_immune": return Tr.t("Гармония с природой: дебафф отменяется, а цель лечится.")
		"ultimate_blocked": return Tr.t("Ульта заблокирована.")
		"sphinx_riddle": return Tr.t("Загадка Сфинкса: цель отмечена загадкой.")
		"rooted": return Tr.t("Корни: цель не может передвигаться.")
		"sarcophagus_stun": return Tr.t("Саркофаг: цель оглушена.")
		"sarcophagus_invul": return Tr.t("Саркофаг: цель неуязвима до следующего хода Сета.")
		"immortal_shield_used": return Tr.t("Щит смерти уже сработал: при следующей смерти полного восстановления не будет.")
		"oni_rage_active": return Tr.t("Ярость Они: +5 инициативы и +15 атаки до конца боя.")
		"sailor_bomber_low_hp_triggered": return Tr.t("Матрос с бомбой уже активировал рывок при низком здоровье.")
		"lava_boar_warm_heart_stack": return Tr.t("Горячее сердце: базовый ответный урон 10%; каждый стак добавляет ещё +5%.")
		"forget": return Tr.t("Забытьё: снижает удачу (крит) на 10% за каждый уровень стака.")
		"stars_bonus": return Tr.t("Звёзды: позиция 1 даёт +10 брони, позиция 2 регенерацию 10%, позиция 3 +10 удачи, позиция 4 +10 атаки.")
		"helheim_fog": return Tr.t("Туман Хельхейма: -20 атаки на 1 ход.")
		"indigo_fog": return Tr.t("Туман Хельхейма: +25 уклонения на 1 ход.")
		"swamp_debuff": return Tr.t("Топь: штраф локации.")
		"kappa_warrior_aura": return Tr.t("Аура каппы-воина: юнит позади получает броню.")
		"kappa_shaman_aura": return Tr.t("Аура каппы-шамана: юнит впереди получает броню.")
		"thor_berserk_aura_damage": return Tr.t("Пассивка Тора: +5 атаки за каждые полные 10% недостающего HP; пересчитывается при изменении здоровья.")
		"thor_berserk_aura_armor": return Tr.t("Пассивка Тора: +5 брони за каждые полные 10% недостающего HP; пересчитывается при изменении здоровья.")
		"draugr_raider_luck": return Tr.t("Драугр-налётчик: при попадании по нему получает +5% удачи до конца боя.")
		"draugr_juggernaut_armor": return Tr.t("Драугр-джаггернаут: при попадании по нему получает +5 брони до конца боя.")
		"draugr_berserker_damage": return Tr.t("Драугр-берсерк: при попадании по нему получает +5 атаки до конца боя.")
		"nightmare_death_shield": return Tr.t("Щит смерти: цель не погибнет от следующего смертельного урона.")
		"soul_position": return Tr.t("Страдающая душа: на первой позиции получает +4 инициативы и +20 уклонения на 1 ход.")
		"rakshasa_aura": return Tr.t("Аура ракшаса: снижает удачу противников.")
		"rakshasa_disharmony": return Tr.t("Дисгармония: противники теряют удачу и точность.")
		"jester_fantasy_luck": return Tr.t("Получает +1% удачи за каждую недостающую единицу фантазии.")
		"sea_power_buff": return Tr.t("Сила моря: союзники получают атаку.")
		"warrior_of_day_armor", "warrior_of_day_evasion": return Tr.t("Воин дня: +10 максимального HP навсегда, +10 брони и +10 уклонения на 3 хода.")
		"warrior_of_night_damage", "warrior_of_night_accuracy", "warrior_of_night_crit": return Tr.t("Воин ночи: +10 атаки, +10 точности и +10 удачи на 3 хода.")
		"giant_ceiling_armor": return Tr.t("Обрушить потолок: цель теряет 10 брони.")
		"duna_heal_damage": return Tr.t("В конце своего хода Дану получает на 3 хода атаку, равную половине здоровья, восстановленного за этот ход")
		"titan_indestructible_armor": return Tr.t("Несокрушимый: после атаки по нему получает +5 брони на 3 хода.")
		"titan_born_to_battle_damage": return Tr.t("Рождённый для битвы: после атаки по нему получает +10 атаки на 2 хода.")
		"kirin_lightning_dodge": return Tr.t("Быстрый как молния: после атаки по нему получает +3 уклонения на 1 ход за каждую единицу разницы инициативы с атакующим.")
		"unicorn_counter_accuracy": return Tr.t("Единорог: атакующий теряет точность за атаку по цели.")
		"raven_accuracy": return Tr.t("Стая воронов: атакующий получил точность за удар по отмеченной цели.")
		"mummy_curse_max_hp": return Tr.t("Аура мумии: максимальное здоровье снижено до конца боя.")
		"clouds_evasion": return Tr.t("Облака: уклонение после попадания.")
		"set_tear_apart_armor": return Tr.t("Разорвать: цель теряет 5 брони на 3 хода за каждый бафф на ней.")
		"loki_trickster_debuff": return Tr.t("Танец бога обмана: каждый враг получает -10 удачи на 2 хода.")
		"loki_trickster_buff": return Tr.t("Танец бога обмана: Локи получает +10 удачи на 2 хода за каждого врага.")
		"koschei_go_back_armor": return Tr.t("Назад!: Кощей восстанавливает 1 заряд жизни и получает +20 брони.")
		"immortal_sand_step": return Tr.t("Двигаться вместе с песком: продвигается вперёд на 1 и получает +20 уклонения на 2 хода.")
		"anubis_death_delay_dmg", "anubis_death_delay_acc": return Tr.t("Отсрочка от смерти: если у цели меньше 40% HP, лечит 40% максимального HP и даёт +15 атаки и +15 точности на 3 хода.")
		"mummy_ancient_curse_mark": return Tr.t("Древнее проклятие: -2 к урону и -2 к броне до конца боя.")
		"mummy_death_aura": return Tr.t("Аура смерти: враги, задетые способностью, получают -15 удачи на 2 хода.")
		"set_true_king_armor": return Tr.t("Настоящий король: броня после перехвата величия.")
		"loki_ragnarok_crit": return Tr.t("Рагнарек: шанс крита Локи удваивается на этот удар.")
		"koschei_immortal_armor": return Tr.t("Неубиваемый: при входе в стойку получает +30 брони и метку провокации на 1 ход.")
		"ra_sun_glory_evasion": return Tr.t("Слава солнцу: все союзники получают +10 уклонения на 2 хода; урон Пустыни по врагам удваивается.")
		"sphinx_statue_armor": return Tr.t("Облик статуи: +30 брони на 1 ход и лечение 20% максимального HP.")
		"scarab_bury_evasion": return Tr.t("Зарыться в песок: +40 уклонения на 1 ход, затем случайный враг получает удар 40% атаки.")
		"scarab_sand_blind": return Tr.t("Песчаная слепота: цель получает -15 точности на 1 ход.")
		"naga_move_luck": return Tr.t("После перемещения получает +7 удачи на 2 хода.")
		"merwarrior_move_luck": return Tr.t("При перемещении получает +10 удачи на 1 ход.")
		"triton_enemy_move_armor": return Tr.t("Пассивка Тритона: когда враг перемещается, этот враг получает -10 брони на 1 ход.")
		"valkyrie_shared_buff": return Tr.t("Пассивка Валькирии: когда парная валькирия получает +10 уклонения от стойки, эта валькирия тоже получает +10 уклонения на 1 ход.")
		"pegasus_ally_buff_stack": return Tr.t("Пассивка Пегаса: атака выросла после баффа союзника.")
		"self_fog_accuracy": return Tr.t("Туманный раунд: точность повышена.")
		"tormentor_regen": return Tr.t("Пассивка Мучителя: регенерация за периодический урон союзника.")
		"naga_universe": return Tr.t("Часть вселенной: удача и лечение при баффе союзника.")
		"banshee_death": return Tr.t("Банши: при смерти все герои получают +20 атаки на 1 ход.")
		_:
			if key.ends_with("_gemini_copy"):
				return Tr.t("Копия Близнецов: копирует полученный союзником бафф на себя.")
			if key.begins_with("random_stat_buff_") or key.begins_with("crab_search_treasure_"):
				return Tr.t("Бонус к случайной характеристике.")
			if key.contains("voodoo") or key.contains("curse"):
				return Tr.t("Проклятие: накладывает отрицательный эффект, заданный этой способностью.")
			if stat == "trigger_marker":
				return Tr.t("Уникальная метка способности.")
			return ""
static func get_ability_marker_description(marker: String) -> String:
	match marker:
		"baldr_arrow_in_my_body": return Tr.t("Бальдр получает 100% чистого урона и снимает с себя все дебаффы. За каждый снятый дебафф противники получают 5 урона.")
		"cerberus_three_headed": return Tr.t("В следующем раунде Цербер совершает действия трижды, но не получает за них величия.")
		"orochi_snake_bite": return Tr.t("Цель получает периодический урон, равный 25% атаки Орочи, на 3 хода.")
		"orochi_snake_king": return Tr.t("У каждой цели немедленно срабатывает тик периодического урона; его длительность при этом уменьшается.")
		"orochi_endless_growth": return Tr.t("Общий пул щитов смерти увеличивается на 1 (максимум 8).")
		"kraken_ink_cloud": return Tr.t("Если у Кракена нет живых щупалец, он дополнительно получает 30 величия.")
		"kraken_ocean_fury": return Tr.t("За каждое живое щупальце случайный противник получает 150% урона Кракена. Если все щупальца мертвы, Кракен получает 150% урона.")
		"virgo_stars_decree": return Tr.t("Все союзники получают бафф своей клетки звёзд на 2 хода.")
		"virgo_starfall": return Tr.t("Атакует цель и следующую позицию на 70% урона; все живые юниты получают +10 удачи на 2 хода.")
		"virgo_innocent_touch": return Tr.t("Атакует цель на 100% урона. Заклинатель теряет все свои баффы и получает +10 атаки на 1 ход за каждый снятый бафф.")
		"titan_mighty_hit": return Tr.t("Каждое использование даёт титану +5 урона себе навсегда.")
		"susanoo_sword_dance": return Tr.t("За каждое убийство этой способностью Сусаноо лечится на 12% максимального HP.")
		"set_usurp": return Tr.t("Копирует ультимативную способность выбранного союзника до применения: иконка и эффект становятся как у скопированной ульты, после применения возвращается Узурпировать.")
		"scorpio_cruelty": return Tr.t("Все живые юниты получают +10 атаки и -10 брони на 1 ход.")
		"morgan_dark_dominion": return Tr.t("За каждый дебафф на цели накладывает периодический урон 3% от максимального HP цели на 5 ходов.")
		"loki_trickster_dance": return Tr.t("+30 уклонения Локи на 1 ход, вперёд на 1; каждый враг получает -10 удачи на 2 хода; Локи получает +10 удачи за каждого врага на 2 хода.")
		"koschei_hoard_gold": return Tr.t("Снимает с себя дебаффы и восстанавливает 15 фантазии.")
		"hades_soul_catcher": return Tr.t("Если есть 15 фантазии, тратит 15 фантазии и лечит выбранного союзника на 15% его максимального HP.")
		"dwarf_smith_upgrade": return Tr.t("Каждый жетон ковки кузнеца удваивает бонус: +5 → +10 → +20 → +40 (жетоны не расходуются).")
		"chernobog_terrifying_end": return Tr.t("Если у Чернобога меньше 50% HP, удар не может промахнуться и наносит чистый урон.")
		"chernobog_endless_horror": return Tr.t("При повторном срабатывании эффект обновляется, а не складывается заново.")
		"siren_to_the_bottom": return Tr.t("Урон увеличивается на 50% за каждый дебафф на цели.")
		"succubus_whip": return Tr.t("Урон увеличивается на 10% за каждый дебафф на цели.")
		"devil_punishment": return Tr.t("Если у цели не больше 10 величия, урон увеличивается на 80%.")
		"rakshasa_vicious_strike": return Tr.t("Если удача цели ниже 10%, урон становится чистым.")
		"kirin_heaven_descent": return Tr.t("Урон увеличивается на 10% за каждый бафф на цели.")
		"koschei_disobedience": return Tr.t("Урон увеличивается на процент брони Кощея.")
		"koschei_needle_tip": return Tr.t("Урон увеличивается на 60% за каждый потерянный заряд жизни Кощея.")
		"hades_ash_to_ash": return Tr.t("Урон увеличивается на 10% за каждый дебафф на цели.")
		"oni_crush_bones": return Tr.t("Если ярость Они активна, получает +20% к удаче для этого удара.")
		"immortal_eastern_blade": return Tr.t("Пока щит смерти не израсходован, урон увеличен на 20%.")
		"mummy_corrupting_touch": return Tr.t("Урон увеличивается на 20% за каждый дебафф на цели.")
		"morgan_black_lightning": return Tr.t("Если в этом раунде было использовано заклинание, урон становится чистым.")
		"shiva_trust_fate": return Tr.t("Урон случайно уменьшается на 0-30%.")
		"kappa_spear_strike": return Tr.t("После попадания сразу срабатывает периодический урон цели.")
		"naga_tail_strike": return Tr.t("При критическом ударе оглушает цель.")
		_: return ""


static func get_passive_description(effect_type: String) -> String:
	match effect_type:
		"baldr_armor_to_attack": return Tr.t("Если броня Бальдра уменьшается, его атака увеличивается на ту же величину")
		"cerberus_miss_self_damage": return Tr.t("Большой. Если Цербер промахнулся атакой, он получает 15 чистого урона.")
		"orochi_shared_shields": return Tr.t("У всех союзников общий пул щитов смерти (изначально и максимум — 8). Когда щит спасает союзника от гибели, тот восстанавливает полное HP и теряет накопленное величие.")
		"kraken_stats_per_ally": return Tr.t("+20 брони и уклонения за каждого живого союзника. Кракена и его союзников невозможно сдвинуть.")
		"kraken_tentacle": return Tr.t("Всё получаемое величие получает и Кракен. Щупальце невозможно сдвинуть.")
		"thor_berserk": return Tr.t("+5 атаки и +5 брони за каждые полные 10% недостающего здоровья")
		"zeus_position_bonus": return Tr.t("Урон зависит от позиции цели: по 1-й — 80%, по 2-й — 100%, по 3-й — 120%, по 4-й — 150%")
		"cyclops_sensitive_accuracy": return Tr.t("Вдвойне чувствителен к изменениям точности")
		"osiris_majesty_aura": return Tr.t("В начале боя все союзники получают +15 величия")
		"susanoo_hit_crit": return Tr.t("Каждое попадание даёт +5% к удаче навсегда")
		"loki_crit_stun": return Tr.t("Каждый критический удар Локи оглушает цель на 1 ход")
		"draugr_raider": return Tr.t("При получении удара +5% к удаче")
		"draugr_juggernaut": return Tr.t("При получении удара +5 брони")
		"draugr_berserker": return Tr.t("При получении удара +5 атаки")
		"kappa_warrior": return Tr.t("Юнит позади получает +10 брони")
		"kappa_shaman": return Tr.t("Юнит впереди получает +10 брони")
		"odin_buff_duration": return Tr.t("Все баффы на союзниках длятся на 1 раунд дольше")
		"poseidon_buff_heal": return Tr.t("В начале хода восстанавливает 5% максимального здоровья за каждый бафф из разных источников")
		"shiva_random_luck": return Tr.t("В начале раунда удача принимает случайное значение 0–30%")
		"set_kill_majesty": return Tr.t("Получает 20 величия за каждое убийство противника")
		"cannon_position_damage": return Tr.t("Урон наносится по цепочке целей: 150% первой цели, 120% второй, 90% третьей и далее по убыванию")
		"captain_ally_initiative": return Tr.t("Все союзники получают +2 инициативы")
		"siren_ally_evasion": return Tr.t("+10 уклонения за каждого союзника")
		"filibuster_crit_luck": return Tr.t("При критическом ударе +10% удачи до конца боя")
		"sailor_rum_heal": return Tr.t("При получении заклинания «Ром» восстанавливает 10% HP")
		"sailor_bomber_low_hp": return Tr.t("При HP <20% толкает вперёд на 2 и применяет Самоподрыв")
		"koschei_life_charges": return Tr.t("5 зарядов жизни: вместо гибели Кощей тратит заряд, восстанавливает 50% здоровья и теряет все эффекты")
		"hades_kill_fantasy": return Tr.t("При смерти противника восстанавливает 6 очков фантазии")
		"morgan_spell_periodic": return Tr.t("Когда на противника применяют заклинание, он получает периодический урон 10% своего максимального здоровья на 2 хода")
		"oni_rage": return Tr.t("При HP <50% активируется Ярость: +5 инициативы и +15 урона до конца боя")
		"lion_ally_death_heal": return Tr.t("При смерти союзника полностью восстанавливает HP")
		"titan_armor_double": return Tr.t("Все эффекты брони удваиваются")
		"titan_damage_double": return Tr.t("Все эффекты урона удваиваются")
		"immortal_death_shield": return Tr.t("Впервые при HP=0 восстанавливает полное HP вместо гибели")
		"anubis_resurrect": return Tr.t("При смерти воскрешает другого мёртвого союзника с полным HP")
		"ra_no_location_damage": return Tr.t("Пока жив, союзники не получают урон от локации")
		"mummy_hit_max_hp_reduce": return Tr.t("При попадании по ней атакующий теряет 5 макс. HP до конца боя")
		"sphinx_debuff_immune": return Tr.t("Иммунен ко всем дебаффам")
		"scarab_death_heal_allies": return Tr.t("При смерти исцеляет остальных союзников на 15% HP")
		"crab_collector_death_copy": return Tr.t("При смерти копирует свои баффы всем союзникам")
		"medusa_stun_heal": return Tr.t("Лечится на 15% HP при оглушении любого юнита")
		"lava_boar_thorns": return Tr.t("При попадании по нему атакующий получает урон (10%+)")
		"kirin_initiative_damage": return Tr.t("+5% урона за каждую единицу разницы инициатив с целью")
		"kobold_hp_advantage": return Tr.t("+30% урона по целям с большим HP, чем у себя")
		"dwarf_shield_back_protect": return Tr.t("-50% урона от атакующих на позициях 3-4")
		"dwarf_smith_ally_buff": return Tr.t("+5 брони (2 хода) при баффе союзника")
		"golem_end_turn_growth": return Tr.t("В конце хода +5 атаки и +3 брони навсегда")
		"giant_armor_pierce": return Tr.t("Игнорирует половину брони цели")
		"shaman_no_move_armor": return Tr.t("+20 брони, если не перемещался в прошлом раунде")
		"boulder_provocation": return Tr.t("Постоянная метка провокации")
		"libra_adjacent_buff": return Tr.t("Союзники на соседних клетках получают звёздный бафф Весов")
		"virgo_buff_amplify": return Tr.t("Баффы, получаемые союзниками, усиливаются на +100% от изначального значения за каждую живую Деву в команде (накапливается линейно)")
		"aquarius_no_move_attack": return Tr.t("+15 атаки навсегда, если не перемещался в прошлом раунде")
		"aries_path_buffs": return Tr.t("При перемещении получает бафф каждой пройденной клетки (1 ход)")
		"scorpio_debuff_damage": return Tr.t("+5% урона за каждый дебафф на себе")
		"gemini_buff_copy": return Tr.t("При получении баффа союзником — копирует его на себя")
		"alraune_regen": return Tr.t("Большой. Каждый ход восстанавливает 30% здоровья. Периодический урон отключает регенерацию.")
		"flower_fairy_debuff_evasion": return Tr.t("Когда противник получает дебафф — все союзники получают +3 уклонения на 1 ход")
		"thorn_fairy_debuff_damage": return Tr.t("Когда противник получает дебафф — он получает 5 чистого урона")
		"druid_regen_aura": return Tr.t("В начале раунда все союзники восстанавливают 5% здоровья")
		"unicorn_counter_accuracy": return Tr.t("При атаке по нему атаковавший теряет 15 точности на 2 хода (даже при промахе)")
		"asura_noncrit_reduce": return Tr.t("Получает на 50% меньше урона от некритических атак")
		"banshee_death_debuff": return Tr.t("При смерти все герои получают +20 к атаке на 1 ход")
		"bird_death_damage": return Tr.t("При смерти от удара наносит 80% своей атаки убившему")
		"chernobog_uncurseable": return Tr.t("Союзники не могут выбрать его целью способностей и марок")
		"coatl_crit_heal": return Tr.t("При критическом ударе восстанавливает здоровье союзникам")
		"cupid_double_location": return Tr.t("Купидон получает второй раз тот же штраф или бонус, который выбранная локация применяет к нему.")
		"duna_heal_damage": return Tr.t("В конце своего хода Дану получает на 3 хода атаку, равную половине здоровья, восстановленного за этот ход")
		"eel_counter_stun": return Tr.t("При атаке по нему может оглушить атакующего")
		"golden_valkyrie": return Tr.t("Когда золотая валькирия получает +10 уклонения от стойки, серебряная валькирия тоже получает +10 уклонения на 1 ход")
		"griffin_first_strike": return Tr.t("Первая атака по Грифону в раунде вызывает ответный урон, равный атаке Грифона.")
		"guardsman_killer_bonus": return Tr.t("Если цель убивала союзника Стражника, Стражник получает +30 точности и +15% удачи для атаки по ней.")
		"hellhound_missing_hp_damage": return Tr.t("Адская гончая: +1% урона за каждый 1% недостающего HP цели.")
		"indigo_fog_evasion": return Tr.t("В туманный раунд получает +25 уклонения")
		"inquisitor_spell_immune": return Tr.t("Иммунен к заклинаниям")
		"jester_fantasy_luck": return Tr.t("Получает +1% удачи за каждую недостающую единицу фантазии.")
		"jotun_fog": return Tr.t("Пока жив, шанс туманного раунда увеличен")
		"kikimora_extended_debuffs": return Tr.t("Кикимора: пока жива, дебаффы её команды на героев длятся на 1 ход дольше.")
		"knight_spell_cost_increase": return Tr.t("Рыцарь: пока жив, все заклинания стоят на 2 фантазии дороже; со стойкой ещё на 2 дороже.")
		"leshy_damage_per_debuff": return Tr.t("Леший: наносит дополнительный урон за каждый дебафф на цели.")
		"mentor_accuracy_aura": return Tr.t("Все союзники получают +15 точности")
		"mermaid_depth_heal": return Tr.t("В яростной глубине лечится вместо получения урона (только сама, не распространяется на союзников)")
		"merwarrior_move_luck": return Tr.t("При перемещении получает +10 удачи на 1 ход.")
		"naga_monk_buff_duration": return Tr.t("Нага-монах: баффы на союзниках длятся на 1 ход дольше.")
		"naga_move_luck": return Tr.t("После перемещения получает +7 удачи на 2 хода.")
		"nanau_bloodlust": return Tr.t("Наносит на 50% больше урона целям с периодическим уроном")
		"nightmare_majesty_damage": return Tr.t("Кошмар: +1% урона за каждую единицу величия, которой цели не хватает до 100.")
		"novice_transformation": return Tr.t("Меняет форму в зависимости от позиции")
		"oboroten_round3_power": return Tr.t("С третьего раунда оборотень навсегда получает +30 уклонения, +30 удачи и +30 урона.")
		"pegasus_ally_buff": return Tr.t("Когда союзник получает бафф, Пегас получает +5 атаки навсегда")
		"princess_death_curse": return Tr.t("Принцесса: при смерти убийца навсегда теряет 15% текущей брони и получает метку провокации до конца боя.")
		"rakshasa_crit_aura": return Tr.t("Пока жив, противники теряют 10 удачи")
		"samdi_extend_debuffs": return Tr.t("Дебаффы отряда Самди на противниках с шансом 50% длятся на 1 ход дольше")
		"saru_crit_evasion": return Tr.t("Сару: при критическом ударе все союзные Сару получают +7% уклонения на 1 ход.")
		"seawitch_double_depth": return Tr.t("Морская ведьма: эффект Глубины для неё применяется в двойном размере.")
		"silver_valkyrie": return Tr.t("Когда серебряная валькирия получает +10 уклонения от стойки, золотая валькирия тоже получает +10 уклонения на 1 ход")
		"soul_position_buff": return Tr.t("На первой позиции получает +4 инициативы и +20 уклонения")
		"succubus_god_resist": return Tr.t("Получает меньше урона от богов")
		"tormentor_dot_regen": return Tr.t("Когда союзник накладывает периодический урон, получает регенерацию")
		"triton_enemy_move_armor": return Tr.t("Пассивка Тритона: когда враг перемещается, этот враг получает -10 брони на 1 ход.")
		"troll_self_stun_on_no_damage": return Tr.t("Если его атака не наносит урон (промах), оглушает себя на 1 ход")
		"utoplennitsa_location_amplify": return Tr.t("В Топи штраф первой позиции дополнительно увеличивает накопленную потерю инициативы, брони и уклонения.")
		"vodyanoy_location_stun": return Tr.t("В Топи при срабатывании болотного штрафа может наложить оглушение на цель.")
		"wizard_fantasy_heal": return Tr.t("Восстанавливает здоровье за потраченную фантазию")
		"satyr_redirect": return Tr.t("Метка невинности: 50% шанс, что атака по нему перенесётся на случайного союзника")
		"": return ""
		_: return ""


## Название эффекта боя / локации по идентификатору.
static func get_battle_effect_name(location_id: String) -> String:
	match location_id:
		# Подземелье
		"helheim": return Tr.t("Хельхейм (туман: -20 к урону героев)")
		"hell": return Tr.t("Ад (-5 величия, -5 фантазии)")
		"tunnels": return Tr.t("Тоннели (регенерация при броне >50%)")
		# Небо
		"clouds": return Tr.t("Облака (враг, выживший после удара, получает +10 уклонения)")
		"stars": return Tr.t("Звёзды (баффы по позициям врагов)")
		"mountains": return Tr.t("Горы (тут не место для малышни)")
		# Цивилизация
		"arena": return Tr.t("Арена (+20% урона от способностей)")
		"castle": return Tr.t("Замок (заклинания x1.5, до 2 за раунд на команду)")
		"desert": return Tr.t("Пустыня (5 чистого урона всем)")
		# Море
		"depths": return Tr.t("Глубина (урон/лечение при смене позиции)")
		"island": return Tr.t("Остров (-1 инициатива каждый раунд)")
		"ships": return Tr.t("Корабли (уникальное заклинание «Ром»)")
		# Лес
		"jungle": return Tr.t("Джунгли (крит x3)")
		"garden": return Tr.t("Сад (бог получает +15 урона, если на него наложен дебафф)")
		"swamp": return Tr.t("Топь (стак дебаффа на первой позиции)")
		"home": return Tr.t("Дом (без эффектов)")
		"book": return Tr.t("Книга (без эффектов)")
		# Старые ID (обратная совместимость)
		"all_damage_plus20": return Tr.t("Арена (+20% урона всем)")
		"all_damage_minus20": return Tr.t("Туман войны (-20% урона всем)")
		"armor_zero": return Tr.t("Пробитие (броня игнорируется)")
		"crit_double": return Tr.t("Джунгли (крит x3)")
		_: return location_id


## Название типа цели (для тултипов).
static func get_target_type_name(target_type: String) -> String:
	var names := {
		"Enemy": Tr.t("Один противник"),
		"Ally": Tr.t("Союзник"),
		"Self": Tr.t("На себя"),
		"All_Enemies": Tr.t("Все противники"),
		"All_Allies": Tr.t("Все союзники"),
		"Any": Tr.t("Любой юнит (союзник или враг)"),
		"Position": Tr.t("Позиция (марка)"),
	}
	return names.get(target_type, target_type)
