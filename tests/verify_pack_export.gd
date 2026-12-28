extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var scene=load("res://world.scn")
	if scene==null: quit(1);return
	var world: Node3D=scene.instantiate()
	root.add_child(world)
	await physics_frame
	var anchor: Node3D=world.get_node("Assets").get_child(0)
	var meshes:=anchor.find_children("*","MeshInstance3D",true,false)
	if anchor.get_meta("asset_id","")!="pack.test-pack.module" or meshes.is_empty() or meshes[0].mesh==null or anchor.find_children("*","StaticBody3D",true,false).is_empty():
		push_error("Missing mapped static geometry or collider in independent project.")
		quit(1)
		return
	print("PACK STANDALONE: embedded model and collision verified")
	quit(0)
