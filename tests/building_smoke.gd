extends SceneTree
const Builder = preload("res://scripts/world_builder.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("PASS ",label)
	else:
		failed += 1
		push_error("FAIL "+label)

func wait_frames(n: int) -> void:
	for i in n:
		await physics_frame

func static_only(node: Node) -> bool:
	if node.get_script() != null or node is Area3D or (node is PhysicsBody3D and not node is StaticBody3D):
		return false
	for child in node.get_children():
		if not static_only(child):
			return false
	return true

func run() -> void:
	var samples := PackedFloat32Array()
	samples.resize(33*33)
	samples.fill(.5)
	var data := {"name":"Open entrance test","terrain":{"width":33,"height":33,"size_x":40.0,"size_z":40.0,"height_scale":10.0,"height_offset":-5.0},"samples":samples,
		"buildings":[{"center":[.25,.25],"width":3.0,"depth":3.0,"rotation":35.0},{"center":[.75,.75],"width":10.0,"depth":8.0,"rotation":-20.0}],
		"bridges":[],"spawn":[.5,.5]}
	var builder := Builder.new()
	var world := builder.build(data)
	root.add_child(world)
	await wait_frames(5)
	var player: CharacterBody3D = world.get_node("Player")
	player.enabled = false
	check(not FileAccess.file_exists("res://scripts/door.gd"),"No door runtime script")
	for building in world.get_node("Buildings").get_children():
		var lintel: MeshInstance3D = building.get_node("Lintel")
		var forward: Vector3 = building.global_basis.z
		var threshold: Vector3 = building.to_global(Vector3(0,.12,lintel.position.z))
		var space := world.get_world_3d().direct_space_state
		var from := threshold+forward*1.6+Vector3.UP
		var to := threshold-forward*.6+Vector3.UP
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,[player.get_rid()]))
		check(hit.is_empty(),"Entrance has no blocking collider")
		check(static_only(building),"Building is entirely static and script-free")
		player.global_position = threshold+forward*1.2+Vector3.UP*.95
		player.velocity = Vector3.ZERO
		await wait_frames(4)
		for i in 95:
			await physics_frame
			player.velocity = -forward*1.5 + Vector3.DOWN*1.2
			player.move_and_slide()
		var local: Vector3 = building.to_local(player.global_position)
		check(local.z < lintel.position.z-.5 and player.is_on_floor(),"Player enters over ramp and stands inside")
		for i in 115:
			await physics_frame
			player.velocity = forward*1.5 + Vector3.DOWN*1.2
			player.move_and_slide()
		local = building.to_local(player.global_position)
		check(local.z > lintel.position.z+.5,"Player walks out through open entrance")
		var interior: Vector3 = building.to_global(Vector3(0,1.3,-.25))
		var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(interior,interior+Vector3.UP*5,1,[player.get_rid()]))
		check(not roof.is_empty() and str(roof.collider.get_path()).contains("Roof"),"Interior remains hollow with solid roof")
	print("BUILDING SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
