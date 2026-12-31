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
	var dock:Rect2=panel.dock.get_global_rect()
	var compact:bool=panel.pack_picker.is_visible_in_tree() and dock.encloses(panel.pack_picker.get_global_rect()) and not panel.pack_heading.is_visible_in_tree()
	panel.open_browser()
	await settle()
	var a:Rect2=panel.import_pack_button.get_global_rect()
	var b:Rect2=panel.create_pack_button.get_global_rect()
	var area:Rect2=root.get_visible_rect()
	check(compact and panel.import_pack_button.is_visible_in_tree() and panel.create_pack_button.is_visible_in_tree() and area.encloses(a) and area.encloses(b) and not a.intersects(b),"separate library commands fit")
	panel.browser.back_button.pressed.emit()
	await settle()
	check(panel.import_pack_button.text=="Import pack…" and panel.create_pack_button.text=="Create pack…" and panel.pack_item("@import")==-1 and panel.pack_item("@create")==-1,"actions visible outside installed packs")

func filter_by(picker:OptionButton,value:String)->void:
	for i in picker.item_count:
		if picker.get_item_metadata(i)==value or (value=="" and i==0):
			picker.select(i)
			picker.item_selected.emit(i)
			return
	check(false,"Missing filter "+value)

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
	app.tools_button.pressed.emit()
	await settle()
	check(app.tools_list.get_child_count()==3 and app.asset_button.is_visible_in_tree() and app.navigation_row.get_node_or_null("AssetPacks")==null and app.asset_button.text=="Assets & Vegetation","one asset entry in Free Play")
	app.asset_button.pressed.emit()
	await settle()
	var panel:Control=app.asset_panel
	check(panel.title_label.text==app.asset_button.text and not app.navigation.visible,"title follows navigation")
	await check_controls(panel)
	panel.browse_button.pressed.emit()
	await settle()
	var browser:Control=panel.browser
	check(app.active_editor()==browser and not panel.dock.visible and not app.session_state().draft,"library is a read-only subview until Use model")
	check(browser.matches.size()==panel.rows.size() and browser.grid.get_child_count()==12 and browser.selected.id=="crate" and browser.live.own_world_3d,"first page and isolated model viewer")
	for frame in 14: await process_frame
	check(browser.pending.is_empty() and browser.grid.get_child(11).get_child(0).texture!=null,"all twelve thumbnails prepared")
	browser.next.pressed.emit()
	check(browser.page==1 and browser.selected.id==panel.rows[12].id and browser.pending.size()==12,"next page replaces thumbnail queue")
	var thumbnails:=12
	while true:
		for frame in 14: await process_frame
		for card in browser.grid.get_children():
			if card is Button and card.get_child(0).texture!=null: thumbnails+=1
		if browser.next.disabled: break
		browser.next.pressed.emit()
	check(thumbnails==panel.rows.size() and browser.grid.get_child(11) is not Button,"every bundled entry loads, last page pads only empty cells")
	browser.previous.pressed.emit()
	check(browser.page==8 and not browser.next.disabled,"previous page restores navigation")
	filter_by(browser.category,"Dead trees")
	check(browser.page==0 and not browser.matches.is_empty() and browser.matches.all(func(row): return row.category=="Dead trees"),"category filter resets page")
	search(browser,"no-such-asset")
	check(browser.empty.visible and browser.use_button.disabled and browser.live==null and browser.pending.is_empty(),"no stale selection on empty results")
	filter_by(browser.category,"")
	search(browser,"PINE tree 5")
	check(browser.matches.size()==1 and browser.selected.id=="nature.pine_tree_5","case-insensitive multiword filtering")
	var mouse:=InputEventMouseButton.new()
	mouse.pressed=true
	mouse.button_index=MOUSE_BUTTON_LEFT
	browser.stage_input(mouse)
	var motion:=InputEventMouseMotion.new()
	motion.relative=Vector2(22,5)
	var before:Vector3=browser.camera.position
	browser.stage_input(motion)
	mouse.button_index=MOUSE_BUTTON_WHEEL_UP
	browser.stage_input(mouse)
	check(not browser.camera.position.is_equal_approx(before) and browser.zoom>1.0,"drag and scroll change preview camera")
	browser.reset_button.pressed.emit()
	check(browser.camera.position.is_equal_approx(before) and browser.zoom==1.0,"reset view restores framing")
	app.request_editor_close()
	await settle()
	check(app.active_editor()==panel and panel.browser==null and panel.selected_anchor==-1 and not app.session_state().draft,"Escape leaves the world and anchor untouched")
	panel.open_browser()
	search(panel.browser,"pine tree 5")
	panel.browser.destination.select(1)
	panel.browser.use_button.pressed.emit()
	await settle()
	check(panel.selected_anchor==1 and panel.choices.get("1")=="nature.pine_tree_5" and app.anchor_choices.is_empty() and app.snapshot==snap and app.session_state().draft,"Use model stages only the chosen anchor")
	panel.open_browser()
	check(panel.browser.selected.id=="nature.pine_tree_5" and panel.browser.destination.get_selected_id()==1,"reopen finds selected item and anchor")
	search(panel.browser,"default crate")
	panel.browser.use_button.pressed.emit()
	check(panel.choices.is_empty() and not app.session_state().draft,"return to default clears staged edit")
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
	panel.open_browser()
	search(panel.browser,"trashcan")
	check(panel.browser.matches.size()==2 and panel.browser.selected.id=="crate" and panel.browser.selected.resolved=="survival.trashcan" and app.session_state().draft,"library previews mapped model and retains slot identity")
	panel.browser.back_button.pressed.emit()
	check(panel.search.text=="trashcan" and panel.selected_anchor==0,"Back retains inspector filter and anchor")
	check(panel.choices.is_empty() and app.pack_id=="default" and app.snapshot==snap and app.session_state().draft,"pack preview never commits to world")
	panel.open_browser()
	await settle()
	panel.create_pack_button.pressed.emit()
	await settle()
	check(panel.pack_studio.close_button.text=="Back" and not panel.dock.visible and not panel.footer.visible,"pack editor replaces underlying actions")
	panel.pack_studio.close_button.pressed.emit()
	await settle()
	check(panel.pack_studio==null and panel.selected_anchor==0 and panel.pack_id=="wasteland" and panel.search.text=="trashcan" and panel.preview_ids[0]=="survival.trashcan","Back preserves preview, anchor and search")
	panel.browser.back_button.pressed.emit()
	select(panel,"default")
	check(not app.session_state().draft and panel.previews.is_empty() and panel.filtered.size()==1 and panel.model_label.text=="Default crate","restoring original refreshes search and clears draft")
	panel.install_pack("glTF".to_ascii_buffer())
	check("Create pack" in panel.message.text and not app.session_state().draft,"raw GLB points to Create pack")
	panel.install_pack("{}".to_utf8_buffer())
	check(app.asset_library.packs.packs.size()==2 and panel.pack_id=="default" and not app.session_state().draft,"invalid import keeps selection")
	panel.open_browser()
	await settle()
	panel.import_pack_button.pressed.emit()
	await settle()
	check(app.session_state().busy and panel.picking_pack and panel.apply_button.disabled and panel.create_pack_button.disabled,"picker locks the transaction")
	app.request_editor_close()
	check(app.active_editor()==panel.browser and not app.discard_dialog.visible,"picker blocks closing its parent")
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
	panel.open_browser()
	await settle()
	panel.import_pack_button.pressed.emit()
	await settle()
	panel.pack_dialog.hide()
	panel.pack_dialog.file_selected.emit(ProjectSettings.globalize_path(path))
	await settle()
	check(panel.pack_id=="r57-pack" and panel.pack_picker.selected==panel.pack_item("r57-pack") and app.pack_id=="default" and panel.preview_ids[0]=="pack.r57-pack.module","import stages installed GLB pack")
	check(panel.dock.size.x<=panel.DOCK_WIDTH+1 and panel.dock.get_global_rect().encloses(panel.model_label.get_global_rect()),"long pack and model names fit")
	await check_controls(panel)
	search(panel,"field module")
	check(panel.filtered.size()==2 and panel.model_label.tooltip_text.contains(record.name),"search and full tooltip for imported model")
	panel.open_browser()
	filter_by(panel.browser.source,"pack.r57-pack")
	search(panel.browser,"field module")
	await settle()
	check(panel.browser.matches.size()==2 and panel.browser.selected.resolved=="pack.r57-pack.module" and panel.browser.live!=null,"source filter includes imported model and mapped slot")
	check(root.get_visible_rect().encloses(panel.browser.get_global_rect()) and panel.browser.title.tooltip_text.contains(record.name),"long names fit and retain tooltips")
	panel.browser.back_button.pressed.emit()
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
	check(not app.asset_panel.browse_button.is_visible_in_tree() and not app.asset_panel.create_pack_button.is_visible_in_tree() and not app.asset_panel.import_pack_button.is_visible_in_tree(),"dimensions stay independent")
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
	await check_controls(panel)
	var dock:Rect2=panel.dock.get_global_rect()
	check(root.get_visible_rect().size==Vector2(1024,576) and root.get_visible_rect().encloses(dock) and dock.encloses(panel.vegetation_panel.performance.get_global_rect()) and panel.vegetation_panel.recipe_scroll.size.y>=60,"compact inspector retains scrolling and performance controls")
	panel.open_browser()
	await settle()
	check(root.get_visible_rect().encloses(panel.browser.get_global_rect()) and root.get_visible_rect().encloses(panel.browser.back_button.get_global_rect()),"compact gallery retains navigation")
	check(panel.anchors.is_empty() and not panel.browser.use_button.visible and not panel.browser.destination.visible and panel.browser.live!=null,"without anchors the library is browse-only")
	app.request_editor_close()
	await settle()
	check(panel.vegetation_mode and not app.session_state().draft,"library returns to vegetation controls")
	root.content_scale_size=Vector2i(1280,720)
	root.size=Vector2i(1280,720)
	await settle()
	var mix:Dictionary=panel.vegetation_mix.duplicate(true)
	panel.open_browser()
	await settle()
	panel.create_pack_button.pressed.emit()
	await settle()
	app.request_editor_close()
	await settle()
	panel.browser.back_button.pressed.emit()
	await settle()
	check(panel.vegetation_mode and panel.vegetation_panel.is_visible_in_tree() and panel.vegetation_mix==mix and not app.session_state().draft,"back returns to the same vegetation draft")
	app.request_editor_close()
	app.queue_free()
	await settle()
	for file in [path,base+".cfg",base+"/r57-pack.hannespack",base]:
		DirAccess.remove_absolute(file)
	print("R68 ASSET WORKFLOW: %d errors / %d checks"%[errors,checks])
	quit(1 if errors else 0)
