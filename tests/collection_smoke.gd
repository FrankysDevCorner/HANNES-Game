extends SceneTree
const Library=preload("res://scripts/game_asset_library.gd")
const Draft=preload("res://scripts/asset_pack_draft.gd")
var errors:=0
var checks:=0
func _initialize()->void: call_deferred("run")
func check(test:bool,what:String)->void:
	checks+=1
	if not test:
		errors+=1
		push_error(what)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	root.size=Vector2i(1024,576)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path=args[2].path_join("choices.cfg")
	var lib:RefCounted=app.asset_library
	lib.packs.store=args[2].path_join("packs")
	check(lib.packs.packs.default.name=="Ember Vale","built-in theme")
	var base:Array=lib.catalog.entries()
	check(base.size()==118 and base.all(func(r):return r.author=="HANNES Game" and r.license=="MIT"),"originals only")
	var draft:=Draft.new(lib.packs)
	check(draft.compatible("vegetation","Rocks","nature.rock_1") and draft.compatible("roles","ammo","nature.rock_1"),"rock scatter and legacy prop")
	for id in ["characters.zombie","characters.zombie_smooth"]:
		var actor:Node=lib.prepare(id).actor.instantiate()
		root.add_child(actor)
		var rig:Skeleton3D=actor.find_children("*","Skeleton3D",true,false)[0]
		var player:AnimationPlayer=actor.find_children("*","AnimationPlayer",true,false)[0]
		check(rig.get_bone_count()==11,"articulated walker")
		for clip in ["ZombieIdle","ZombieWalk","ZombieRun","ZombieCrawl","ZombieBite","ZombieAttack"]:
			player.play(clip)
			player.seek(0,true)
			var pose:=rig.get_bone_pose_rotation(1)
			player.seek(player.current_animation_length*.23,true)
			check(not pose.is_equal_approx(rig.get_bone_pose_rotation(1)),clip+" movement")
		actor.free()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1].path_join("studio-neutral-anchors.zip"))),"terrain")
	var names:=["Deadwood","Rust-County","Sunny-Shores"]
	for key in names:
		var id:String=key.to_lower()
		app.open_asset_panel()
		await process_frame
		var panel:Control=app.asset_panel
		check(panel.add_pack.is_visible_in_tree() and panel.dock.get_global_rect().encloses(panel.add_pack.get_global_rect()),"F2 pack menu fits")
		panel.add_pack.get_popup().id_pressed.emit(1)
		check(is_instance_valid(panel.pack_studio),"open authoring")
		panel.close_pack_studio()
		panel.add_pack.get_popup().id_pressed.emit(0)
		check(panel.picking_pack and is_instance_valid(panel.pack_dialog),"open file picker")
		panel.pack_dialog.file_selected.emit(args[0].path_join(key+".hannespack"))
		check(panel.pack_id==id and panel.pack_summary.visible,"direct import "+panel.message.text)
		if panel.pack_id!=id:quit(1);return
		var data:Dictionary=lib.packs.packs[id]
		var report:Dictionary=lib.packs.coverage(data)
		check(report.other.is_empty() and report.vegetation==10 and report.props==12,"coverage")
		check(draft.reopen(data.source) and draft.manifest.models.size()==117 and not draft.build_bytes().is_empty(),"editable pack")
		for m in draft.manifest.models:
			check(not lib.prepare("pack."+id+"."+m.id).is_empty(),m.name)
		app.close_asset_panel()
		check(await app.apply_asset_choices({"1":"nature.rock_1"},"original",null,null,null,id),"apply")
		check(app.current_world.get_node("Assets").get_child(1).get_meta("asset_id").begins_with("pack."+id+"."),"pack replacement")
		check(app.save_editable_world(args[2].path_join(id+".hannesworld")),"portable save")
		check(app.save_project(args[2].path_join(id+".zip")),"independent project")
	var fresh:=Library.new()
	fresh.packs.store=lib.packs.store
	fresh.packs.load_local()
	for key in names:
		var id:String=key.to_lower()
		check(fresh.packs.has_pack(id),"local reinstall")
		check(await app.load_editable_world(FileAccess.get_file_as_bytes(args[2].path_join(id+".hannesworld"))) and app.pack_id==id,"load embedded "+id)
	app.queue_free()
	await create_timer(.4).timeout
	print("R87 COLLECTION: %d errors / %d checks"%[errors,checks])
	quit(0 if errors==0 else 1)
