extends SceneTree
var checks:=0
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func wait_ready(panel:Node)->bool:
	for frame in 850:
		await process_frame
		if panel.landscape!=null and is_instance_valid(panel.landscape.world) and panel.landscape.world.is_inside_tree(): return true
	return false

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path=args[2].path_join("preview.cfg")
	app.asset_library.packs.store=args[2].path_join("preview-packs")
	var demo:=args.size()>3
	if demo:
		check(await app.load_editable_world(FileAccess.get_file_as_bytes(args[3])),"demo")
	else:
		check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0].path_join("studio-controlled-vegetation.zip"))),"terrain")
	if failures>0:
		app.queue_free()
		quit(1)
		return
	var lib:RefCounted=app.asset_library
	var pack:=FileAccess.get_file_as_bytes(args[1].path_join("Sunny-Shores.hannespack"))
	check(lib.packs.import_bytes(pack,false)=="sunny-shores","test pack")
	var world:Node3D=app.current_world
	var snapshot:PackedScene=app.snapshot
	var plants:Node3D=world.get_node("Vegetation")
	var original:String=app.pack_id
	app.open_asset_panel()
	var panel:Node=app.asset_panel
	var loupe:Control=panel.loupe
	await process_frame
	check(loupe.live!=null and loupe.is_visible_in_tree() and loupe.get_global_rect().end.y<=panel.footer.position.y,"model card")
	for arrow in [loupe.previous,loupe.next]:
		check(loupe.get_global_rect().encloses(arrow.get_global_rect()),"variant arrows within preview")
	if demo:
		var env:Environment=world.get_node("Environment").environment
		check(panel.camera.environment!=env and panel.camera.environment.fog_density<env.fog_density and env.fog_enabled,"dedicated editor fog")
	check(loupe.live.own_world_3d and root.get_camera_3d()==panel.camera,"isolated model camera")
	panel.show_vegetation(true)
	if not panel.vegetation_mix.has("0"): panel.vegetation_panel.toggle_mix(true)
	panel.vegetation_panel.set_density("Grass",35)
	panel.select_pack(panel.pack_item("sunny-shores"))
	panel.inspect_category("Grass")
	await create_timer(.17).timeout
	check(loupe.current_id.begins_with("pack.sunny-shores.") and loupe.ids.size()>1,"themed category")
	var first:String=loupe.current_id
	loupe.step(-1)
	check(loupe.current_id!=first and loupe.position_in_set==loupe.ids.size()-1,"previous wraps")
	loupe.step(1)
	check(loupe.current_id==first,"next wraps")
	var scroll:=InputEventMouseButton.new()
	scroll.pressed=true
	scroll.button_index=MOUSE_BUTTON_WHEEL_UP
	var distance:float=panel.distance
	loupe.orbit(scroll)
	check(loupe.zoom>1 and panel.distance==distance,"independent zoom")
	loupe.toggle.button_pressed=true
	check(loupe.live==null and not loupe.stage.visible,"collapse frees viewport")
	loupe.toggle.button_pressed=false
	check(loupe.live!=null and loupe.current_id==first,"expand")
	check(await wait_ready(panel),"finished landscape")
	if panel.landscape==null or failures>0:
		app.close_asset_panel()
		app.queue_free()
		quit(1)
		return
	var preview:Node3D=panel.landscape.world
	check(not plants.visible and preview.get_parent()==panel.editor_scene and preview.get_meta("world_design")=="sunny-shores","active preview")
	check(preview.find_children("*","CollisionObject3D",true,false).is_empty(),"no preview collision")
	check(snapshot==app.snapshot and app.pack_id==original and app.current_world==world,"no commit")
	var counts:Dictionary=preview.get_node("Vegetation").get_meta("scatter_category_counts",{})
	check(counts.get("Grass",0)>0,"grass")
	if demo:
		for part in ["Buildings","Bridges"]:
			check(not world.get_node(part).get_child(0).visible and preview.get_node(part).get_child(0).get_meta("world_design")=="sunny-shores","themed "+part)
	panel.vegetation_panel.set_density("Grass",0)
	check(await wait_ready(panel),"density change")
	check(panel.landscape.world.get_node("Vegetation").get_meta("scatter_category_counts").Grass==0,"removed grass")
	panel.vegetation_panel.set_density("Grass",100)
	panel.landscape_timer.stop()
	panel.build_landscape()
	app.close_asset_panel()
	await process_frame
	await process_frame
	check(plants.visible and snapshot==app.snapshot and app.pack_id==original and not is_instance_valid(preview),"cancel pending update")
	check(root.get_camera_3d()==world.get_node("Player/Eyes"),"camera restored")
	if demo:
		check(world.get_node("Buildings").get_child(0).visible and world.get_node("Bridges").get_child(0).visible,"geometry restored")
		app.open_asset_panel()
		panel=app.asset_panel
		panel.select_pack(panel.pack_item("sunny-shores"))
		check(await wait_ready(panel),"fresh preview")
		var stats:Dictionary=panel.landscape.world.get_node("Vegetation").get_meta("scatter_category_counts")
		check(await app.apply_asset_choices(panel.choices,panel.profile,panel.transforms,panel.vegetation_mix,panel.vegetation_panel.render_settings,panel.pack_id),"apply")
		check(app.current_world.get_node("Vegetation").get_meta("scatter_category_counts")==stats and app.pack_id=="sunny-shores","preview matches commit")
		check(app.save_project(args[2].path_join("R89.zip")),"export")
	else:
		check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0].path_join("studio-neutral-anchors.zip"))),"anchors")
		app.open_asset_panel()
		panel=app.asset_panel
		panel.select_anchor(0)
		panel.search.text="pine tree 5"
		panel.refresh_catalog()
		await process_frame
		await process_frame
		var motion:=InputEventMouseMotion.new()
		motion.position=panel.asset_list.get_item_rect(0).get_center()
		panel.asset_list.gui_input.emit(motion)
		await create_timer(.17).timeout
		check(panel.loupe.current_id=="nature.pine_tree_5" and panel.choices.is_empty() and not app.session_state().draft,"hover without editing")
		panel.select_asset(0)
		check(panel.loupe.current_id==panel.preview_ids[0] and panel.loupe.group=="Anchor 01","selection in model and world")
		panel.open_browser()
		check(not panel.loupe.is_visible_in_tree(),"hidden behind library")
		panel.close_browser()
		app.close_asset_panel()
	app.queue_free()
	await create_timer(.15).timeout
	print("R89 ASSET PREVIEW: ",failures," errors / ",checks," checks")
	quit(1 if failures else 0)
