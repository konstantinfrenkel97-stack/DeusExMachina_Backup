extends Resource
class_name RandomDialoguePool
## Пул случайных диалогов богов для сцен «Передышка» (см. RandomDialogue).
## Правила владельца (22.12.2026):
## - после выбора на передышке и получения награды диалог звучит с шансом chance;
## - кандидаты — только диалоги, все собеседники которых сейчас живы в отряде;
## - проигрывается один диалог; один и тот же диалог дважды за миссию не звучит;
## - подходящего нет — ничего не проигрывается.

const POOL_PATH := "res://Dialogues/Random/random_dialogue_pool.tres"

@export_range(0.0, 1.0, 0.01) var chance: float = 1.0 / 3.0
@export var dialogues: Array[RandomDialogue] = []

static func load_pool() -> RandomDialoguePool:
	if not ResourceLoader.exists(POOL_PATH):
		return null
	return load(POOL_PATH) as RandomDialoguePool

## Диалоги, которые можно проиграть сейчас: все собеседники живы в отряде
## (alive_heroes — пути живых богов отряда), диалог ещё не звучал в этой миссии.
func candidates(alive_heroes: Array[String], played: Array[String]) -> Array[RandomDialogue]:
	var out: Array[RandomDialogue] = []
	for d in dialogues:
		if d == null or d.participants.is_empty() or played.has(d.resource_path):
			continue
		var ok := true
		for path in d.participant_paths():
			if not alive_heroes.has(path):
				ok = false
				break
		if ok:
			out.append(d)
	return out

## Бросок шанса и выбор диалога. null — диалога не будет (не выпал шанс или некого).
## Шанс бросается первым, тем же глобальным randf(), что и проверки сцен миссии.
func roll(alive_heroes: Array[String], played: Array[String]) -> RandomDialogue:
	if randf() >= chance:
		return null
	var pool := candidates(alive_heroes, played)
	if pool.is_empty():
		return null
	return pool[randi() % pool.size()]
