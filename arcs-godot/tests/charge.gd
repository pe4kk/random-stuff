## temps de chargement, étape par étape : tests/banc.sh charge
extends SceneTree
func _init() -> void:
	var t0 := Time.get_ticks_msec(); var m = load("res://main.tscn").instantiate(); root.add_child(m); print("CHARGE total %d ms" % (Time.get_ticks_msec() - t0)); quit()
