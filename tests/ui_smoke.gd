extends SceneTree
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

func run() -> void:
	var app = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	check(app.current_world==null and app.snapshot==null,"Standalone launch waits for Studio, no demo")
	check(app.find_children("*","Button",true,false).filter(func(button): return button.is_visible_in_tree() and (not button.get_window() is Window or button.get_window().visible)).is_empty() and app.find_children("*","FileDialog",true,false).is_empty(),"No Game buttons or file dialogs")
	await app.load_demo("valley")
	check(app.snapshot != null and not app.busy,"Developer import commits a playable snapshot")
	check(not app.current_world.get_node("Player/FPSHUD").visible,"FPS counter hidden before play")
	var first_id: int = app.current_world.get_instance_id()
	app.load_demo("highland")
	await process_frame
	check(app.world_title=="Highland Pass" and app.current_world.get_instance_id()!=first_id,"World switch replaces previous scene")
	var before: Node3D = app.current_world
	app.accept_world(app.importer.read_bytes(PackedByteArray([0]),"bad.zip"))
	check(app.current_world==before and not app.status.text.is_empty(),"Bad import preserves active world")
	app.play()
	check(app.current_world.get_node("Player").enabled,"Play opens world")
	var player = app.current_world.get_node("Player")
	var label: Label = player.get_node("FPSHUD/FPSLabel")
	check(player.get_node("FPSHUD").visible,"FPS counter visible during play")
	check(label.text.ends_with(" FPS") and label.text.trim_suffix(" FPS").is_valid_int(),"FPS counter shows engine number")
	label.text = "sentinel"
	player._process(.3)
	check(label.text.ends_with(" FPS") and label.text.trim_suffix(" FPS").is_valid_int(),"FPS counter refreshes")

	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	app._input(e)
	check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and app.current_world.get_node("Player").enabled,"Escape releases mouse without opening a menu or disabling play")
	check(player.get_node("FPSHUD").visible,"FPS remains visible after releasing the mouse")
	app.accept_world(app.importer.read_path("res://fixtures/studio-node.zip"))
	check(app.current_world.get_node("Buildings").get_child_count()==0 and app.current_world.get_node("Terrain").get_child_count()==16,"Studio height-only import creates terrain without invented pads")
	app.accept_world(app.importer.read_path("res://fixtures/precision.png"))
	check(app.current_world.get_node("Terrain").get_child_count()==1,"PNG16 is playable")
	app.load_demo("valley")
	var home: Vector3 = app.current_world.get_node("Player").position
	app.current_world.get_node("Player").position += Vector3(3,4,5)
	var clone: Node3D = app.snapshot.instantiate()
	check(clone.get_node("Player").position.is_equal_approx(home),"Export snapshot retains original spawn")
	check(not clone.get_node("Player").has_node("FPSHUD"),"Runtime FPS HUD is not duplicated in snapshot")
	clone.free()
	var out := "user://ui-export.zip"
	app.save_project(out)
	check(FileAccess.file_exists(out) and app.status.text.begins_with("Project exported."),"Export command writes actual independent ZIP")
	DirAccess.remove_absolute(out)
	print("SUMMARY %d/%d passed" % [passed,passed+failed])
	quit(0 if failed==0 else 1)
