extends SceneTree
const Rules=preload("res://scripts/game_rules.gd")
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,caption:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(caption)
func settle()->void:
	for i in 4: await process_frame
func fits(items:Array)->bool:
	var seen:Array[Rect2]=[]
	for control in items:
		if not control.is_visible_in_tree(): return false
		var rect:Rect2=control.get_global_rect()
		if not root.get_visible_rect().encloses(rect): return false
		for previous in seen:
			if rect.intersects(previous): return false
		seen.append(rect)
	return true
func run()->void:
	var args:=OS.get_cmdline_user_args()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.rules_store.path=args[1].path_join("preferences.cfg")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import")
	var original:Dictionary=app.audio_config.duplicate(true)
	app.open_audio_panel()
	await settle()
	var mix:Control=app.audio_panel
	check(mix.scope.text.contains("5 linked") and mix.scope.tooltip_text.contains("Signal Ridge"),"world mix followers")
	check(mix.fields.size()==10 and mix.sections.size()==3,"all volume controls")
	for id in ["wind","woodland","rain","night","unease"]:
		check(mix.sections.Ambience.is_ancestor_of(mix.fields[id]),id)
	for id in ["footsteps","events","enemies"]:
		check(mix.sections.Gameplay.is_ancestor_of(mix.fields[id]),id)
	check(mix.sections.Water.is_ancestor_of(mix.fields.water) and not mix.range_row.visible,"background water")
	mix.change_water_style(1)
	mix.water_range.value=45
	mix.change_water_style(0)
	check(not mix.range_row.visible and mix.draft.world.water_range==45,"keep hidden distance")
	mix.change_water_style(1)
	await settle()
	check(mix.range_row.visible and mix.water_range.editable and mix.water_range.value==45,"restore distance")
	check(fits([mix.sections.Ambience,mix.sections.Gameplay,mix.sections.Water,mix.message,mix.apply_button]),"visible audio groups")
	mix.fields.wind.value=29
	mix.targets.select(1)
	mix.targets.item_selected.emit(1)
	check(mix.inherit.button_pressed and not mix.fields.wind.editable and mix.fields.wind.value==29,"inherit current draft")
	check(not mix.water_range.editable and mix.scope.text.contains("Following"),"inherited spatial control")
	mix.inherit.button_pressed=false
	mix.fields.wind.value=57
	check(mix.draft.world.wind==29 and mix.draft.modes.horror.wind==57 and mix.scope.text.contains("Independent"),"independent mix")
	check(mix.targets.get_item_text(0).ends_with("*") and mix.targets.get_item_text(1).ends_with("*"),"dirty targets")
	root.size=Vector2i(1024,576)
	await settle()
	check(fits([mix.targets,mix.scope,mix.inherit,mix.message,mix.reset_button,mix.cancel_button,mix.apply_button]),"compact audio header and footer")
	mix.targets.select(0)
	mix.targets.item_selected.emit(0)
	check(mix.scope.text.contains("4 linked") and not mix.scope.tooltip_text.contains("Survival Horror"),"updated linked modes")
	app.close_audio_panel()
	await settle()
	check(app.audio_config==original,"cancel all drafts")
	app.open_graphics_panel()
	await settle()
	var graphics:Control=app.graphics_panel
	check(graphics.scope.text.contains("this device") and graphics.apply_button.text=="Apply locally","local graphics")
	check(fits([graphics.scope,graphics.cancel_button,graphics.apply_button]),"compact graphics")
	app.close_graphics_panel()
	app.open_environment_panel()
	await settle()
	check(app.environment_panel.scope.text.contains("4 modes") and app.environment_panel.scope.tooltip_text.contains("Signal Ridge"),"lighting followers")
	app.close_environment_panel()
	app.open_rules_panel()
	await settle()
	var parent:Control=app.rules_panel
	check(parent.atmosphere_labels.horror.text.contains("Horror default") and parent.atmosphere_labels.action.text.contains("World lighting"),"initial source labels")
	parent.set_atmosphere("horror","world")
	parent.atmosphere_buttons.horror.pressed.emit()
	await settle()
	var nested:Control=app.environment_panel
	check(nested.scope.text.contains("Follows") and nested.reset_button.text=="Use Horror default","horror explicit world")
	nested.change("sun_energy",0.31)
	check(nested.scope.text.contains("Mode only"),"live mode lighting")
	nested.apply_button.pressed.emit()
	await settle()
	check(parent.atmosphere_labels.horror.text.contains("Mode only") and Rules.mode_atmosphere(app.mode_rules,"horror")==null,"mode draft only")
	parent.atmosphere_buttons.horror.pressed.emit()
	nested=app.environment_panel
	nested.reset_button.pressed.emit()
	check(nested.scope.text.contains("Horror default"),"dark default preview")
	nested.apply_button.pressed.emit()
	await settle()
	check(Rules.mode_atmosphere(parent.draft,"horror")==null,"restore dark default")
	parent.tabs.current_tab=1
	parent.set_atmosphere("action",app.environment_profile.duplicate(true))
	parent.atmosphere_buttons.action.pressed.emit()
	nested=app.environment_panel
	nested.reset_button.pressed.emit()
	check(nested.has_changes() and nested.draft==nested.initial,"relink even if values match")
	app.request_editor_close()
	await settle()
	check(app.discard_dialog.visible,"guard source change")
	app.discard_dialog.hide()
	app.discard_dialog.confirmed.emit()
	await settle()
	check(Rules.mode_atmosphere(parent.draft,"action") is Dictionary,"discard link only")
	parent.atmosphere_buttons.action.pressed.emit()
	nested=app.environment_panel
	nested.reset_button.pressed.emit()
	nested.apply_button.pressed.emit()
	await settle()
	check(Rules.mode_atmosphere(parent.draft,"action")==null and parent.atmosphere_labels.action.text.contains("World lighting"),"relink action")
	var future:Dictionary=app.environment_profile.duplicate(true)
	future.sun_energy=0.42
	check(Rules.effective_atmosphere(parent.draft,"action",future)==future,"follow future edits")
	app.close_rules_panel()
	app.queue_free()
	await settle()
	print("R81 PREFERENCES: ",errors," errors / ",checks," checks")
	quit(errors)
