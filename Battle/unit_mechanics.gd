extends RefCounted
class_name UnitMechanics
## Состояние особых механик конкретных бойцов на один бой (Combatant.mech): счётчики,
## одноразовые флаги и отложенные эффекты отдельных врагов и богов. Раньше лежало в
## метаданных Combatant (set_meta по строковому ключу) — без типа и без списка: опечатка
## в ключе молча давала значение по умолчанию.

## Наибольшее число общих щитов смерти Орочи.
const OROCHI_MAX_SHIELDS := 8

# ── Асура ──
## «Хаотический крит»: подменённый шанс крита и сколько ходов он ещё действует (0 — нет).
var chaos_crit_override: float = 0.0
var chaos_crit_turns: int = 0
## «Серия»: следующая атака продолжает серию (снимается при перестроении).
var asura_streak_active: bool = false
## Отложенные проклятия «Хаоса».
var asura_curse_pending: int = 0

# ── Цербер «Трёхглавый» ──
## Заявлен — включится со следующего раунда.
var cerberus_three_pending: bool = false
## Действует в этом раунде (три действия, без величия).
var cerberus_three_active: bool = false
## Число действий до «Трёхглавого», чтобы вернуть.
var cerberus_base_actions: int = 1

# ── Подземелье ──
## Пушка: шаг цикла заряд → выстрел.
var cannon_step: int = 0
## Голем: следующая пассивка срабатывает дважды.
var golem_double_passive: bool = false
## Гном-кузнец: накопленные жетоны ковки.
var smith_forge_tokens: int = 0
## Шаман каменных великанов уже поставил «Каменную стену».
var shaman_used_stone_wall: bool = false

# ── Прочие враги ──
var kappa_poison_used: bool = false
var gemini_split_used: bool = false
## Сатир: накопленные стаки очарования.
var satyr_charm_stacks: int = 0
## Кракен: сколько бонуса ауры уже применено (чтобы пересчитывать разницу).
var kraken_aura_bonus: int = 0
## Орочи: текущее число общих щитов смерти (для решения ИИ).
var orochi_shields: int = OROCHI_MAX_SHIELDS

# ── Боги ──
## Шива «Довериться судьбе»: запомненный процент.
var shiva_trust_fate_pct: int = 0
## Дану «Растительный яд»: урон Дану на момент наложения (0 — яда нет).
var plant_poison_source_damage: int = 0
## Защита от повторного входа «Цикла разрушения» Шивы.
var destruction_cycle_guard: bool = false
