extends SceneTree
const Assets=preload("res://scripts/game_asset_library.gd")
const FULL="pack.field.station"
var app:Node
var errors:=0
var checks:=0

func _initialize()->void: call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
	else: print("PASS ",label)

func apply(panel:Control)->bool:
	return await app.apply_asset_choices(panel.choices,panel.profile,panel.transforms,panel.vegetation_mix,panel.vegetation_panel.render_settings,panel.pack_id)

func write(path:String,bytes:PackedByteArray)->void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var fixtures:=args[0]
	var dir:=args[1]
	var base:=dir.path_join("packs")
	var path:=base.path_join("field.hannespack")
	var archive:=ZIPReader.new()
	archive.open(fixtures.path_join("studio-custom-models.zip"))
	var glb:=PackedByteArray()
	for file in archive.get_files():
		if file.begins_with("models/"): glb=archive.read_file(file)
	archive.close()
	var model:={"id":"station","name":"Station","category":"Props","size_m":1.235,"glb":Marshalls.raw_to_base64(glb)}
	var data:={"format":"hannes-asset-pack","version":1,"id":"field","name":"Field","notice":"First edition","license":"MIT","author":"Test","models":[model],"roles":{"relay":"local:station"},"replacements":{"crate":"local:station"}}
	var bytes:=JSON.stringify(data).to_utf8_buffer()
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path=dir.path_join("choices.cfg")
	app.asset_library=Assets.new()
	app.asset_library.packs.store=base
	await process_frame
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixtures.path_join("studio-neutral-anchors.zip"))),"anchor fixture loads")
	app.open_asset_panel()
	var panel:Control=app.asset_panel
	check(not panel.edit_pack_button.visible,"standard pack is protected")
	panel.select_pack(panel.pack_item("wasteland"))
	panel.edit_pack_button.pressed.emit()
	check(panel.pack_studio.editing=="" and panel.pack_studio.draft.manifest.replacements.crate=="survival.trashcan","built-in theme opens as an independent copy")
	panel.pack_studio.request_close()
	panel.install_pack(bytes)
	panel.select_anchor(0)
	panel.stage_model(FULL)
	check(await apply(panel),"initial custom pack applied")
	var original:RefCounted=app.asset_library
	var revision:String=app.session_state().revision
	check(is_equal_approx(original.prepare(FULL).bounds.size.y,1.235),"initial model cached")
	app.open_asset_panel()
	panel=app.asset_panel
	panel.open_browser()
	panel.browser.search.text="station"
	panel.browser.filter_items()
	panel.browser.edit_button.pressed.emit()
	var edit:Control=panel.pack_studio
	check(app.active_editor()==edit and edit.tabs.current_tab==1 and edit.selected_model=="station" and not edit.has_changes(),"gallery opens model without rounding or dirtying it")
	app.request_editor_close()
	check(panel.browser.visible and panel.browser.search.text=="station","Back keeps gallery context")
	panel.browser.request_close()
	panel.edit_pack_button.pressed.emit()
	edit=panel.pack_studio
	check(not edit.fields.id.editable and edit.local and edit.direct.size()==1,"stable identity and usage")
	edit.fields.name.text="Outpost"
	edit.fields.name.text_changed.emit("Outpost")
	edit.model_size.value=2.75
	check(edit.draft.manifest.id=="field","rename does not change ID")
	edit.replacing="station"
	check(not edit.add_glb("bad.glb",PackedByteArray([1,2])) and edit.draft.model("station").glb==model.glb,"invalid geometry leaves old model intact")
	# Stretch this fixture along X and update the accessor bounds.
	var swap:=glb.duplicate()
	var start:=28+int(glb.decode_u32(12))
	for i in 36:
		var offset:=start+12*i
		swap.encode_float(offset,glb.decode_float(offset)*3.0)
	var header:=glb.slice(20,start-8).get_string_from_utf8().replace("[-1,0,-1]","[-3,0,-1]").replace("[1,2,1]","[3,2,1]").to_utf8_buffer()
	for i in header.size(): swap[20+i]=header[i]
	check(edit.add_glb("different.glb",swap) and edit.draft.model("station").glb!=model.glb and edit.draft.manifest.roles.relay=="local:station","different GLB retains mappings")
	edit.replacing=""
	edit.request_install()
	check(panel.library!=original and app.asset_library==original and panel.preview_ids[0]==FULL and panel.preview_bounds[0].size.x>2.7,"same-ID preview refreshes geometry")
	check(FileAccess.get_file_as_bytes(path)==bytes and app.session_state().draft,"local file protected while staged")
	app.request_editor_close()
	app.discard_dialog.get_ok_button().pressed.emit()
	await process_frame
	check(app.asset_library==original and app.session_state().revision==revision and FileAccess.get_file_as_bytes(path)==bytes,"Cancel restores original library and world")
	app.open_asset_panel()
	panel=app.asset_panel
	data.name="Remote update"
	data.notice="Updated credit"
	model.size_m=3.0
	model.glb=Marshalls.raw_to_base64(swap)
	panel.install_pack(JSON.stringify(data).to_utf8_buffer())
	edit=panel.pack_studio
	check(edit.incoming and edit.fields.name.text==data.name,"same-ID import enters review")
	edit.request_install()
	check(edit.review.visible and app.asset_library==original,"update requires confirmation")
	edit.review.get_ok_button().pressed.emit()
	write(path,"other version".to_utf8_buffer())
	check(not await apply(panel) and app.asset_library==original and app.asset_panel==panel and FileAccess.get_file_as_string(path)=="other version","concurrent local change blocks commit without losing draft")
	write(path,bytes)
	check(await apply(panel) and app.session_state().revision!=revision and app.anchor_choices["0"]==FULL,"same-ID Apply changes revision and retains direct pins")
	var reloaded:=Assets.new()
	reloaded.packs.store=base
	reloaded.packs.load_local()
	check(reloaded.packs.packs.field.name==data.name and reloaded.prepare(FULL).bounds.size.x>2.99 and reloaded.packs.role("relay","field")==FULL,"updated geometry, name and roles survive restart")
	var world:=dir.path_join("updated.hannesworld")
	check(app.save_editable_world(world) and app.save_project(dir.path_join("updated.zip")),"portable and standalone export")
	archive.open(dir.path_join("updated.zip"))
	check("Updated credit" in archive.read_file("ASSET-PACK-NOTICES.txt").get_string_from_utf8(),"standalone credits updated")
	archive.close()
	app.open_asset_panel()
	panel=app.asset_panel
	panel.edit_pack_button.pressed.emit()
	edit=panel.pack_studio
	edit.remove_selected()
	edit.request_install()
	check(edit.review.visible and "1 direct" in edit.review.dialog_text,"losing a pinned model warns before staging")
	edit.review.hide()
	edit.request_removal()
	check(edit.review.visible and "Ember Vale" in edit.review.dialog_text,"active pack fallback disclosed")
	edit.review.get_ok_button().pressed.emit()
	check(panel.pack_id=="default" and panel.choices.is_empty() and panel.library.catalog.entry(FULL).is_empty() and FileAccess.file_exists(path),"removal staged without touching file")
	check(await apply(panel) and not FileAccess.file_exists(path) and app.asset_library.prepare(FULL).is_empty(),"Apply removes file, catalog and cached model")
	check(await app.load_editable_world(FileAccess.get_file_as_bytes(world)) and app.asset_library.prepare(FULL).bounds.size.x>2.99,"saved world retains its embedded pack")
	app.asset_library.packs.store=base
	write(path,bytes)
	app.open_asset_panel()
	panel=app.asset_panel
	panel.edit_pack_button.pressed.emit()
	edit=panel.pack_studio
	check(not edit.local,"embedded copy marked separately")
	edit.model_size.value=1.5
	edit.request_install()
	check(await apply(panel) and FileAccess.get_file_as_bytes(path)==bytes and is_equal_approx(app.asset_library.prepare(FULL).bounds.size.x,1.5),"editing embedded copy preserves same-ID local file")
	app.queue_free()
	await process_frame
	print("R73 PACK CHANGES: %d errors / %d checks"%[errors,checks])
	quit(1 if errors else 0)
