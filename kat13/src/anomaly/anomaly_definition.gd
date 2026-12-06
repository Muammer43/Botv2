class_name AnomalyDefinition
extends Resource
## Data description of one anomaly (Dynamic Anomaly Engine). Instances live as
## .tres files in src/anomaly/data/ and are listed in anomaly_catalog.gd.
## Gameplay behaviour lives in the AnomalyEffect script referenced by
## `effect_script`; everything else (when, where, how long, how it is detected)
## is data.

enum Category {
	OBJECT_CHANGE, MISSING_OBJECT, NEW_OBJECT, SPATIAL, LIGHT,
	SOUND, CAMERA, CHARACTER, TIME, MIRROR,
}
enum Detection { REPORT_DIRECT, REPORT_VIA_CAMERA }  # V0.1 implements REPORT_DIRECT only

@export var id: StringName = &""
@export var category: Category = Category.OBJECT_CHANGE
@export var name_key := ""
@export_range(1, 5) var difficulty := 1
## Anchors whose tags intersect this list are valid locations.
@export var allowed_tags: PackedStringArray = []
@export_group("Activation")
@export var min_night := 1
@export var max_night := 99
@export var min_shift_time := 0.0
@export var required_flags: PackedStringArray = []
@export var forbidden_flags: PackedStringArray = []
@export var weight := 1.0
@export var cooldown := 60.0          # seconds before this anomaly may be planned again
@export var lifetime := 60.0          # seconds until it counts as missed and reverts
@export_range(0.0, 1.0) var tension := 0.3
@export var incompatible_with: PackedStringArray = []   # def ids or "category:LIGHT"
@export_group("Behaviour")
@export var effect_script: Script
@export var start_params: Dictionary = {}   # passed to effect.apply()
@export var end_params: Dictionary = {}     # passed to effect.revert()
@export_group("Detection / outcome")
@export var detection: Detection = Detection.REPORT_DIRECT
@export var detect_range := 5.0
@export var success_flags: PackedStringArray = []
@export var fail_flags: PackedStringArray = []


func category_name() -> String:
	return Category.keys()[category]


## True if this definition forbids coexisting with `other` (checked both ways by callers).
func forbids(other: AnomalyDefinition) -> bool:
	if other.id == id:
		return true
	for token in incompatible_with:
		if token == String(other.id) or token == "category:" + other.category_name():
			return true
	return false


func is_compatible_with(other: AnomalyDefinition) -> bool:
	return not (forbids(other) or other.forbids(self))


func is_allowed_on(tags: PackedStringArray) -> bool:
	for t in tags:
		if allowed_tags.has(t):
			return true
	return false


## Returns human readable problems (empty array = valid). Used by tests.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if id == &"":
		errors.append("missing id")
	if allowed_tags.is_empty():
		errors.append("%s: no allowed_tags" % id)
	if effect_script == null:
		errors.append("%s: no effect_script" % id)
	elif not (effect_script.new() is AnomalyEffect):
		errors.append("%s: effect_script is not an AnomalyEffect" % id)
	if lifetime <= 0.0:
		errors.append("%s: lifetime must be > 0" % id)
	if cooldown < 0.0:
		errors.append("%s: negative cooldown" % id)
	if weight <= 0.0:
		errors.append("%s: weight must be > 0" % id)
	if min_night > max_night:
		errors.append("%s: min_night > max_night" % id)
	if name_key == "":
		errors.append("%s: no name_key" % id)
	return errors
