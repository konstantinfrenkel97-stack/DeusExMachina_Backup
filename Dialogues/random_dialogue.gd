extends DialogueResource
class_name RandomDialogue
## Случайный разговор двух (или больше) богов отряда. Проигрывается после выбора на
## сцене «Передышка» (MissionSceneResource.random_dialogue_after_choice), если ВСЕ
## участники сейчас живы в отряде миссии. Реплики — обычные DialogueLine, по порядку.

## Боги-собеседники. Диалог подходит, только если каждый из них в отряде и жив.
@export var participants: Array[CharacterResource] = []

func participant_paths() -> Array[String]:
	var out: Array[String] = []
	for god in participants:
		if god != null:
			out.append(god.resource_path)
	return out
