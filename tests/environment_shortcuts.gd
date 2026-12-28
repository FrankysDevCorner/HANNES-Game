extends SceneTree
# Keyboard aliases share the same transaction-close paths as buttons.
var errors:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func press(app: Node,key: Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	app._input(event)
	await process_frame
	await process_frame
func check(ok: bool,caption: String) -> void:
	checks+=1
	if not ok: errors+=1;print("FAIL: ",caption)
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty(): quit(1);return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])): quit(1);return
	var snap:PackedScene=app.snapshot
	await press(app,KEY_F2)
	check(app.asset_panel!=null and not app.navigation.visible,"F2 opens Assets & Vegetation")
	await press(app,KEY_F2)
	check(app.asset_panel==null and app.navigation.visible and app.snapshot==snap,"F2 closes without commit")
	await press(app,KEY_F3)
	check(app.rules_panel!=null and not app.navigation.visible,"F3 opens rules")
	await press(app,KEY_ESCAPE)
	check(app.rules_panel==null and app.navigation.visible and app.snapshot==snap,"Esc closes rule draft")
	app.open_asset_panel()
	app.asset_panel.create_pack_button.pressed.emit()
	await process_frame
	check(app.asset_panel.pack_studio!=null,"direct pack entry")
	await press(app,KEY_ESCAPE)
	check(app.asset_panel!=null and app.asset_panel.pack_studio==null and not app.navigation.visible,"Esc returns from pack to Assets & Vegetation")
	await press(app,KEY_ESCAPE)
	check(app.asset_panel==null and app.navigation.visible and app.snapshot==snap,"Esc returns from Assets & Vegetation to Experiment")
	var base:Dictionary=app.environment_profile.duplicate(true)
	await press(app,KEY_F4)
	check(app.environment_panel!=null and not app.navigation.visible,"F4 opens Environment Studio")
	app.environment_panel.load_profile(load("res://scripts/environment_profiles.gd").preset("Alien World"))
	await press(app,KEY_ESCAPE)
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	check(app.environment_panel==null and app.navigation.visible and app.snapshot==snap and app.environment_profile==base,"Esc cancels atmospheric draft")
	await press(app,KEY_F4)
	await press(app,KEY_F4)
	check(app.environment_panel==null and app.navigation.visible and app.snapshot==snap,"F4 toggles Environment Studio without commit")
	print("R32 SHORTCUTS: ",errors," errors / ",checks," checks")
	quit(errors)
