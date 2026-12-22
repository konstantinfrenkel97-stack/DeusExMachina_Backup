class_name Stats
extends RefCounted
## Характеристики и виды эффектов боя (BattleEffect.stat и т.п.), с которыми сравнивает код.
## Значения — строки, как в данных; код сравнивает только с этими константами,
## проверка — _test/mechanics_constants_test.

const NONE := ""
const ACCURACY := "accuracy"
const ARMOR := "armor"
const ATTACK := "attack"
const CRIT := "crit"
const CRIT_CHANCE := "crit_chance"
const CRIT_MODIFIER := "crit_modifier"
const DAMAGE := "damage"
const DAMAGE_PERCENT := "damage_percent"
const EVASION := "evasion"
const FORGET := "forget"
const GLORY := "glory"
const HEALTH := "health"
const HP := "hp"
const INITIATIVE := "initiative"
const INVULNERABLE := "invulnerable"
const LUCK := "luck"
const MAX_HP := "max_hp"
const NEVERENDING_STORM_MARK := "neverending_storm_mark"
const PERIODIC_DAMAGE := "periodic_damage"
const PROVOCATION_MARK := "provocation_mark"
const REGENERATION := "regeneration"
const RIDDLE_MARK := "riddle_mark"
const ROOTED := "rooted"
const STUN := "stun"
const THOR_HAMMER_OF_LIGHTNING := "thor_hammer_of_lightning"
const THORN_BUSH_MARK := "thorn_bush_mark"
const TRIGGER_MARKER := "trigger_marker"
