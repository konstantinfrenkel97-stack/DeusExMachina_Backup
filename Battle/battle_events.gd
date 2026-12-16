extends RefCounted
class_name BattleEvents

## Шина событий боя (код-ревью п.4).
##
## Боевая логика (способности, пассивки, эффекты, марки, локации, ходы) не вызывает
## интерфейс напрямую: она сообщает, что произошло, а показывает это BattlePresenter
## (лог, HUD, звук, вспышки, спрайты). Без подключённого презентера бой идёт так же,
## просто ничего не рисуется и не звучит (например, у бота баланса).
##
## Все сигналы синхронные: обработчики выполняются сразу, в том же месте, где раньше
## стоял прямой вызов, — порядок событий не изменился.

## Строка журнала боя (уже отформатированный текст).
signal log_line(text: String)
## Фантазия или лимит заклинаний изменились — панель заклинаний перерисовывается.
signal fantasy_changed
## Изменилось состояние бойцов (HP, позиции, эффекты) — перерисовать спрайты/полоски.
signal visuals_changed
## Юниты поменялись местами (сдвиг, уплотнение, «Водоворот») — переставить спрайты.
signal positions_changed
## Юнит получил урон — красная вспышка на спрайте.
signal unit_damaged(unit: Combatant)
## Изменились марки на позициях.
signal marks_changed
## Изменилась очередь ходов.
signal turn_order_changed
## Сменился активный юнит — обновить подсветку.
signal active_highlight_changed
## Применена способность — показать её название.
## Способность или заклинание: название берётся на текущем языке при показе.
signal ability_banner(source: Resource)
## Промах по цели.
signal attack_missed(target: Combatant)
## Удар способности по цели: звук + вспышка.
signal attack_effects(ability: AbilityResource, target: Combatant)
## Только звук удара способности (серия ударов с одним звуком).
signal attack_sfx(ability: AbilityResource)
## Только вспышка удара на цели.
signal attack_flash(ability: AbilityResource, target: Combatant)
## Юнит убран с поля / должен быть на поле (призыв, воскрешение).
signal unit_visual_removed(unit: Combatant)
signal unit_visual_needed(unit: Combatant)
## Призван новый юнит (Валун и т.п.) или юнит выставлен на поле в начале боя:
## position_node — путь узла позиции в сцене (HeroPositions/Pos1 ...).
signal unit_spawned(unit: Combatant, position_node: String, is_hero_side: bool, index: int)
## Ход бога игрока начался — показать панель способностей.
signal player_turn_started(unit: Combatant)
## Ход юнита завершён — сбросить закреплённую карточку юнита.
signal unit_info_cleared
## Выбор цели закончен — убрать подсветку целей, превью урона, панель заклинаний.
signal targeting_cleared
## Строка состояния внизу экрана («Ход: …», «Победа!» и т.п.).
signal status_text(text: String)
## Локация сменила фон боя.
signal background_changed(texture_path: String)

func add_log(text: String) -> void:
	log_line.emit(text)
