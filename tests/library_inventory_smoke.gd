extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var library=load("res://scripts/game_asset_library.gd").new()
	var entries: Array=library.catalog.entries()
	var count:=0
	for row in entries:
		var prepared: Dictionary=library.prepare(row.id)
		if prepared.is_empty():
			push_error("Game catalog model not usable: "+row.id)
		else:
			count+=1
	print("GAME READY INVENTORY: ",count,"/118")
	quit(0 if count==118 and entries.size()==118 else 1)
