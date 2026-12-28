extends SceneTree
var errors: Array[String] = []
const SELECTED := {"0":"nature.pine_tree_5","1":"survival.battery_big","2":"characters.zombie","3":"survival.tent"}
func _initialize() -> void: call_deferred("run")
func check(condition: bool,label: String) -> void:
	if not condition:
		errors.append(label)
		push_error(label)
func validate(world: Node3D) -> void:
	var assets := world.get_node("Assets")
	check(assets.get_child_count()==4,"four neutral anchors")
	for i in 4:
		var a: Node3D=assets.get_child(i)
		check(a.get_meta("asset_id")==SELECTED[str(i)],"choice "+str(i))
		check(a.get_meta("anchor_index")==i,"index "+str(i))
		check(not a.find_children("*","MeshInstance3D",true,false).is_empty(),"meshes "+str(i))
		for mesh in a.find_children("*","MeshInstance3D",true,false):
			check(mesh.mesh!=null and mesh.owner==world,"editable mesh "+str(i))
	var tree: Node3D=assets.get_child(0)
	var battery: Node3D=assets.get_child(1)
	var zombie: Node3D=assets.get_child(2)
	check(tree.get_node_or_null("Body/Collision")!=null,"tree trunk collision")
	check(battery.find_children("*","StaticBody3D",true,false).is_empty(),"pickup prop nonblocking")
	check(zombie.get_node_or_null("Body/Collision")!=null,"actor collision")
	var players=zombie.find_children("*","AnimationPlayer",true,false)
	check(players.size()==1,"actor rig")
	if players.size()==1:
		var ap: AnimationPlayer=players[0]
		for clip in ["ZombieAttack","ZombieBite","ZombieCrawl","ZombieIdle","ZombieRun","ZombieWalk"]:
			check(ap.has_animation(clip),"clip "+clip)
		check(ap.autoplay=="ZombieIdle","autoplay")
		var sk=zombie.find_children("*","Skeleton3D",true,false)
		check(sk.size()==1,"skeleton")
		if sk.size()==1:
			var skeleton: Skeleton3D=sk[0]
			ap.play("ZombieIdle")
			ap.seek(0,true)
			var p:=skeleton.get_bone_pose_rotation(0)
			ap.seek(.8,true)
			check(not p.is_equal_approx(skeleton.get_bone_pose_rotation(0)) or ap.current_animation_position>.5,"idle playback")
	check(world.get_meta("bundled_assets",false),"third-party asset metadata")
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await process_frame
		validate(world)
		print("GAME ASSET STANDALONE: ",errors.size()," errors")
		quit(0 if errors.is_empty() else 1)
		return
	if args.size()!=2: quit(1); return
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path="user://r17-smoke-choices.cfg"
	DirAccess.remove_absolute(app.asset_choices.path)
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(bytes),"world import")
	if app.current_world==null: quit(1); return
	check(app.world_key.length()==64 and app.asset_button!=null,"world controls")
	check(app.current_world.get_node("Assets").get_child(0).get_meta("asset_id")=="crate","neutral default")
	check(app.asset_library.catalog.entries().size()==118,"118 catalog entries")
	app.open_asset_panel()
	check(app.asset_panel!=null and not app.current_world.get_node("Player").enabled,"panel pauses player")
	check(app.asset_panel.markers.size()==4 and app.asset_panel.selected_anchor==-1,"four world markers, initially unselected")
	app.asset_panel.markers[0].pressed.emit()
	check(app.asset_panel.selected_anchor==0 and app.asset_panel.asset_list.item_count==119,"direct marker selection and catalog inventory")
	app.asset_panel.search.text="battery"
	app.asset_panel.refresh_catalog()
	check(app.asset_panel.asset_list.item_count==2,"search filter")
	check(app.asset_panel.choices.is_empty(),"filter alone does not assign")
	app.asset_panel.select_asset(0)
	check(not app.asset_panel.choices.is_empty() and app.asset_panel.previews.has(0),"click stages model in world")
	app.close_asset_panel()
	check(app.anchor_choices.is_empty() and app.current_world.get_node("Assets").get_child(0).visible,"cancel discards staging and restores original")
	check(not await app.apply_asset_choices({"0":"res://untrusted.gd"}),"invalid catalog IDs fail closed")
	check(await app.apply_asset_choices(SELECTED),"transaction applied")
	validate(app.current_world)
	check(app.anchor_choices==SELECTED,"applied choices")
	check(app.save_project(args[1]),"independent export")
	check(await app.import_studio_world(bytes),"same world reopened")
	validate(app.current_world)
	check(app.anchor_choices==SELECTED,"local selection reload")
	DirAccess.remove_absolute(app.asset_choices.path)
	print("GAME ASSET LIBRARY: ",errors.size()," errors")
	quit(0 if errors.is_empty() else 1)
