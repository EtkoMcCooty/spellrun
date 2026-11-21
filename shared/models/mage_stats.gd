class_name MageStats
extends Resource

## Derived mage combat stats computed strictly from equipped gear items.

const BASE_MAX_HEALTH: int = 100
const BASE_SPELL_POWER: float = 10.0
const BASE_DEFENCE: float = 0.0
const BASE_CAST_SPEED_MULTIPLIER: float = 1.0
const MIN_CAST_SPEED_MULTIPLIER: float = 0.25
const MAX_CAST_SPEED_MULTIPLIER: float = 3.0

@export var max_health: int = BASE_MAX_HEALTH
@export var spell_power: float = BASE_SPELL_POWER
@export var defence: float = BASE_DEFENCE
@export var cast_speed_multiplier: float = BASE_CAST_SPEED_MULTIPLIER


static func compute_from_gear(equipped: Dictionary[int, GearItemResource]) -> MageStats:
	var stats := MageStats.new()
	var cast_speed_bonus: float = 0.0

	for slot_key: int in equipped:
		if not GearItemResource.is_valid_slot(slot_key):
			continue
		var item: GearItemResource = equipped[slot_key]
		if item == null or not item.is_valid():
			continue
		if int(item.slot) != slot_key:
			continue
		stats.max_health += item.bonus_health
		stats.spell_power += item.bonus_spell_power
		stats.defence += item.bonus_defence
		cast_speed_bonus += item.cast_speed_multiplier - BASE_CAST_SPEED_MULTIPLIER

	stats.max_health = maxi(stats.max_health, 1)
	stats.spell_power = maxf(stats.spell_power, 0.0) if is_finite(stats.spell_power) else 0.0
	stats.defence = maxf(stats.defence, 0.0) if is_finite(stats.defence) else 0.0
	var raw_speed: float = BASE_CAST_SPEED_MULTIPLIER + cast_speed_bonus
	var finite_speed: float = raw_speed if is_finite(raw_speed) else BASE_CAST_SPEED_MULTIPLIER
	stats.cast_speed_multiplier = clampf(
		finite_speed,
		MIN_CAST_SPEED_MULTIPLIER,
		MAX_CAST_SPEED_MULTIPLIER,
	)
	return stats


func clone_deep() -> MageStats:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as MageStats


func compute_effective_cooldown(base_cooldown_sec: float) -> float:
	var safe_base: float = maxf(base_cooldown_sec, 0.0) if is_finite(base_cooldown_sec) else 0.0
	var raw_speed: float = (
		cast_speed_multiplier if is_finite(cast_speed_multiplier) else BASE_CAST_SPEED_MULTIPLIER
	)
	var safe_speed: float = clampf(
		raw_speed,
		MIN_CAST_SPEED_MULTIPLIER,
		MAX_CAST_SPEED_MULTIPLIER,
	)
	return safe_base / safe_speed


func delta_against(other: MageStats) -> Dictionary[StringName, float]:
	var baseline: MageStats = other if other != null else MageStats.new()
	var my_power: float = spell_power if is_finite(spell_power) else 0.0
	var base_power: float = baseline.spell_power if is_finite(baseline.spell_power) else 0.0
	var my_def: float = defence if is_finite(defence) else 0.0
	var base_def: float = baseline.defence if is_finite(baseline.defence) else 0.0
	var my_speed: float = (
		cast_speed_multiplier if is_finite(cast_speed_multiplier) else BASE_CAST_SPEED_MULTIPLIER
	)
	var base_speed: float = (
		baseline.cast_speed_multiplier
		if is_finite(baseline.cast_speed_multiplier)
		else BASE_CAST_SPEED_MULTIPLIER
	)
	var deltas: Dictionary[StringName, float] = {
		&"max_health": float(max_health - baseline.max_health),
		&"spell_power": my_power - base_power,
		&"defence": my_def - base_def,
		&"cast_speed_multiplier": my_speed - base_speed,
	}
	return deltas
