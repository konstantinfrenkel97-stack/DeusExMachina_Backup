extends RefCounted
class_name BattleState

## Состояние партии боя (код-ревью п.3): всё, что относится к самому бою, а не к его
## показу, — команды, очередь ходов, активный юнит, раунд, фантазия и заклинания,
## кладбища, счётчики локаций и разовых механик. Кнопки, панели, спрайты, ожидание
## ввода игрока остаются в BattleScene.
##
## Модули боя обращаются к состоянию явно — `_state.<поле>` (ссылку отдаёт сцена:
## BattleScene.state), а не через поля сцены.

var heroes_team = [null, null, null, null]
var enemies_team = [null, null, null, null]
## Для паузы HERO_TO_ENEMY_TURN_DELAY_SEC — true, если последний закончивший ход
## юнит был героем (см. _next_turn()); сбрасывается в false, как только пауза
## перед следующим враждебным ходом использована.
var last_turn_was_hero: bool = false
var turn_order = []
var active_unit: Combatant = null
var current_round: int = 1
var battle_running: bool = true
## Предохранитель: возврат в меню запланирован ровно один раз
var battle_ending: bool = false
var wait_counter: int = 0
var max_fantasy: int = 20
var current_fantasy: int = 20
var available_spells: Array[SpellResource] = []
var spells_used_this_round: int = 0
var max_spells_per_round: int = 1
## Вырвать страницу (ур. 2): убийство возвращает использование заклинания
var pending_spell_refund: bool = false
## Если true (см. CombatManager.pending_rum_spell_whole_team) — заклинание «Ром»
## в этом бою применяется не только к выбранной цели, но и ко всей её команде.
var rum_spell_whole_team_active: bool = false
## Если true (тег "desert" в CombatManager.pending_location_immunities) — отряд героев не получает
## урон локации "Пустыня" в этом бою целиком (см. battle_locations.gd::_location_desert()).
var desert_immune_this_battle: bool = false
## Если true (тег "hell" в CombatManager.pending_location_immunities) — отряд героев не получает
## эффект локации "Ад" в этом бою целиком (см. battle_locations.gd::_location_hell()).
var hell_immune_this_battle: bool = false
## Если true (тег "island" в CombatManager.pending_location_immunities) — отряд героев не получает
## эффект локации "Острова" в этом бою целиком (см. battle_locations.gd::_location_island()).
var island_immune_this_battle: bool = false
## Хельхейм: текущий раунд туманный
var is_fog_round: bool = false
## Топь: юнит на первой позиции
var swamp_tracked_unit: Combatant = null
## Топь: сколько ходов подряд юнит под эффектом локации (для пассивки Водяного)
var swamp_consecutive_rounds: int = 0
## Топь/Утопленница: юнит покинул позицию 1, но дебафф ещё держится
var swamp_grace_unit: Combatant = null
## Топь/Утопленница: сколько ходов осталось до полного снятия
var swamp_grace_turns_left: int = 0
## Жрец Ра: «Слава солнцу» — урон Пустыни по врагам x2
var ra_sun_glory_active: bool = false
## Погибшие враги (для воскрешения Жрецом Анубиса)
var enemy_graveyard: Array = []
## Погибшие герои (для воскрешения)
var hero_graveyard: Array = []
## Замок: Рыцарь «Отважный удар»
var heroes_died_this_round: bool = false
## Замок: Рыцарь «Отважный удар»
var enemies_died_this_round: bool = false
var duna_turn_heal: int = 0
## Номер текущего хода (растёт с каждым ходом любого юнита). Асинхронный ход врага сверяет его
## после паузы: у юнита с несколькими ходами за раунд «устаревший» вызов завершения прошлого
## хода иначе закрыл бы его следующий ход раньше времени.
var turn_serial: int = 0
var orochi_death_shields: int = 0
