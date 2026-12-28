extends SceneTree
const Exporter=preload("res://scripts/project_exporter.gd")
var errors:=0
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if ok: print("PASS ",label)
	else:
		errors+=1
		push_error(label)
func failure_cases(dir:String)->void:
	var exporter:=Exporter.new()
	var path:=dir.path_join("previous.zip")
	var sentinel:="previous valid export".to_utf8_buffer()
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(sentinel)
	file.close()
	var world:=Node3D.new()
	var prop:=Sprite3D.new()
	# Deliberately keep a dependency to the Game project rather than an
	# embedded resource. This must not escape in a supposedly portable ZIP.
	prop.texture=load("res://hannes_environment/golden.jpg")
	world.add_child(prop)
	prop.owner=world
	var bad:=PackedScene.new()
	check(bad.pack(world)==OK,"External-resource negative fixture packed")
	world.free()
	check(not exporter.export_project(bad,path) and exporter.error.contains("unresolved external dependency"),"External resource fails closed: "+exporter.error)
	check(FileAccess.get_file_as_bytes(path)==sentinel,"Dependency rejection leaves previous ZIP untouched")
	var tiny:=Node3D.new()
	var snapshot:=PackedScene.new()
	snapshot.pack(tiny)
	tiny.free()
	check(not exporter.export_project(snapshot,path,false,"","Tiny",1) and exporter.error.contains("browser transfer limit"),"Oversized browser export rejected before publication")
	check(FileAccess.get_file_as_bytes(path)==sentinel,"Size rejection leaves previous ZIP untouched")
	check(exporter.export_project(snapshot,path,false,"","World \"quoted\" / name"),"Successful export replaces destination only after verification: "+exporter.error)
	var zip:=ZIPReader.new()
	var valid:=zip.open(path)==OK
	if valid:
		var config:=zip.read_file("project.godot").get_string_from_utf8()
		valid=config.contains('config/name="World _quoted_ _ name"') and zip.get_files().has("scripts/walker.gd.uid")
		zip.close()
	check(valid,"Project title escaped and script UID emitted")
	DirAccess.remove_absolute(path)
	var clean:=true
	for name in DirAccess.get_files_at(dir):
		if name.contains(".part-"): clean=false
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with("world_snapshot-"): clean=false
	check(clean,"No orphan staging files")
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3: quit(1);return
	var dir:String=args[2]
	failure_cases(dir)
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"Actual R52 chunk-textured Studio world imported")
	if not is_instance_valid(app.current_world):quit(1);return
	var before:PackedScene=app.snapshot
	root.scaling_3d_scale=.75
	root.msaa_3d=Viewport.MSAA_2X
	Engine.max_fps=120
	check(app.save_project(dir.path_join("textured.zip")),"Actual textured world exports independently: "+app.exporter.error)
	check(app.snapshot==before and is_equal_approx(root.scaling_3d_scale,.75),"Export does not mutate live snapshot or graphics")
	root.scaling_3d_scale=1.0
	root.msaa_3d=Viewport.MSAA_DISABLED
	Engine.max_fps=0
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])),"Vegetated Studio world imported")
	for i in [0,1,2,3,4]:
		check(await app.select_game_mode(i),"Select game mode %d"%i)
		var title:String=["free","horror","action","survival","exploration"][i]
		check(app.save_project(dir.path_join(title+".zip")),"Export "+title+": "+app.exporter.error)
	print("R54 PORTABLE EXPORT: %d errors / %d checks"%[errors,checks])
	quit(1 if errors else 0)
