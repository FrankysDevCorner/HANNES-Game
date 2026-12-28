extends SceneTree
var errors: Array[String]=[]
const CHOICES:={"0":"nature.pine_tree_5","1":"survival.battery_big"}
const TRANSFORMS:={"0":{"rotation":90.0,"scale":2.0},"1":{"rotation":-35.0,"scale":3.0}}
func _initialize() -> void: call_deferred("run")
func check(condition: bool,label: String) -> void:
	if not condition:
		errors.append(label)
		push_error(label)
func validate(world: Node3D) -> void:
	var assets:=world.get_node("Assets")
	check(assets.get_child_count()==4,"four anchors retained")
	for i in 2:
		var a: Node3D=assets.get_child(i)
		var t: Dictionary=TRANSFORMS[str(i)]
		check(a.get_meta("asset_id")==CHOICES[str(i)],"choice persisted "+str(i))
		check(is_equal_approx(float(a.get_meta("asset_scale")),float(t.scale)),"scale persisted "+str(i))
		check(is_equal_approx(a.rotation_degrees.y,float(t.rotation)),"rotation persisted "+str(i))
		check(a.visible,"committed object visible "+str(i))
	check(not world.has_node("WorldEditPreview"),"editor excluded from world")
	check(assets.get_child(2).get_meta("asset_id")=="crate","unassigned anchor unchanged")
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await process_frame
		validate(world)
		print("WORLD EDIT STANDALONE: ",errors.size()," errors")
		quit(0 if errors.is_empty() else 1);return
	if args.size()!=2: quit(1);return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path="user://r18-editor-smoke.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(bytes),"world import")
	if app.current_world==null: quit(1);return
	var original:=app.current_world.get_node("Assets").get_child(0) as Node3D
	var snapshot: PackedScene=app.snapshot
	var orig_camera: Camera3D=app.current_world.get_node("Player/Eyes")
	app.open_asset_panel()
	var editor=app.asset_panel
	await process_frame
	await process_frame
	check(editor!=null and editor.markers.size()==4 and editor.selected_anchor==-1,"direct overview markers")
	check(root.get_camera_3d()==editor.camera and not app.current_world.get_node("Player").enabled,"editor camera, player paused")
	for marker in editor.markers.values():
		check(marker.visible and marker.get_global_rect().end.x<editor.dock.get_global_rect().position.x,"overview marker projects into uncovered world")
	check(editor.dock.get_global_rect().end.y<=editor.get_viewport_rect().size.y,"dock inside viewport")
	editor.markers[0].pressed.emit()
	await process_frame
	await process_frame
	check(editor.rotation_input.visible and editor.scale_input.visible,"rotation and scale in inspector only")
	check(editor.selected_anchor==0 and editor.content.visible,"marker opens contextual inspector")
	editor.search.text="pine tree 5";editor.refresh_catalog()
	check(editor.asset_list.item_count==1 and editor.choices.is_empty(),"search is not an edit")
	editor.select_asset(0)
	check(editor.choices.get("0")=="nature.pine_tree_5" and editor.previews.has(0) and not original.visible,"model selection immediately previews in place")
	var preview: Node3D=editor.previews[0]
	check(preview.global_position.is_equal_approx(original.global_position) and preview.scale.is_equal_approx(Vector3.ONE*1.5),"preview uses original anchor scale/location")
	editor.set_transform(90,2)
	check(is_equal_approx(preview.rotation_degrees.y,90) and preview.scale.is_equal_approx(Vector3.ONE*2),"live rotation and scale")
	check(app.source_world.assets[0].rotation==45 and app.source_world.assets[0].scale==1.5,"Studio data untouched")
	check(app.snapshot==snapshot and original.get_meta("asset_id")=="crate","live edit does not mutate committed world")
	var clone:=snapshot.instantiate()
	check(clone.get_node("Assets").get_child(0).visible and clone.get_node("Assets").get_child(0).get_meta("asset_id")=="crate","staged changes excluded from snapshot")
	clone.free()
	editor.reset_transform()
	check(not editor.transforms.has("0") and is_equal_approx(preview.rotation_degrees.y,45),"reset to Studio transform")
	# Numeric controls are the one transform surface; they still preview live.
	editor.rotation_input.value=90
	check(is_equal_approx(preview.rotation_degrees.y,90),"rotate field invokes live preview")
	editor.scale_input.value=2
	check(preview.scale.x>1.5,"scale field invokes live preview")
	app.close_asset_panel()
	await process_frame
	check(original.visible and app.snapshot==snapshot and app.anchor_choices.is_empty() and app.anchor_transforms.is_empty(),"cancel restores original and choices")
	check(root.get_camera_3d()==orig_camera and app.current_world.get_node("Player").enabled,"cancel restores player camera")
	check(not await app.apply_asset_choices(CHOICES,"original",{"0":{"rotation":181.0,"scale":1.0}}),"invalid transform rejected")
	check(not await app.apply_asset_choices(CHOICES,"original",{"99":{"rotation":0.0,"scale":1.0}}),"unknown anchor transform rejected")
	check(await app.apply_asset_choices(CHOICES,"original",TRANSFORMS),"apply model and transform transaction")
	validate(app.current_world)
	check(app.anchor_transforms==TRANSFORMS,"local overrides committed")
	check(app.save_project(args[1]),"export")
	check(await app.import_studio_world(bytes),"same world reopened")
	validate(app.current_world)
	check(app.anchor_choices==CHOICES and app.anchor_transforms==TRANSFORMS,"local preferences restored")
	# R17 config schema remains readable (no transforms in old files).
	var config:=ConfigFile.new()
	config.set_value(app.world_key,"choices",CHOICES)
	config.set_value(app.world_key,"profile","original")
	var legacy_path: String="user://r18-legacy-choices.cfg"
	config.save(legacy_path)
	var legacy=load("res://scripts/asset_choices.gd").new()
	legacy.path=legacy_path
	check(legacy.read(app.world_key,app.source_world,app.asset_library.catalog)==CHOICES and legacy.read_transforms(app.world_key,app.source_world).is_empty(),"R17 preference file compatibility")
	DirAccess.remove_absolute(legacy_path)
	app.open_asset_panel()
	editor=app.asset_panel
	editor.markers[0].pressed.emit()
	check(is_equal_approx(float(editor.rotation_input.value),90) and is_equal_approx(float(editor.scale_input.value),2),"selected inspector reflects overrides")
	editor.search.text="default crate";editor.refresh_catalog();editor.select_asset(0)
	check(editor.choices.get("0","crate")=="crate" and editor.previews.has(0),"default crate can be previewed")
	app.close_asset_panel()
	await process_frame
	validate(app.current_world)
	DirAccess.remove_absolute(app.asset_choices.path)
	print("WORLD EDIT: ",errors.size()," errors")
	quit(0 if errors.is_empty() else 1)
