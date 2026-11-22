class_name FusionRegistry
extends RefCounted

## Pure headless-safe spell fusion recipe registry and atomic transaction engine.

const DEFAULT_RECIPE_PATHS: Array[String] = [
	"res://features/spell_fusion/data/recipe_steam_burst.tres",
	"res://features/spell_fusion/data/recipe_plasma_lance.tres",
	"res://features/spell_fusion/data/recipe_glacial_nova.tres",
	"res://features/spell_fusion/data/recipe_tempest_orb.tres",
]

var _recipes_by_pair: Dictionary[String, FusionRecipe] = {}
var _recipe_order: Array[String] = []


static func make_pair_key(spell_a: StringName, spell_b: StringName) -> String:
	var a_str: String = String(spell_a).strip_edges()
	var b_str: String = String(spell_b).strip_edges()
	if a_str.is_empty() or b_str.is_empty() or a_str == b_str:
		return ""
	if a_str <= b_str:
		return "%s|%s" % [a_str, b_str]
	return "%s|%s" % [b_str, a_str]


static func create_with_defaults() -> FusionRegistry:
	var registry := FusionRegistry.new()
	for path: String in DEFAULT_RECIPE_PATHS:
		if not ResourceLoader.exists(path):
			push_warning("FusionRegistry missing default recipe resource: %s" % path)
			continue
		var res: Resource = load(path)
		if not (res is FusionRecipe) or not registry.register_recipe(res as FusionRecipe):
			push_warning("FusionRegistry failed to register recipe resource: %s" % path)
	return registry


func register_recipe(recipe: FusionRecipe) -> bool:
	if recipe == null or not recipe.is_valid():
		return false
	var key: String = make_pair_key(recipe.ingredient_a, recipe.ingredient_b)
	if key.is_empty():
		return false
	var clone: FusionRecipe = recipe.clone_deep()
	if clone == null:
		return false
	if not _recipes_by_pair.has(key):
		_recipe_order.append(key)
	_recipes_by_pair[key] = clone
	return true


func register_spells_into_book(book: SpellBook) -> void:
	if book == null:
		return
	for key: String in _recipe_order:
		var recipe: FusionRecipe = _recipes_by_pair.get(key, null)
		if recipe == null or recipe.result_spell == null:
			continue
		book.register_spell(recipe.result_spell)


func find_recipe(spell_a: StringName, spell_b: StringName) -> FusionRecipe:
	var key: String = make_pair_key(spell_a, spell_b)
	if key.is_empty():
		return null
	var found: FusionRecipe = _recipes_by_pair.get(key, null)
	return found.clone_deep() if found != null else null


func get_all_recipes() -> Array[FusionRecipe]:
	var items: Array[FusionRecipe] = []
	for key: String in _recipe_order:
		var recipe: FusionRecipe = _recipes_by_pair.get(key, null)
		if recipe == null:
			continue
		var cloned: FusionRecipe = recipe.clone_deep()
		if cloned != null:
			items.append(cloned)
	return items


func can_fuse(
	spell_a: StringName,
	spell_b: StringName,
	book: SpellBook,
	currency_balance: int,
) -> Dictionary:
	var recipe: FusionRecipe = null
	var reason: String = ""
	if book == null:
		reason = "Spell book is unavailable."
	elif spell_a == &"" or spell_b == &"":
		reason = "Select two spells to fuse."
	elif spell_a == spell_b:
		reason = "Choose two different spells."
	else:
		recipe = find_recipe(spell_a, spell_b)
		if recipe == null:
			reason = "No fusion recipe for this pair."
		elif not book.is_unlocked(recipe.ingredient_a) or not book.is_unlocked(recipe.ingredient_b):
			reason = "Both ingredient spells must be unlocked first."
		elif book.is_unlocked(recipe.result_spell.id):
			reason = "%s is already unlocked." % recipe.result_spell.display_name
		elif currency_balance < recipe.currency_cost:
			reason = (
				"Need %d currency (have %d)."
				% [
					recipe.currency_cost,
					maxi(currency_balance, 0),
				]
			)

	if not reason.is_empty():
		return {"ok": false, "reason": reason, "recipe": recipe}
	return {"ok": true, "reason": "Ready to fuse.", "recipe": recipe}


func execute_fusion(
	spell_a: StringName,
	spell_b: StringName,
	book: SpellBook,
	currency_balance: int,
) -> Dictionary:
	var check: Dictionary = can_fuse(spell_a, spell_b, book, currency_balance)
	if not bool(check.get("ok", false)):
		return {
			"ok": false,
			"reason": String(check.get("reason", "Fusion failed.")),
			"new_balance": currency_balance,
			"currency_spent": 0,
			"result_spell": null,
		}

	var recipe: FusionRecipe = check.get("recipe") as FusionRecipe
	var result_spell: SpellResource = recipe.result_spell.clone_deep()
	if result_spell == null or not book.register_spell(result_spell):
		return {
			"ok": false,
			"reason": "Could not register fused spell.",
			"new_balance": currency_balance,
			"currency_spent": 0,
			"result_spell": null,
		}

	if not book.unlock_spell(result_spell.id):
		return {
			"ok": false,
			"reason": "Could not unlock fused spell.",
			"new_balance": currency_balance,
			"currency_spent": 0,
			"result_spell": null,
		}

	var spent: int = recipe.currency_cost
	var new_balance: int = currency_balance - spent
	return {
		"ok": true,
		"reason": "Fused %s!" % result_spell.display_name,
		"new_balance": new_balance,
		"currency_spent": spent,
		"result_spell": result_spell,
	}
