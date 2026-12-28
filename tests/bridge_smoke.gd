extends SceneTree
const Builder = preload("res://scripts/world_builder.gd")
const Assets = preload("res://scripts/bridge_asset.gd")
var passed := 0
var failed := 0
func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,label: String) -> void:
	if condition:
		passed += 1
		print("PASS ",label)
	else:
		failed += 1
		push_error("FAIL "+label)

func static_only(n: Node) -> bool:
	if n.get_script()!=null or n is Area3D or (n is PhysicsBody3D and not n is StaticBody3D):
		return false
	for c in n.get_children():
		if not static_only(c):
			return false
	return true

func fixture(length: float, obstacle := false) -> Dictionary:
	var samples := PackedFloat32Array()
	samples.resize(129*129)
	for z in 129:
		for x in 129:
			var px := (x/128.0-.5)*128
			var pz := (z/128.0-.5)*128
			# Flat landing pads and a recessed channel; optional off-center ridge.
			var y := 0.0 if absf(px)>length*.5-2 else -3.0
			if obstacle and absf(px)<2 and absf(pz-2.5)<1.1:
				y = 3.0
			samples[z*129+x]=(y+5)/10
	return {"name":"Bridge fixture","terrain":{"width":129,"height":129,"size_x":128.0,"size_z":128.0,"height_scale":10.0,"height_offset":-5.0},"samples":samples,
		"buildings":[],"bridges":[{"a":[.5-length/256.0,.5],"b":[.5+length/256.0,.5],"width":5.0}],"spawn":[.1,.1]}

func run() -> void:
	check(Assets.style_for(16)=="timber" and Assets.style_for(16.01)=="concrete" and Assets.style_for(40)=="concrete" and Assets.style_for(40.01)=="steel","Deterministic style thresholds")
	for length in [12.0,28.0,50.0]:
		var builder := Builder.new()
		var world := builder.build(fixture(length))
		root.add_child(world)
		await physics_frame
		await physics_frame
		var bridge: Node3D = world.get_node_or_null("Bridges/Bridge_01")
		var style := Assets.style_for(length)
		check(bridge!=null and bridge.get_meta("bridge_type","")==style,"Select "+style+" from span")
		if bridge==null:
			quit(1)
			return
		check(static_only(bridge),style+" static scene without scripts")
		var deck: MeshInstance3D = bridge.get_node("Deck")
		check(is_equal_approx(deck.mesh.size.z,length) and is_equal_approx(deck.mesh.size.x,5.0),style+" exact anchor span and width")
		check(deck.get_node("Body/Collision").shape is BoxShape3D,style+" continuous deck collision")
		check(bridge.has_node("Rail") if style=="timber" else bridge.has_node("Parapet") if style=="concrete" else bridge.has_node("TrussBrace"),style+" distinct geometry")
		var player: CharacterBody3D = world.get_node("Player")
		player.enabled=false
		player.global_position = bridge.to_global(Vector3(0,1.0,-length*.5+.5))
		player.velocity=Vector3.ZERO
		for i in 45:
			await physics_frame
			player.velocity.y-=9.8/60
			player.move_and_slide()
		check(player.is_on_floor(),style+" supports capsule")
		for i in ceili((length-1)/4*60):
			await physics_frame
			player.velocity=bridge.global_basis.z*4.0+Vector3.DOWN*.3
			player.move_and_slide()
		check(bridge.to_local(player.global_position).z>length*.5-1.6,style+" full physical traversal")
		# Side guard collision checked at midspan by a capsule-height ray.
		var space := world.get_world_3d().direct_space_state
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(bridge.to_global(Vector3(0,.95,0)),bridge.to_global(Vector3(3,.95,0)),1,[player.get_rid()]))
		check(not hit.is_empty() and str(hit.collider.get_path()).contains("Bridge_01"),style+" solid side guard")
		world.free()
		await physics_frame
	var builder := Builder.new()
	var blocked := builder.build(fixture(28,true))
	check(blocked.get_node("Bridges").get_child_count()==0 and not builder.warnings.is_empty(),"Off-center obstruction rejects deck")
	blocked.free()
	var edge := fixture(28)
	edge.bridges[0].a=[.4,.001]
	edge.bridges[0].b=[.6,.001]
	var outside := builder.build(edge)
	check(outside.get_node("Bridges").get_child_count()==0 and not builder.warnings.is_empty(),"Deck crossing boundary rejected")
	outside.free()
	print("BRIDGE SUMMARY %d/%d passed"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
