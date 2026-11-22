class_name SpellProjectile
extends Area2D

## Linear elemental projectile or piercing storm beam with deduped impact and directional knockback.

signal target_hit(target: Node, damage: float, world_position: Vector2)

const PROJECTILE_PROFILE: Dictionary = {
	"speed": 520.0,
	"lifetime_sec": 1.6,
	"pierce_count": 1,
	"knockback_force": 180.0,
	"knockback_lift": -90.0,
	"feedback_tier": JuiceHelpers.TIER_SMALL,
}
const BEAM_PROFILE: Dictionary = {
	"speed": 840.0,
	"lifetime_sec": 1.0,
	"pierce_count": 3,
	"knockback_force": 260.0,
	"knockback_lift": -100.0,
	"feedback_tier": JuiceHelpers.TIER_MEDIUM,
}

var speed: float = 520.0
var lifetime_sec: float = 1.6
var pierce_count: int = 1
var knockback_force: float = 180.0
var knockback_lift: float = -90.0
var spell: SpellResource = null
var direction: int = 1
var damage: float = 0.0
var caster: Node = null
var feedback_tier: StringName = JuiceHelpers.TIER_SMALL

var _elapsed_sec: float = 0.0
var _remaining_pierce: int = 1
var _expired: bool = false
var _hit_instance_ids: Dictionary[int, bool] = {}

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	_remaining_pierce = maxi(pierce_count, 1)
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	_update_visuals()


func _physics_process(delta: float) -> void:
	step_projectile(delta)


func configure(
	next_spell: SpellResource,
	next_direction: int,
	next_damage: float,
	next_caster: Node = null,
) -> void:
	spell = next_spell.clone_deep() if next_spell != null else null
	direction = -1 if next_direction < 0 else 1
	damage = maxf(next_damage, 0.0) if is_finite(next_damage) else 0.0
	caster = next_caster
	_elapsed_sec = 0.0
	_expired = false
	_hit_instance_ids.clear()

	var is_beam: bool = spell != null and spell.delivery_type == SpellResource.DELIVERY_BEAM
	var profile: Dictionary = BEAM_PROFILE if is_beam else PROJECTILE_PROFILE
	speed = float(profile["speed"])
	lifetime_sec = float(profile["lifetime_sec"])
	pierce_count = int(profile["pierce_count"])
	knockback_force = float(profile["knockback_force"])
	knockback_lift = float(profile["knockback_lift"])
	feedback_tier = profile["feedback_tier"] as StringName

	_remaining_pierce = maxi(pierce_count, 1)
	_update_visuals()


func step_projectile(delta: float) -> void:
	if _expired or not is_finite(delta) or delta <= 0.0:
		return
	var safe_speed: float = maxf(speed, 0.0) if is_finite(speed) else 520.0
	position.x += float(direction) * safe_speed * delta
	# Poll overlaps on physics steps to catch targets already overlapping at spawn.
	_scan_overlaps()
	if _expired:
		return
	_elapsed_sec += delta
	var safe_life: float = maxf(lifetime_sec, 0.05) if is_finite(lifetime_sec) else 1.6
	if _elapsed_sec >= safe_life:
		_expire()


func _scan_overlaps() -> void:
	if not monitoring or not is_inside_tree():
		return
	for body: Node2D in get_overlapping_bodies():
		if _expired:
			return
		_try_hit_target(body)
	for area: Area2D in get_overlapping_areas():
		if _expired:
			return
		_try_hit_target(area)


func _try_hit_target(target: Node) -> void:
	if _expired or target == null or not is_instance_valid(target):
		return
	if target == caster or target.is_queued_for_deletion():
		return
	if not target.has_method(&"apply_damage"):
		return
	var target_id: int = target.get_instance_id()
	if _hit_instance_ids.has(target_id):
		return
	_hit_instance_ids[target_id] = true

	# Decrement pierce and latch expiry BEFORE external callbacks to prevent re-entrant hits.
	_remaining_pierce -= 1
	var should_expire: bool = _remaining_pierce <= 0
	if should_expire:
		_expired = true

	var hit_pos: Vector2 = global_position
	var element: StringName = spell.element if spell != null else &"arcane"
	target.call(&"apply_damage", damage, element, hit_pos)

	if (
		is_instance_valid(target)
		and not target.is_queued_for_deletion()
		and target.has_method(&"apply_knockback")
	):
		var safe_force: float = maxf(knockback_force, 0.0) if is_finite(knockback_force) else 0.0
		if safe_force > 0.0:
			var safe_lift: float = knockback_lift if is_finite(knockback_lift) else 0.0
			var target_pos: Vector2 = (
				(target as Node2D).global_position if target is Node2D else hit_pos
			)
			var knockback_source: Vector2 = target_pos - Vector2(float(direction) * 16.0, 0.0)
			target.call(&"apply_knockback", knockback_source, safe_force, safe_lift)

	target_hit.emit(target, damage, hit_pos)
	_emit_feedback(hit_pos)

	if should_expire:
		set_deferred(&"monitoring", false)
		queue_free()


func _expire() -> void:
	if _expired:
		return
	_expired = true
	set_deferred(&"monitoring", false)
	queue_free()


func _emit_feedback(hit_pos: Vector2) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus != null and bus.has_signal(&"feedback_requested"):
		Signal(bus, &"feedback_requested").emit(feedback_tier, hit_pos)


func _update_visuals() -> void:
	if not is_node_ready() or not is_instance_valid(sprite):
		return
	var frame_idx: int = SpellBook.get_vfx_frame(spell.element) if spell != null else 0
	sprite.frame = clampi(frame_idx, 0, 3) if frame_idx >= 0 else 0
	sprite.flip_h = direction < 0


func _on_body_entered(body: Node2D) -> void:
	_try_hit_target(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit_target(area)
