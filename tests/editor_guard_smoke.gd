extends SceneTree

var checks:=0
var errors:=0
var app

func _initialize()->void: call_deferred("run")

func check(ok:bool,caption:String)->void:
	checks+=1
	if ok: print("PASS ",caption)
	else:
		errors+=1
		push_error(caption)

func settle()->void:
	await process_frame
	await process_frame

func press(key:Key)->void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	app._input(event)

func discard()->void:
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():quit(1);return
	app=load("res://main.tscn").instantiate()
	# Do not read or overwrite the developer’s saved settings.
	var prefix:="user://editor_guard-"+str(Time.get_ticks_usec())
	app.graphics_store.path=prefix+"-graphics_store.cfg"
	app.environment_store.path=prefix+"-environment_store.cfg"
	app.rules_store.path=prefix+"-rules_store.cfg"
	app.audio_store.path=prefix+"-audio_store.cfg"
	app.asset_choices.path=prefix+"-asset_choices.cfg"
	root.add_child(app)
	await settle()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	var base:Dictionary=app.session_state()
	check(not base.editor and not base.draft and not base.busy and base.revision.length()==64,"clean session")
	var env:Dictionary=app.environment_profile.duplicate(true)
	app.open_environment_panel()
	check(app.session_state().editor and not app.session_state().draft,"fresh editor")
	app.environment_panel.change("sun_energy",0.31)
	check(app.session_state().draft and app.session_state().revision==base.revision,"live preview is a draft")
	check(not app.save_editable_world("user://blocked.hannesworld") and not app.save_project("user://blocked.zip"),"both downloads blocked while editing")
	press(KEY_ESCAPE)
	await settle()
	check(app.discard_dialog.visible and app.environment_panel!=null,"Escape protects changes")
	app.discard_dialog.get_cancel_button().pressed.emit()
	await settle()
	check(not app.discard_dialog.visible and app.session_state().draft,"keep editing retains preview")
	app.environment_panel.change("sun_energy",env.sun_energy)
	press(KEY_F4)
	await settle()
	check(app.session_state()==base and not app.discard_dialog.visible,"reverting closes immediately")
	app.open_environment_panel()
	app.environment_panel.change("sun_energy",0.31)
	app.environment_panel.apply_button.pressed.emit()
	await settle()
	check(app.session_state().revision!=base.revision and not app.session_state().editor,"Apply changes the world revision")
	check(app.apply_environment(env) and app.session_state()==base,"restoring settings restores revision")
	app.open_audio_panel()
	app.audio_panel.change("master",23)
	press(KEY_F5)
	check(app.discard_dialog.visible,"F5 protects audio")
	await discard()
	check(app.session_state()==base,"discard preserves audio")
	app.open_graphics_panel()
	app.graphics_panel.draft.scale=75
	app.graphics_panel.cancel_button.pressed.emit()
	check(app.discard_dialog.visible,"Cancel protects graphics")
	await discard()
	app.open_graphics_panel()
	app.graphics_panel.draft.scale=75
	app.graphics_panel.apply_button.pressed.emit()
	await settle()
	check(app.session_state()==base and app.graphics_config.scale==75,"local graphics excluded")
	app.open_map_size_panel()
	await settle()
	check(not app.session_state().draft,"map starts clean")
	app.asset_panel.size_panel.size_input.value=200
	press(KEY_F2)
	check(app.discard_dialog.visible,"F2 protects dimensions")
	await discard()
	check(app.session_state()==base,"discard preserves size")
	app.open_asset_panel()
	app.asset_panel.profile="test-profile"
	app.asset_panel.close_button.pressed.emit()
	check(app.discard_dialog.visible,"Assets & Vegetation protects choices")
	await discard()
	app.open_asset_panel()
	app.asset_panel.browse_button.pressed.emit()
	await settle()
	app.asset_panel.create_pack_button.pressed.emit()
	await settle()
	var pack=app.asset_panel.pack_studio
	check(not app.session_state().draft,"pack starts clean")
	pack.draft.metadata("name","Test changes")
	press(KEY_ESCAPE)
	check(pack.confirmation.visible and app.session_state().draft,"pack has a single guard")
	pack.confirmation.get_ok_button().pressed.emit()
	await settle()
	check(app.active_editor()==app.asset_panel.browser and not app.session_state().draft,"discard pack returns to gallery")
	press(KEY_ESCAPE)
	await settle()
	press(KEY_F2)
	await settle()
	app.open_rules_panel()
	app.open_mode_environment("horror")
	app.environment_panel.change("sun_energy",0.31)
	press(KEY_ESCAPE)
	check(app.discard_dialog.visible,"nested changes protected")
	await discard()
	check(app.active_editor()==app.rules_panel and not app.session_state().draft,"discard only affects nested changes")
	app.open_mode_environment("horror")
	app.environment_panel.change("sun_energy",0.31)
	app.environment_panel.apply_button.pressed.emit()
	await settle()
	check(app.session_state().draft and app.session_state().revision==base.revision,"Use for mode stages changes")
	app.open_mode_environment("horror")
	check(app.session_state().draft,"parent draft remains protected in clean child")
	press(KEY_ESCAPE)
	await settle()
	press(KEY_F3)
	check(app.discard_dialog.visible,"F3 protects staged rules")
	await discard()
	check(app.session_state()==base,"discard resets session")
	check(await app.select_game_mode(4) and app.session_state().revision!=base.revision,"mode is portable")
	check(await app.select_game_mode(0) and app.session_state()==base,"return to Free Play")
	app.queue_free()
	await settle()
	DirAccess.remove_absolute(prefix+"-graphics_store.cfg")
	DirAccess.remove_absolute(prefix+"-environment_store.cfg")
	DirAccess.remove_absolute(prefix+"-rules_store.cfg")
	DirAccess.remove_absolute(prefix+"-audio_store.cfg")
	DirAccess.remove_absolute(prefix+"-asset_choices.cfg")
	print("R56 EDITOR GUARD: %s errors / %s checks"%[errors,checks])
	quit(1 if errors else 0)
