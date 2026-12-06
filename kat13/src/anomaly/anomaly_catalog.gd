class_name AnomalyCatalog
extends RefCounted
## Explicit list of anomaly definitions (explicit paths survive export remapping,
## unlike directory scans). Add new .tres files here.

const PATHS: Array[String] = [
	"res://src/anomaly/data/floor_sign_13.tres",
	"res://src/anomaly/data/apartment_door_ajar.tres",
	"res://src/anomaly/data/elevator_opens_empty.tres",
	"res://src/anomaly/data/light_dies.tres",
	"res://src/anomaly/data/extinguisher_missing.tres",
	"res://src/anomaly/data/door_knock.tres",
	"res://src/anomaly/data/stray_shoes.tres",
	"res://src/anomaly/data/clock_backwards.tres",
	"res://src/anomaly/data/figure_in_corridor.tres",
]


static func load_all() -> Array[AnomalyDefinition]:
	var out: Array[AnomalyDefinition] = []
	for p in PATHS:
		var def := load(p) as AnomalyDefinition
		if def == null:
			push_error("AnomalyCatalog: cannot load %s" % p)
		else:
			out.append(def)
	return out
