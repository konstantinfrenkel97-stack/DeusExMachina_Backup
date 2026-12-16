class_name Essences
## Эссенции творения и рецепты богов — из самих ресурсов (EssenceResource.short_name /
## creation_order, CharacterResource.creation_recipe), а не из таблиц в коде экрана.

static var _creation: Array[EssenceResource] = []
static var _recipes: Dictionary = {}  # "id_a|id_b" (по алфавиту) → путь к богу


## Эссенции творения по порядку.
static func creation_list() -> Array[EssenceResource]:
	if _creation.is_empty():
		for id in GameRegistry.ids_of_kind(&"essence"):
			var e := GameRegistry.get_resource(id) as EssenceResource
			if e != null and e.creation_order >= 0:
				_creation.append(e)
		_creation.sort_custom(func(a: EssenceResource, b: EssenceResource) -> bool: return a.creation_order < b.creation_order)
	return _creation


## Путь к богу, которого творят две эссенции (пути .tres в любом порядке); "" — рецепта нет.
static func creation_result(essence_path_a: String, essence_path_b: String) -> String:
	if _recipes.is_empty():
		for id in GameRegistry.ids_of_kind(&"character"):
			var path := GameRegistry.path_of(id)
			if not path.begins_with("res://Gods/"):
				continue
			var god := GameRegistry.get_resource(id) as CharacterResource
			if god != null and god.creation_recipe.size() == 2:
				_recipes[_key(god.creation_recipe[0], god.creation_recipe[1])] = path
	return str(_recipes.get(_key(GameRegistry.id_of_path(essence_path_a), GameRegistry.id_of_path(essence_path_b)), ""))


static func _key(a: StringName, b: StringName) -> String:
	var pair := [String(a), String(b)]
	pair.sort()
	return "%s|%s" % pair
