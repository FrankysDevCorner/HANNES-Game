extends SceneTree
const Assets=preload("res://scripts/game_asset_library.gd")
const Config=preload("res://scripts/vegetation_config.gd")
const PackManager=preload("res://scripts/asset_packs.gd")
var fixture_dir:="res://fixtures"
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()>0: fixture_dir=args[0]
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://pack-smoke.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var lib: RefCounted=app.asset_library
	var packs: RefCounted=lib.packs
	packs.store="user://pack-smoke-"+str(Time.get_ticks_usec())
	var archive:=ZIPReader.new()
	archive.open(fixture_dir.path_join("studio-custom-models.zip"))
	var glb:=PackedByteArray()
	for file in archive.get_files():
		if file.begins_with("models/"): glb=archive.read_file(file)
	archive.close()
	var model:={"id":"module","name":"Test module","category":"Props","size_m":2.0,"collision":"static","glb":Marshalls.raw_to_base64(glb)}
	var moss: Dictionary=model.duplicate()
	moss.id="moss"
	moss.name="Test grass"
	moss.category="Grass"
	moss.collision="none"
	moss.size_m=.4
	var manifest:={"format":"hannes-asset-pack","version":1,"id":"test-pack","name":"Test pack","author":"HANNES test fixture","license":"MIT","notice":"Test-only original geometry.","models":[model,moss],"replacements":{"crate":"local:module"},"vegetation":{"Grass":["local:moss"]},"roles":{"relay":"local:module","threat":"characters.zombie"}}
	var bytes:=JSON.stringify(manifest).to_utf8_buffer()
	var bad:=manifest.duplicate(true)
	bad.id="bad-pack"
	bad.roles.threat="local:module"
	check(packs.import_bytes(JSON.stringify(bad).to_utf8_buffer(),false)=="" and lib.catalog.entry("pack.bad-pack.module").is_empty(),"invalid role rejected atomically")
	bad=manifest.duplicate(true)
	bad.id="../unsafe"
	check(packs.import_bytes(JSON.stringify(bad).to_utf8_buffer(),false)=="","unsafe pack ID rejected")
	check(packs.import_bytes(bytes)=="test-pack","valid embedded GLB pack imported: "+packs.error)
	check(packs.import_bytes(bytes)=="" and packs.has_pack("test-pack"),"duplicate rejected")
	check(packs.anchor("crate","default")=="crate" and packs.anchor("crate","test-pack")=="pack.test-pack.module","default and themed anchors")
	check(packs.role("relay","test-pack")=="pack.test-pack.module" and packs.role("battery","test-pack")=="survival.battery_big","role mapping and fallback")
	var template: Dictionary=lib.prepare("pack.test-pack.module")
	check(not template.is_empty() and is_equal_approx(template.bounds.position.y,0.0) and is_equal_approx(template.bounds.size[template.bounds.size.max_axis_index()],2.0),"custom model grounded and scaled")
	var restored:=Assets.new()
	restored.packs.store=packs.store
	restored.packs.load_local()
	check(restored.packs.has_pack("test-pack") and not restored.prepare("pack.test-pack.module").is_empty(),"persisted pack reloads")
	var world_bytes:=FileAccess.get_file_as_bytes(fixture_dir.path_join("studio-neutral-anchors.zip"))
	check(await app.import_studio_world(world_bytes),"world loads")
	var original: Node3D=app.current_world.get_node("Assets").get_child(0)
	var pos:=original.position
	app.open_asset_panel()
	await process_frame
	var editor: Control=app.asset_panel
	var idx: int=editor.pack_item("test-pack")
	editor.select_pack(idx)
	check(editor.pack_id=="test-pack" and editor.previews.has(0) and original.get_meta("asset_id")=="crate","theme selection is staged")
	app.close_asset_panel()
	await process_frame
	check(app.pack_id=="default" and original.visible,"cancel preserves original")
	check(await app.apply_asset_choices({},"original",null,null,null,"test-pack"),"pack applied transaction")
	var current: Node3D=app.current_world.get_node("Assets").get_child(0)
	check(current.get_meta("asset_id")=="pack.test-pack.module" and current.position.is_equal_approx(pos),"model swapped without moving anchor")
	check(await app.import_studio_world(world_bytes) and app.pack_id=="test-pack","per-world pack restored")
	var output: String=args[1] if args.size()>1 else "user://pack-smoke-export.zip"
	check(app.save_project(output),"export custom pack world")
	archive=ZIPReader.new()
	archive.open(output)
	check(archive.file_exists("ASSET-PACK-NOTICES.txt") and "Test-only original geometry." in archive.read_file("ASSET-PACK-NOTICES.txt").get_string_from_utf8(),"license notice in export")
	archive.close()
	check(await app.apply_asset_choices({},"original",null,null,null,"default") and app.current_world.get_node("Assets").get_child(0).get_meta("asset_id")=="crate","original restored")
	var importer=preload("res://scripts/world_importer.gd").new()
	var data: Dictionary=importer.read_path(fixture_dir.path_join("studio-controlled-vegetation.zip"))
	var recipe: Dictionary=Config.default_recipe(data,0)
	var mix: Dictionary={"0":recipe}
	var prepared: Dictionary=lib.prepare_world(data,{},"original",{},mix,{},"test-pack")
	check(not prepared.is_empty() and prepared.game_vegetation_pools.Grass[0].id=="pack.test-pack.moss" and prepared.game_vegetation_mix==mix,"custom vegetation preserves recipe")
	check(packs.pool("Trees","wasteland")[0]=="nature.dead_tree_1","built-in Wasteland demonstration")
	var wasteland: Dictionary=lib.prepare_world(data,{},"original",{},mix,{},"wasteland")
	check(not wasteland.is_empty() and wasteland.game_vegetation_pools.Trees[0].id=="nature.dead_tree_1" and wasteland.game_vegetation_template.id=="nature.dead_tree_4","Wasteland category and legacy forest")
	check(packs.role("threat","wasteland")=="characters.zombie" and not lib.prepare(packs.role("threat","wasteland")).is_empty(),"bundled alternate threat prepares")
	# Reproduce R24's oscillation on an edge longer than 0.65 s.
	var h=preload("res://scripts/horror_mode.gd").new()
	h.enemy=Node3D.new()
	h.player=CharacterBody3D.new()
	root.add_child(h.enemy)
	root.add_child(h.player)
	for i in 4:
		h.graph.add_point(i,Vector3(i*4,0,0))
		if i>0: h.graph.connect_points(i-1,i)
	h.navigation.configure(h.enemy,h.player,h.graph,{})
	h.player.position=Vector3(12,1,0)
	var monotonic:=true
	for i in 130:
		var old: float=h.enemy.position.x
		h.move_enemy(.02)
		if h.enemy.position.x<old-.001: monotonic=false
	check(monotonic and h.enemy.position.x>9.0,"enemy advances across multiple graph edges without oscillation")
	h.player.free()
	h.enemy.free()
	h.free()
	# Clean test files; installed production packs are never touched.
	DirAccess.remove_absolute(packs.store.path_join("test-pack.hannespack"))
	DirAccess.remove_absolute(packs.store)
	DirAccess.remove_absolute(app.asset_choices.path)
	if args.size()<2: DirAccess.remove_absolute(output)
	print("ASSET PACKS SUMMARY %d/%d passed"%[checks-failures,checks])
	quit(failures)
