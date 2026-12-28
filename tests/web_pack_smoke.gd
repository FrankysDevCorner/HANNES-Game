extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var script = load("res://scripts/main.gd")
	if not script:
		printerr("Packed Game script missing"); quit(1); return
	var app = Node.new()
	app.set_script(script)
	root.add_child(app)
	var args = OS.get_cmdline_user_args()
	var bytes = FileAccess.get_file_as_bytes(args[0])
	var data:Dictionary=app.importer.read_bytes(bytes,"legacy.zip")
	app.asset_choices.path="user://r46-web-legacy-assets.cfg"
	app.audio_store.path="user://r46-web-legacy-audio.cfg"
	app.asset_choices.write(app.asset_choices.key_for(data),{})
	app.audio_store.write_world(load("res://scripts/game_rules.gd").key_for(data),load("res://scripts/audio_profiles.gd").defaults())
	if not await app.import_studio_world(bytes):
		printerr("PCK import failed: ",app.status.text); quit(1); return
	if not app.save_project(args[1]):
		printerr("PCK export failed: ",app.exporter.error); quit(1); return
	print("PACKED WEB PROJECT: ",app.current_world.get_node("Terrain").get_child_count()," chunks; ",app.current_world.get_node("Vegetation").get_meta("tree_count")," trees; exported ZIP")
	quit()
