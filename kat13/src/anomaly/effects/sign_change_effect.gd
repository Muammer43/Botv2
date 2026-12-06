class_name SignChangeEffect
extends AnomalyEffect
## OBJECT_CHANGE: a floor sign / elevator indicator shows "13".
## Params: text_key (localisation key). An anchor may override it with
## data["anomaly_text_key"].

var _label: Label3D
var _orig_text := ""
var _orig_color := Color.WHITE


func apply(anchor: AnomalyAnchor, params: Dictionary) -> bool:
	var target := anchor.get_target()
	if target == null:
		return false
	var labels := target.find_children("*", "Label3D", true, false)
	if labels.is_empty():
		return false
	_label = labels[0] as Label3D
	_orig_text = _label.text
	_orig_color = _label.modulate
	var key: String = anchor.data.get("anomaly_text_key", params.get("text_key", "ANOMALY_SIGN_13"))
	_label.text = tr(key)
	_label.modulate = Color(0.9, 0.25, 0.2)
	return true


func revert(_anchor: AnomalyAnchor, _params: Dictionary) -> void:
	if _label != null and is_instance_valid(_label):
		_label.text = _orig_text
		_label.modulate = _orig_color
