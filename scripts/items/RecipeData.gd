class_name RecipeData
extends Resource
## Рецепт крафта: результат и список ингредиентов (предмет -> количество).

@export var recipe_id: String = ""
@export var result_id: String = ""
@export var result_count: int = 1
@export var ingredients: Dictionary = {}
@export var description: String = ""
