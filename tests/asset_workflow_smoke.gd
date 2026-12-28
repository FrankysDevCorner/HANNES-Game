extends SceneTree
# Exercise navigation, search, preview and local pack transactions using the
# same controls as the embedded game. Use a private store for each test run.
var errors:=0
var checks:=0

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

func search(panel:Control,query:String)->void:
	panel.search.text=query
	panel.search.text_changed.emit(query)

func select(panel:Control,id:String)->void:
	var index:int=panel.pack_item(id)
	panel.pack_picker.select(index)
	panel.pack_picker.item_selected.emit(index)

func check_controls(panel:Control)->void:
	var controls:Array=[panel.import_pack_button,panel.create_pack_button,panel.pack_picker]
	var bounds:Rect2=panel.dock.get_global_rect()
	var visible:=true
	for item in controls:
		if not item.is_visible_in_tree() or not bounds.encloses(item.get_global_rect()): visible=false
	var a:Rect2=controls[0].get_global_rect()
	var b:Rect2=controls[1].get_global_rect()
	var c:Rect2=controls[2].get_global_rect()
	check(visible and not a.intersects(b) and not a.intersects(c) and not b.intersects(c),"pack actions fit above the selector")
	check(panel.import_pack_button.text=="Import pack…" and panel.create_pack_button.text=="Create pack…" and panel.pack_item("@import")==-1 and panel.pack_item("@create")==-1,"actions visible outside installed packs")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty(): quit(1);return
	var fixtures:=args[0]
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	var base:="user://r57-"+str(Time.get_ticks_usec())
	app.asset_choices.path=base+".cfg"
	app.asset_library.packs.store=base
	await settle()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixtures.path_join("studio-neutral-anchors.zip"))),"load anchor fixture")
	var session:Dictionary=app.session_state()
	var original:Node3D=app.current_world
	var snap:PackedScene=app.snapshot
	check(app.navigation_row.get_child_count()==7 and app.navigation_row.get_node_or_null("AssetPacks")==null and app.asset_button.text=="Assets & Vegetation","one asset entry in Free Play")
	app.asset_button.pressed.emit()
	await settle()
	var panel:Control=app.asset_panel
	check(panel.title_label.text==app.asset_button.text and not app.navigation.visible,"title follows navigation")
	check_controls(panel)
	panel.markers[0].pressed.emit()
	search(panel,"not-in-catalog")
	await settle()
	check(panel.no_results.is_visible_in_tree() and panel.search.clear_button_enabled and not panel.asset_list.visible and not app.session_state().draft,"empty search explains recovery without editing")
	search(panel,"default crate")
	check(panel.filtered.size()==1 and panel.asset_list.visible and not panel.no_results.visible,"search recovers")
	select(panel,"wasteland")
	await settle()
	check(panel.filtered[0].id=="crate" and panel.asset_list.get_item_text(0)=="Default crate → Trashcan" and panel.model_label.text=="Trashcan" and panel.preview_ids[0]=="survival.trashcan","mapped slot matches actual Wasteland preview")
	search(panel,"trashcan")
	check(panel.filtered.size()==2 and panel.filtered[0].id=="crate" and panel.filtered[1].id=="survival.trashcan","mapped slot and direct model searchable")
	check(panel.choices.is_empty() and app.pack_id=="default" and app.snapshot==snap and app.session_state().draft,"pack preview never commits to world")
	panel.create_pack_button.pressed.emit()
	await settle()
	check(panel.pack_studio.close_button.text=="Back" and not panel.dock.visible and not panel.footer.visible,"pack editor replaces underlying actions")
	panel.pack_studio.close_button.pressed.emit()
	await settle()
	check(panel.pack_studio==null and panel.selected_anchor==0 and panel.pack_id=="wasteland" and panel.search.text=="trashcan" and panel.preview_ids[0]=="survival.trashcan","Back preserves preview, anchor and search")
	select(panel,"default")
	check(not app.session_state().draft and panel.previews.is_empty() and panel.filtered.size()==1 and panel.model_label.text=="Default crate","restoring original refreshes search and clears draft")
	panel.install_pack("glTF".to_ascii_buffer())
	check("Create pack" in panel.message.text and not app.session_state().draft,"raw GLB points to Create pack")
	panel.install_pack("{}".to_utf8_buffer())
	check(app.asset_library.packs.packs.size()==2 and panel.pack_id=="default" and not app.session_state().draft,"invalid import keeps selection")
	panel.import_pack_button.pressed.emit()
	await settle()
	check(app.session_state().busy and panel.picking_pack and panel.apply_button.disabled and panel.create_pack_button.disabled,"picker locks the transaction")
	app.request_editor_close()
	check(app.active_editor()==panel and not app.discard_dialog.visible,"picker blocks closing its parent")
	panel.pack_dialog.hide()
	panel.pack_dialog.canceled.emit()
	await settle()
	check(not app.session_state().busy and not panel.picking_pack and not panel.apply_button.disabled and not panel.create_pack_button.disabled and panel.pack_dialog==null and panel.pack_id=="default","cancel restores controls and selection")
	var archive:=ZIPReader.new()
	archive.open(fixtures.path_join("studio-custom-models.zip"))
	var bytes:=PackedByteArray()
	for file in archive.get_files():
		if file.begins_with("models/"):
			bytes=archive.read_file(file)
			break
	archive.close()
	var record:={"id":"module","name":"Field module "+"X".repeat(45),"category":"Props","size_m":1.5,"glb":Marshalls.raw_to_base64(bytes)}
	var pack:={"format":"hannes-asset-pack","version":1,"id":"r57-pack","name":"Camp "+"Y".repeat(55),"author":"Test","license":"MIT","notice":"Test geometry","models":[record],"replacements":{"crate":"local:module"}}
	var data:=JSON.stringify(pack).to_utf8_buffer()
	var path:=base+".hannespack"
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	panel.import_pack_button.pressed.emit()
	await settle()
	panel.pack_dialog.hide()
	panel.pack_dialog.file_selected.emit(ProjectSettings.globalize_path(path))
	await settle()
	check(panel.pack_id=="r57-pack" and panel.pack_picker.selected==panel.pack_item("r57-pack") and app.pack_id=="default" and panel.preview_ids[0]=="pack.r57-pack.module","import stages installed GLB pack")
	check(panel.dock.size.x<=panel.DOCK_WIDTH+1 and panel.dock.get_global_rect().encloses(panel.model_label.get_global_rect()),"long pack and model names fit")
	check_controls(panel)
	search(panel,"field module")
	check(panel.filtered.size()==2 and panel.model_label.tooltip_text.contains(record.name),"search and full tooltip for imported model")
	panel.install_pack(data)
	check("already in use" in panel.message.text and panel.pack_picker.item_count==3 and panel.pack_id=="r57-pack","duplicate import keeps staged pack")
	panel.close_button.pressed.emit()
	check(app.discard_dialog.visible,"discard confirmation protects staged pack")
	app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(app.session_state()==session and app.current_world==original and app.snapshot==snap and app.asset_library.packs.has_pack("r57-pack"),"discard restores the world and retains local installation")
	app.open_asset_panel()
	panel=app.asset_panel
	select(panel,"r57-pack")
	panel.apply_button.pressed.emit()
	for i in 180:
		if app.asset_panel==null: break
		await process_frame
	check(app.asset_panel==null and app.pack_id=="r57-pack" and app.current_world.get_node("Assets").get_child(0).get_meta("asset_id")=="pack.r57-pack.module" and app.session_state().revision!=session.revision,"Apply commits the previewed model")
	app.open_map_size_panel()
	await settle()
	check(not app.asset_panel.create_pack_button.is_visible_in_tree() and not app.asset_panel.import_pack_button.is_visible_in_tree(),"dimensions stay independent")
	app.request_editor_close()
	await settle()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixtures.path_join("studio-controlled-vegetation.zip"))),"load vegetation fixture")
	app.open_asset_panel()
	await settle()
	panel=app.asset_panel
	# Change the logical canvas as well as the window so stretching cannot
	# silently turn this into another 1280 × 720 layout test.
	root.content_scale_size=Vector2i(1024,576)
	root.size=Vector2i(1024,576)
	panel.vegetation_panel.advanced_button.button_pressed=true
	await settle()
	check_controls(panel)
	var dock:Rect2=panel.dock.get_global_rect()
	check(root.get_visible_rect().size==Vector2(1024,576) and root.get_visible_rect().encloses(dock) and dock.encloses(panel.vegetation_panel.performance.get_global_rect()) and panel.vegetation_panel.recipe_scroll.size.y>=60,"compact inspector retains scrolling and performance controls")
	root.content_scale_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	await settle()
	var mix:Dictionary=panel.vegetation_mix.duplicate(true)
	panel.create_pack_button.pressed.emit()
	await settle()
	app.request_editor_close()
	await settle()
	check(panel.vegetation_mode and panel.vegetation_panel.is_visible_in_tree() and panel.vegetation_mix==mix and not app.session_state().draft,"back returns to the same vegetation draft")
	app.request_editor_close()
	app.queue_free()
	await settle()
	for file in [path,base+".cfg",base+"/r57-pack.hannespack",base]:
		DirAccess.remove_absolute(file)
	print("R57 ASSET WORKFLOW: %d errors / %d checks"%[errors,checks])
	quit(1 if errors else 0)
