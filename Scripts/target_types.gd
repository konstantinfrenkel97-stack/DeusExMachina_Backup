class_name TargetTypes
extends RefCounted
## Типы цели способности и заклинания (AbilityResource.target_type, SpellResource.target_type).
## Значения — строки, как в .tres; код сравнивает только с этими константами (опечатка —
## ошибка компиляции), проверка — _test/mechanics_constants_test.

const NONE := ""
const ALL_ALLIES := "All_Allies"
const ALL_ENEMIES := "All_Enemies"
const ALLY := "Ally"
const ANY := "Any"
const ENEMY := "Enemy"
const POSITION := "Position"
const SELF := "Self"
