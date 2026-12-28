extends SceneTree
# R46: first run is playable without visiting configuration panels.
const Veg=preload("res://scripts/vegetation_config.gd")
const Audio=preload("res://scripts/audio_profiles.gd")
const Choices=preload("res://scripts/asset_choices.gd")
const Rules=preload("res://scripts/game_rules.gd")
var checks:=0
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
	else: print("PASS ",label)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var fixture_dir:=args[0] if args.size()>0 else "res://fixtures"
	var base:="user://r46-starter-"+str(Time.get_ticks_usec())
	var app:Node=load("res://main.tscn").instantiate()
	root.add_child(app)
	app.asset_choices.path=base+"-assets.cfg"
	app.audio_store.path=base+"-audio.cfg"
	app.rules_store.path=base+"-rules.cfg"
	app.environment_store.path=base+"-environment.cfg"
	root.size=Vector2i(1280,720)
	await process_frame
	var bytes:=FileAccess.get_file_as_bytes(fixture_dir.path_join("studio-two-vegetation-overlap.zip"))
	check(await app.import_studio_world(bytes),"fresh actual Studio world with two zones")
	if app.current_world==null:quit(1);return
	check(app.game_mode==0 and load("res://scripts/game_rules.gd").MODE_IDS.size()==4 and app.rules_button.text=="Game Modes","Free Play is still mode zero, four missions intact")
	check([app.map_size_button.text,app.asset_button.text,app.rules_button.text,app.environment_button.text,app.audio_button.text]==["Map Size & Height","Assets & Vegetation","Game Modes","Environment","Audio"],"consistent short navigation names")
	check(app.pack_id=="default" and app.asset_library.packs.packs.default.name=="HANNES Standard" and app.asset_library.catalog.entries().size()==118,"built-in standard catalog available without installation")
	var mix:Dictionary=app.vegetation_mix.duplicate(true)
	check(mix.size()==2 and mix==Veg.starter_mix(app.source_world),"every authored zone receives its own initial recipe")
	var counts:Dictionary=app.current_world.get_node("Vegetation").get_meta("scatter_category_counts",{})
	print("STARTER COUNTS ",counts)
	check(counts.get("Grass",0)>0 and counts.get("Dead trees",0)>0 and counts.keys().all(func(k):return k in ["Grass","Dead trees"] or counts[k]==0),"only real grass and dead trees generated")
	var player:Node=app.current_world.get_node("Player")
	var steps:Node=player.get_node_or_null("Footsteps")
	check(app.audio_config==Audio.starter() and steps!=null and not steps.playing and not app.current_world.has_node("Ambience") and not app.current_world.has_node("EventAudio"),"default footsteps, no idle or ambient sound")
	if steps!=null:
		check(is_equal_approx(db_to_linear(steps.volume_db),.48),"60 percent footsteps at 80 percent master")
		steps.advance(player,1.7,true,true,false)
		check(steps.playing and steps.steps_emitted==1,"actual movement event plays existing footstep bank")
		steps.reset_stride(true)
	check(Audio.effective(app.audio_config,"horror")==app.audio_config.world and Audio.preset("Silence").footsteps==0,"missions inherit footsteps; Silence preset still mutes")
	app.open_asset_panel()
	await process_frame
	check(app.asset_panel.vegetation_panel.use_mix.button_pressed and app.asset_panel.vegetation_panel.category_checks.Grass.button_pressed and app.asset_panel.vegetation_panel.category_checks["Dead trees"].button_pressed,"world editor reflects active starter settings")
	app.close_asset_panel()
	await process_frame
	var data:Dictionary=app.source_world
	var key:String=app.world_key
	var audio_key:String=app.rules_key
	# Prior explicit settings (including intentionally empty recipe and silent audio) must survive.
	check(app.asset_choices.write(key,{},"original",{},{}),"persist original forest preference")
	check(app.audio_store.write_world(audio_key,Audio.defaults()),"persist intentional silence")
	check(await app.import_studio_world(bytes) and app.vegetation_mix.is_empty() and app.audio_config==Audio.defaults() and app.current_world.get_node_or_null("Player/Footsteps")==null,"same world honors saved legacy preferences")
	var authored:Dictionary=mix.duplicate(true)
	authored["0"].densities.Grass=22
	authored["1"].densities["Dead trees"]=0
	check(app.asset_choices.write(key,{},"original",{},authored),"persist customized zone recipes")
	check(app.asset_choices.read_vegetation(key,data)==authored,"custom recipes not replaced by starter")
	check(await app.import_studio_world(bytes) and app.vegetation_mix==authored,"reimport applies custom recipes, not starter")
	var path:=base+".hannesworld"
	check(app.save_editable_world(path),"save customized world with intentionally silent mix")
	check(await app.load_editable_world(FileAccess.get_file_as_bytes(path)) and app.vegetation_mix==authored and app.audio_config==Audio.defaults() and app.game_mode==0,"portable file remains authoritative")
	var bare:=FileAccess.get_file_as_bytes(fixture_dir.path_join("studio-neutral-anchors.zip"))
	check(await app.import_studio_world(bare) and Veg.zone_count(app.source_world)==0 and app.vegetation_mix.is_empty() and not app.current_world.has_node("Vegetation"),"no vegetation invented where terrain has no zones")
	check(app.current_world.get_node_or_null("Player/Footsteps")!=null,"footsteps also active on unplanted fresh terrain")
	print("R46 STARTER WORLD: ",checks-errors,"/",checks," passed")
	app.queue_free()
	await process_frame
	quit(errors)
