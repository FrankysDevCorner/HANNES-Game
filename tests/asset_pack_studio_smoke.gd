extends SceneTree
const Draft=preload("res://scripts/asset_pack_draft.gd")
const Assets=preload("res://scripts/game_asset_library.gd")
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func choose(list: ItemList,id: String) -> int:
	for i in list.item_count:
		if list.get_item_metadata(i)==id: return i
	return -1
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var fixture: String=args[0] if not args.is_empty() else "res://fixtures"
	var archive:=ZIPReader.new()
	archive.open(fixture.path_join("studio-custom-models.zip"))
	var glb:=PackedByteArray()
	for f in archive.get_files():
		if f.begins_with("models/"): glb=archive.read_file(f)
	archive.close()
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://r26-studio-choices.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var packs: RefCounted=app.asset_library.packs
	packs.store="user://r26-studio-"+str(Time.get_ticks_usec())
	var initial_catalog: int=app.asset_library.catalog.entries().size()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixture.path_join("studio-neutral-anchors.zip"))),"fixture opens")
	var original: Node3D=app.current_world
	app.open_asset_panel()
	await process_frame
	var editor: Control=app.asset_panel
	editor.browse_button.pressed.emit()
	await process_frame
	editor.create_pack_button.pressed.emit()
	await process_frame
	await process_frame
	var studio: Control=editor.pack_studio
	check(is_instance_valid(studio) and studio.tabs.get_tab_count()==3 and studio.get_global_rect().end.y<=studio.get_viewport_rect().size.y,"Studio opens as a bounded three-tab editor")
	check(studio.build_pack().is_empty(),"empty metadata cannot export")
	for pair in [["name","Holiday Outpost"],["author","HANNES test fixture"],["license","MIT"]]:
		var f: LineEdit=studio.fields[pair[0]]
		f.text=pair[1]
		f.text_changed.emit(pair[1])
	studio.fields.notice.text="Original test-only geometry; MIT."
	studio.fields.notice.text_changed.emit()
	check(studio.draft.manifest.id=="holiday-outpost","human name creates a stable slug")
	check(not studio.add_glb("bad.glb",PackedByteArray([1,2,3])) and studio.draft.manifest.models.is_empty(),"malformed GLB rejected before adding")
	studio.tabs.current_tab=1
	await process_frame
	check(studio.add_glb("Supply Module.glb",glb),"import valid GLB in UI")
	var supply: String=studio.selected_model
	check(studio.preview_root.get_child_count()>0 and studio.preview_label.text.contains("triangles"),"real normalized model preview")
	studio.model_size.value=2.0
	studio.model_collision.select(1)
	studio.model_collision.item_selected.emit(1)
	check(studio.commit_model(true) and is_equal_approx(float(studio.draft.model(supply).size_m),2.0),"size and collision metadata applied")
	check(studio.add_glb("Supply Module.glb",glb) and studio.selected_model!=supply,"duplicate filenames get unique stable IDs")
	var grass: String=studio.selected_model
	studio.model_category.select(Draft.CATEGORIES.find("Grass"))
	studio.model_category.item_selected.emit(studio.model_category.selected)
	studio.model_size.value=.4
	check(studio.commit_model(true) and studio.draft.model(grass).category=="Grass","model category configurable")
	check(studio.draft.assignment("vegetation","Grass")==["local:"+grass],"categorized model assigned to vegetation pool")
	check(studio.draft.auto_pools()==0,"automatic pool assignment idempotent")
	studio.tabs.current_tab=2
	await process_frame
	studio.group_picker.select(0)
	studio.group_picker.item_selected.emit(0)
	var i:=choose(studio.slot_list,"crate")
	check(i>=0,"anchor slot exposed")
	studio.slot_list.select(i)
	studio.slot_list.item_selected.emit(i)
	i=choose(studio.target_list,"local:"+supply)
	check(i>=0,"compatible imported prop candidate")
	studio.target_list.select(i)
	studio.target_list.item_selected.emit(i)
	studio.commit_mapping()
	check(studio.draft.assignment("replacements","crate")==["local:"+supply],"anchor mapping via UI")
	studio.group_picker.select(2)
	studio.group_picker.item_selected.emit(2)
	i=choose(studio.slot_list,"relay")
	studio.slot_list.select(i)
	studio.slot_list.item_selected.emit(i)
	check(choose(studio.target_list,"local:"+grass)<0 and choose(studio.target_list,"local:"+supply)>=0,"relay excludes vegetation")
	i=choose(studio.target_list,"local:"+supply)
	studio.target_list.select(i)
	studio.target_list.item_selected.emit(i)
	studio.commit_mapping()
	check(studio.draft.assignment("roles","relay")==["local:"+supply],"gameplay role mapped")
	i=choose(studio.slot_list,"threat")
	studio.slot_list.select(i)
	studio.slot_list.item_selected.emit(i)
	check(choose(studio.target_list,"local:"+supply)<0 and choose(studio.target_list,"characters.zombie")>=0,"threat only supports bundled actors")
	# Remove/reclassify draft models and guarantee no stale references.
	check(studio.draft.update_model(grass,"Grass", "Rocks",.4,"longest","none") and studio.draft.assignment("vegetation","Grass").is_empty(),"incompatible mapping cleared on category change")
	check(studio.draft.update_model(grass,"Grass","Grass",.4,"longest","none") and studio.draft.auto_pools()==1,"category restored")
	var temp_id: String=studio.draft.add_model("Temporary.glb",glb)
	check(studio.draft.assign("roles","battery",["local:"+temp_id]),"draft model can be assigned role")
	studio.draft.remove_model(temp_id)
	check(studio.draft.assignment("roles","battery").is_empty(),"removing model prunes mapping")
	var bytes: PackedByteArray=studio.build_pack()
	check(not bytes.is_empty() and not packs.has_pack("holiday-outpost") and app.asset_library.catalog.entries().size()==initial_catalog and app.current_world==original,"validate/export leaves installed catalog and world untouched")
	var output: String=args[1] if args.size()>1 else "user://r26-test.hannespack"
	check(studio.write_pack(output,bytes) and FileAccess.get_file_as_bytes(output)==bytes,"native pack export exact bytes")
	var other:=Assets.new()
	check(other.packs.import_bytes(bytes,false)=="holiday-outpost" and other.packs.pool("Grass","holiday-outpost")==["pack.holiday-outpost."+grass],"portable file accepted by normal pack importer")
	studio.request_install()
	await process_frame
	check(not is_instance_valid(editor.pack_studio) and editor.pack_id=="holiday-outpost" and app.pack_id=="default" and app.current_world==original,"install selects staged pack without committing world")
	check(packs.validate_bytes(bytes) and packs.import_bytes(bytes,false).is_empty(),"export validation can recheck existing ID, duplicate installation still rejected")
	check(await app.apply_asset_choices({},"original",null,null,null,"holiday-outpost"),"apply created pack")
	check(app.current_world.get_node("Assets").get_child(0).get_meta("asset_id")=="pack.holiday-outpost."+supply,"created model actually placed")
	var project_path:="user://r26-studio-project.zip"
	check(app.save_project(project_path),"export themed independent project")
	archive=ZIPReader.new()
	archive.open(project_path)
	check(archive.file_exists("ASSET-PACK-NOTICES.txt") and "Original test-only geometry" in archive.read_file("ASSET-PACK-NOTICES.txt").get_string_from_utf8(),"author attribution retained")
	archive.close()
	# Unsaved draft cancel and no accidental world/editor exit.
	app.open_asset_panel()
	await process_frame
	editor=app.asset_panel
	editor.open_pack_studio()
	await process_frame
	studio=editor.pack_studio
	studio.draft.metadata("name","Discard me")
	studio.request_close()
	check(studio.confirmation.visible and is_instance_valid(editor.pack_studio),"dirty draft requests confirmation")
	studio.confirmation.confirmed.emit()
	await process_frame
	check(not is_instance_valid(editor.pack_studio) and is_instance_valid(app.asset_panel) and app.pack_id=="holiday-outpost","discard returns to editor, not world")
	app.close_asset_panel()
	await process_frame
	DirAccess.remove_absolute(packs.store.path_join("holiday-outpost.hannespack"))
	DirAccess.remove_absolute(packs.store)
	DirAccess.remove_absolute(app.asset_choices.path)
	DirAccess.remove_absolute(project_path)
	if args.size()<2: DirAccess.remove_absolute(output)
	print("ASSET PACK STUDIO SUMMARY %d/%d passed"%[checks-failures,checks])
	quit(failures)
