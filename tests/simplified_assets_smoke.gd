extends SceneTree
# Current controls and intentionally retained compatibility paths.
const Render=preload("res://scripts/vegetation_render_config.gd")
const Config=preload("res://scripts/vegetation_config.gd")
const Auto=preload("res://scripts/auto_performance.gd")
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
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var dir:="res://fixtures" if args.is_empty() else args[0]
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	root.size=Vector2i(1280,720)
	await settle()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(dir.path_join("studio-neutral-anchors.zip"))),"import anchor world")
	if app.current_world==null:quit(1);return
	var original:Node3D=app.current_world
	var snapshot:PackedScene=app.snapshot
	app.asset_button.pressed.emit()
	await settle()
	var editor:Control=app.asset_panel
	check(editor.title_label.text=="Assets & Vegetation" and not editor.size_panel.visible and not editor.anchors_button.visible and not editor.vegetation_button.visible,"single-purpose asset view; no redundant tabs")
	check(editor.pack_row.get_child_count()==1 and editor.pack_picker.item_count==app.asset_library.packs.packs.size() and editor.import_pack_button.is_visible_in_tree() and editor.create_pack_button.is_visible_in_tree(),"one selector for installed packs and two visible actions")
	editor.markers[0].pressed.emit()
	await settle()
	check(editor.search.visible and editor.asset_list.visible and editor.rotation_input.visible and editor.scale_input.visible,"search/list/transform inspector")
	check(editor.content.find_children("*","OptionButton",true,false).is_empty(),"no category dropdown in model inspector")
	editor.search.text="pine tree 5"
	editor.search.text_changed.emit(editor.search.text)
	check(editor.filtered.size()==1 and editor.filtered[0].id=="nature.pine_tree_5","name search")
	editor.search.text="rocks"
	editor.search.text_changed.emit(editor.search.text)
	check(not editor.filtered.is_empty() and editor.filtered.all(func(row):return "rocks" in (str(row.name)+" "+str(row.category)+" "+str(row.id)).to_lower()),"category searchable")
	check(editor.choices.is_empty() and app.snapshot==snapshot,"search never assigns assets")
	editor.create_pack_button.pressed.emit()
	await settle()
	check(is_instance_valid(editor.pack_studio) and editor.pack_id==app.pack_id and editor.pack_picker.get_selected_id()==editor.pack_item(app.pack_id),"create action preserves installed pack selection")
	editor.pack_studio.close_button.pressed.emit()
	await settle()
	check(editor.pack_studio==null and editor.pack_picker.visible,"returns to staged asset edit")
	if not OS.has_feature("web"):
		editor.import_pack_button.pressed.emit()
		await settle()
		check(is_instance_valid(editor.pack_dialog) and editor.pack_id==app.pack_id,"import action starts file picker without changing selection")
		if is_instance_valid(editor.pack_dialog):
			editor.pack_dialog.hide()
			editor.pack_dialog.canceled.emit()
			await settle()
	else: check(true,"native picker exercised in source run")
	editor.close_button.pressed.emit()
	await settle()
	check(app.current_world==original and app.snapshot==snapshot,"asset cancel preserves world")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(dir.path_join("studio-controlled-vegetation.zip"))),"import vegetation world")
	app.asset_button.pressed.emit()
	await settle()
	editor=app.asset_panel
	var panel:Control=editor.vegetation_panel
	check(editor.vegetation_mode and not editor.profile_picker.visible and not panel.zone_picker.visible,"active mix hides irrelevant legacy forest and one-zone picker")
	check(not panel.performance.visible and panel.recipe_scroll.visible,"primary category editor before performance controls")
	panel.use_mix.button_pressed=false
	check(editor.profile_picker.visible and not panel.recipe_scroll.visible,"legacy forest offered only when mix disabled")
	panel.use_mix.button_pressed=true
	check(not editor.profile_picker.visible and panel.recipe_scroll.visible,"custom mix restores category editing")
	panel.advanced_button.button_pressed=true
	await settle()
	check(panel.render_mode.item_count==2 and panel.render_mode.get_item_text(0)=="MultiMesh" and panel.render_mode.get_item_text(1)=="Baked","only two current rendering methods")
	panel.render_mode.select(0)
	panel.render_mode.item_selected.emit(0)
	await settle()
	check(panel.render_category.visible and panel.render_chunks.visible and panel.render_category.item_count==Config.CATEGORIES.size(),"MultiMesh retains all per-category subdivisions")
	var idx:=Config.CATEGORIES.find("Rocks")
	panel.render_category.select(idx)
	panel.render_category.item_selected.emit(idx)
	panel.render_chunks.item_selected.emit(1)
	check(panel.render_settings.divisions.Rocks==2 and panel.render_settings.divisions.Grass==1,"category settings remain independent")
	root.size=Vector2i(1024,576)
	await settle()
	check(editor.dock.get_global_rect().encloses(panel.performance.get_global_rect()) and panel.recipe_scroll.size.y>=60,"compact advanced panel fits without losing recipe scrolling")
	panel.render_mode.select(1)
	panel.render_mode.item_selected.emit(1)
	check(not panel.render_category.visible and not panel.render_chunks.visible and panel.render_settings.divisions.Rocks==2,"Baked hides inapplicable subdivisions without resetting values")
	var legacy:=Render.defaults()
	legacy.mode="grass_only"
	legacy.divisions.Grass=4
	panel.configure_render(legacy)
	check(panel.render_mode.get_selected_id()==Render.MODES.find("grass_only") and panel.render_mode.is_item_disabled(panel.render_mode.selected) and panel.render_settings==legacy and not panel.render_chunks.visible,"legacy setting readable; not offered for new selection")
	check(Auto.candidates(Render.defaults(),true,true).all(func(s):return s.mode!="grass_only") and Auto.candidates(legacy,true,true)[0]==legacy,"optimizer excludes new legacy candidates but retains saved baseline")
	panel.render_mode.select(0)
	panel.render_mode.item_selected.emit(0)
	check(panel.render_mode.item_count==2 and panel.render_settings.mode=="instanced" and panel.render_settings.divisions.Grass==4,"switching retires legacy option while keeping stored subdivision")
	print("R49 SIMPLIFIED ASSETS: ",checks-errors,"/",checks," passed")
	quit(errors)
