class_name FusionRecipe
extends Resource

## Typed spell fusion recipe contract pairing two distinct spells into a fused spell.

@export var ingredient_a: StringName = &""
@export var ingredient_b: StringName = &""
@export var result_spell: SpellResource = null
@export_range(0, 999999, 1, "or_greater") var currency_cost: int = 0


func clone_deep() -> FusionRecipe:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as FusionRecipe


func is_valid() -> bool:
	var a_str: String = String(ingredient_a)
	var b_str: String = String(ingredient_b)
	var valid_ingredients: bool = (
		not a_str.is_empty()
		and a_str == a_str.strip_edges()
		and not b_str.is_empty()
		and b_str == b_str.strip_edges()
		and ingredient_a != ingredient_b
	)
	if not valid_ingredients or currency_cost < 0:
		return false
	if result_spell == null or not result_spell.is_valid() or not result_spell.is_fused:
		return false
	return result_spell.id != ingredient_a and result_spell.id != ingredient_b


func matches(spell_a: StringName, spell_b: StringName) -> bool:
	if spell_a == &"" or spell_b == &"" or spell_a == spell_b:
		return false
	return (
		(ingredient_a == spell_a and ingredient_b == spell_b)
		or (ingredient_a == spell_b and ingredient_b == spell_a)
	)
