extends SceneTree
# Direct menu route uses the original Assets & Vegetation transaction.
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
	else: print("PASS ",label)

func settle()->void:
	await process_frame
	await process_frame

func fit(controls:Array,bounds:Rect2)->bool:
	var seen:Array[Rect2]=[]
	for control in controls:
		if not control.is_visible_in_tree() or not bounds.encloses(control.get_global_rect()): return false
		var r:Rect2=control.get_global_rect()
		for other in seen:
			if r.intersects(other): return false
		seen.append(r)
	return true

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var fixture:="res://fixtures/studio-neutral-anchors.zip" if args.is_empty() else args[0]
	var app:Node=load("res://main.tscn").instantiate()
	# Do not read or overwrite the developer’s saved settings.
	var prefix:="user://map_size_navigation-"+str(Time.get_ticks_usec())
	app.asset_choices.path=prefix+"-asset_choices.cfg"
	root.add_child(app)
	root.size=Vector2i(1280,720)
	await settle()
	check(app.navigation==null,"no menu before a world is imported")
	var bytes:=FileAccess.get_file_as_bytes(fixture)
	check(await app.import_studio_world(bytes),"import GLB world")
	if app.current_world==null:quit(1);return
	await settle()
	var world:Node3D=app.current_world
	var first:Dictionary=app.session_state()
	print("Imported ",first.dimensions)
	check(first.source.length()==64 and first.dimensions in app.world_play_message() and "relief" in first.dimensions,"measured imported size and source identity")
	check(("%d chunk"%world.get_node("Terrain").get_child_count()) in first.dimensions,"actual mesh count reaches the header")
	var snap:PackedScene=app.snapshot
	var choices:Dictionary=app.anchor_choices.duplicate(true)
	var transforms:Dictionary=app.anchor_transforms.duplicate(true)
	var mix:Dictionary=app.vegetation_mix.duplicate(true)
	var rendering:Dictionary=app.render_settings.duplicate(true)
	var pack:String=app.pack_id
	var profile:Dictionary=app.environment_profile.duplicate(true)
	var audio:Dictionary=app.audio_config.duplicate(true)
	var rules:Dictionary=app.mode_rules.duplicate(true)
	check(app.map_size_button.text=="Map Size & Height" and app.map_size_button.visible,"dedicated entry visible in Free Play")
	var nav:Array=[app.resume_button,app.rules_button,app.map_size_button,app.tools_button,app.graphics_button]
	check(fit(nav,root.get_visible_rect()) and root.get_visible_rect().encloses(app.navigation.get_global_rect()),"full menu fits logical viewport")
	root.content_scale_size=Vector2i(1024,576)
	root.size=Vector2i(1024,576)
	await settle()
	app.tools_button.pressed.emit()
	await settle()
	check(fit(nav+[app.asset_button,app.environment_button,app.audio_button],root.get_visible_rect()) and root.get_visible_rect().encloses(app.navigation.get_global_rect()) and root.get_visible_rect().encloses(app.world_tools.get_global_rect()),"menu fits compact window")
	app.map_size_button.pressed.emit()
	await settle()
	var editor:Control=app.asset_panel
	check(is_instance_valid(editor) and editor.size_mode and editor.size_panel.visible and editor.title_label.text=="Map Size & Height" and not editor.anchors_button.visible and not editor.vegetation_button.visible,"one click opens Size & Height")
	if not is_instance_valid(editor):quit(1);return
	var size_panel:Control=editor.size_panel
	check("100" in size_panel.side_label.text and "Height relative to import" in size_panel.height_label.text and "relief" in size_panel.original_label.text,"imported minimum and reference height visible")
	check(root.get_visible_rect().encloses(editor.dock.get_global_rect()) and not editor.footer.get_global_rect().intersects(editor.dock.get_global_rect()),"dimensions fit a logical 1024 × 576 canvas")
	check(not editor.anchor_layout.visible and not editor.vegetation_panel.visible and not editor.pack_heading.visible and not editor.pack_row.visible,"unrelated asset controls are hidden")
	check(not app.navigation.visible and not world.get_node("Player").enabled and root.get_camera_3d()==editor.camera,"overview camera owns edit session")
	check(fit([size_panel.size_input,size_panel.height_input],editor.dock.get_global_rect()) and editor.footer.get_global_rect().encloses(size_panel.reset_button.get_global_rect()),"both dimensions fit inspector and reset fits footer")
	check(app.snapshot==snap and app.current_world==world,"opening does not rebuild or commit")
	size_panel.size_input.value=200.0
	size_panel.height_input.value=150.0
	check("200.00" in size_panel.result_label.text and ("%.2f"%float(app.glb_builder.original_relief*1.5)) in size_panel.relief_label.text and app.session_state().dimensions==first.dimensions,"draft numbers update without changing live world measurements")
	check(is_equal_approx(size_panel.scale_factor,2.0) and is_equal_approx(size_panel.height_factor,1.5),"both dimensions are staged independently")
	check(not app.save_project("user://r48-unapplied.zip"),"export refuses unapplied draft")
	var esc:=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	app._input(esc)
	await settle()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	check(app.asset_panel==null and app.navigation.visible and app.snapshot==snap and app.current_world==world and app.world_scale==1.0 and app.world_height_scale==1.0,"Esc cancels draft and restores menu")
	app.map_size_button.pressed.emit()
	await settle()
	editor=app.asset_panel
	editor.size_panel.size_input.value=200.0
	editor.size_panel.height_input.value=150.0
	editor.apply_button.pressed.emit()
	for i in range(300):
		if not app.busy and app.asset_panel==null: break
		await physics_frame
	check(not app.busy and app.asset_panel==null and app.world_scale==2.0 and app.world_height_scale==1.5,"actual Apply commits both dimensions")
	check(is_equal_approx(app.glb_builder.bounds.size.x,200.0) and is_equal_approx(app.glb_builder.bounds.size.y,app.glb_builder.original_relief*1.5),"actual collision terrain rebuilt to requested dimensions")
	var resized:Dictionary=app.session_state()
	print("Applied ",resized.dimensions)
	check(resized.source==first.source and resized.dimensions!=first.dimensions and "200" in resized.dimensions and ("%.2f m relief"%app.glb_builder.bounds.size.y) in resized.dimensions,"header updates after Apply without changing source identity")
	check(choices==app.anchor_choices and transforms==app.anchor_transforms and mix==app.vegetation_mix and rendering==app.render_settings and pack==app.pack_id,"asset and render settings unchanged")
	check(profile==app.environment_profile and audio==app.audio_config and rules==app.mode_rules,"atmosphere audio and rules unchanged")
	check(app.navigation.visible and app.map_size_button.visible,"returns to Free Play with direct menu")
	app.map_size_button.pressed.emit()
	await settle()
	editor=app.asset_panel
	check(editor.size_panel.size_input.value==200.0 and editor.size_panel.height_input.value==150.0,"direct entry reopens applied dimensions")
	editor.size_panel.reset_button.pressed.emit()
	check(editor.size_panel.scale_factor==1.0 and editor.size_panel.height_factor==1.0,"original-dimensions reset staged")
	editor.close_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.world_scale==2.0 and app.world_height_scale==1.5,"cancel reset preserves applied dimensions")
	# Assets & Vegetation is exclusively for assets, not a second size entry.
	app.asset_button.pressed.emit()
	await settle()
	editor=app.asset_panel
	editor.show_map_size()
	check(not editor.size_mode and not editor.size_panel.visible and editor.title_label.text=="Assets & Vegetation","Assets & Vegetation has no second Size & Height entry")
	editor.close_button.pressed.emit()
	await settle()
	check(await app.import_studio_world(bytes) and app.world_scale==2.0 and app.world_height_scale==1.5,"per-world settings survive reimport")
	check(app.session_state().dimensions==resized.dimensions and app.session_state().source==first.source,"same source reopens with measured scaled dimensions")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixture.get_base_dir().path_join("studio-world.zip"))),"import world without anchors or vegetation")
	app.map_size_button.pressed.emit()
	await settle()
	check(app.asset_panel!=null and app.asset_panel.size_mode and app.asset_panel.size_panel.visible and app.asset_panel.anchors.is_empty() and not app.asset_panel.vegetation_button.visible,"bare terrain has same one-click size editor")
	check(app.session_state().source!=first.source,"another import has its own identity")
	var flat=app.asset_panel.size_panel
	flat.configure(Vector2(1000,500),1.0,0.0,1.0)
	check(not flat.height_input.editable and not flat.size_input.editable and "Flat terrain" in flat.relief_label.text,"flat max-size world explains disabled controls")
	app.close_asset_panel()
	DirAccess.remove_absolute(prefix+"-asset_choices.cfg")
	print("R58 MAP SIZE NAVIGATION: ",checks-errors,"/",checks," passed")
	quit(errors)
