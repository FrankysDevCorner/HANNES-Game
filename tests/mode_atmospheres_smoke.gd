extends SceneTree
# R33: real UI transactions, mode-local profiles, independent scene exports.
var checks:=0
var errors:=0
func _initialize() -> void: call_deferred("run")
func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func settle() -> void:
	await process_frame
	await process_frame
func pick(panel:Control,mode:String,value:Variant) -> bool:
	var picker:OptionButton=panel.atmosphere_pickers[mode]
	for i in picker.item_count:
		var item:Variant=picker.get_item_metadata(i)
		if typeof(item)==typeof(value) and item==value:
			picker.select(i)
			picker.item_selected.emit(i)
			return true
	return false
func press(app:Node,key:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	app._input(event)
	await settle()
func looks(world:Node,energy:float,elevation:float,azimuth:float,ambient:float,fog:float) -> bool:
	var env:Environment=world.get_node("Environment").environment
	var sun:DirectionalLight3D=world.get_node("Sun")
	return is_equal_approx(sun.light_energy,energy) and is_equal_approx(sun.rotation_degrees.x,-elevation) and is_equal_approx(sun.rotation_degrees.y,azimuth) and is_equal_approx(env.ambient_light_energy,ambient) and is_equal_approx(env.fog_density,fog)
func signature(world:Node) -> String:
	var sky:Sky=world.get_node("Environment").environment.sky
	if sky==null or not sky.sky_material is PanoramaSkyMaterial: return ""
	var texture:Texture2D=sky.sky_material.panorama
	if not texture is ImageTexture or texture.get_width()!=1536 or texture.get_height()!=768: return ""
	var image:=texture.get_image()
	if image==null or image.is_empty(): return ""
	return image.get_data().hex_encode().sha256_text()
func expected(world:Node,mode:String) -> bool:
	match mode:
		"experiment","horror-world": return looks(world,1.1,48,-35,.65,.002)
		"horror": return looks(world,.15,18,104,.2,.031)
		"action": return looks(world,.8,19,-55,.55,.007)
		"survival": return looks(world,.28,54,-35,.78,.012)
		"exploration": return looks(world,1.35,12,-75,.48,.006)
	return false
func standalone(mode:String) -> void:
	var scene:=load("res://world.scn") as PackedScene
	var world:=scene.instantiate()
	check(expected(world,mode),"selected mode lighting serialized before ready")
	var before:=signature(world)
	check(not before.is_empty(),"editable embedded panorama with pixels")
	check(not world.has_node("AtmospherePreviewCamera") and world.find_children("*","Control",true,false).is_empty(),"no authoring controls exported")
	root.add_child(world)
	await physics_frame
	await physics_frame
	check(expected(world,mode) and signature(world)==before and (mode!="action" or is_equal_approx(world.get_node("Environment").environment.sky_rotation.y,deg_to_rad(35.0))),"startup retains selected profile and sky rotation")
	if mode.begins_with("horror"):
		var h:Node=world.get_node("HorrorMode")
		check(h.ready_ok and h.use_authored_environment and h.torch.visible and h.charge>0,"Horror keeps functional flashlight without forcing darkness")
	elif mode=="experiment":
		check(world.get_node("Player").enabled,"Experiment starts")
	else:
		var names:Dictionary={"action":"ActionMode","survival":"SurvivalMode","exploration":"ExplorationMode"}
		check(world.get_node(names[mode]).ready_ok,"mission starts independently")
	print("R33 STANDALONE ",mode,": ",errors," errors / ",checks," checks")
	quit(errors)
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		await standalone(args[1]);return
	if args.size()!=3: quit(1);return
	root.size=Vector2i(1280,720)
	var Rules=load("res://scripts/game_rules.gd")
	var Profiles=load("res://scripts/environment_profiles.gd")
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	app.rules_store.path="user://r33-mode-test.cfg"
	app.environment_store.path="user://r33-environment-test.cfg"
	for path in [app.rules_store.path,app.environment_store.path]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	var bytes:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(bytes),"world loads")
	if not is_instance_valid(app.current_world): quit(1);return
	var world:Node3D=app.current_world
	var snapshot:PackedScene=app.snapshot
	var base_profile:Dictionary=app.environment_profile.duplicate(true)
	var key:String=app.rules_key
	var original_rules:Dictionary=app.mode_rules.duplicate(true)
	var default_sky:=signature(world)
	check(default_sky!="" and expected(world,"experiment"),"R32 default world unchanged")
	check(original_rules==Rules.defaults() and not original_rules.has("atmospheres"),"legacy rule data migrates without override")
	var rejected:Dictionary=Rules.validated({"atmospheres":{"unknown":base_profile,"action":"world","survival":{"sky":"bogus"},"horror":null}})
	check(rejected==original_rules,"invalid profile/mode keys fail closed")
	check(await app.select_game_mode(1),"legacy horror starts")
	check(not app.horror.use_authored_environment and app.horror.sun.light_energy<.1 and app.horror.torch.visible,"default darkness retained")
	check(await app.select_game_mode(0) and expected(world,"experiment"),"default horror returns to base")
	var named:Dictionary=Profiles.preset("Alien World")
	named.sky_rotation=35.0
	check(app.environment_store.write_preset("Red planet",named),"named preset available")
	app.open_rules_panel()
	await settle()
	var panel:Control=app.rules_panel
	check(panel.atmosphere_pickers.size()==5 and panel.atmosphere_buttons.size()==5,"every mission tab has selector and live editor")
	check(panel.atmosphere_pickers.horror.get_item_text(0)=="Horror default (dark)" and panel.atmosphere_pickers.action.get_item_text(0)=="World atmosphere","clear differentiated defaults")
	for i in 4:
		panel.tabs.current_tab=i
		await settle()
		var mode:String=Rules.MODE_IDS[i]
		var picker:Rect2=panel.atmosphere_pickers[mode].get_global_rect()
		var button:Rect2=panel.atmosphere_buttons[mode].get_global_rect()
		var bounds:Rect2=panel.tabs.get_global_rect()
		check(bounds.encloses(picker) and bounds.encloses(button) and not picker.intersects(button),"usable atmosphere row layout "+mode)
	check(pick(panel,"horror","world"),"select exact shared world for horror")
	check(pick(panel,"action",named) and panel.atmosphere_pickers.action.get_item_text(panel.atmosphere_pickers.action.selected)=="Red planet (saved)","select custom saved preset in Action")
	check(pick(panel,"survival",Profiles.preset("Overcast")),"survival overcast staged")
	check(pick(panel,"exploration",Profiles.preset("Golden Hour")),"exploration golden hour staged")
	check(app.mode_rules==original_rules and app.snapshot==snapshot and signature(world)==default_sky,"preset selection leaves live world and snapshot unchanged")
	panel.tabs.current_tab=0
	panel.atmosphere_buttons.horror.pressed.emit()
	await settle()
	check(app.environment_panel!=null and not panel.visible and not world.get_node("Player").enabled,"nested editor hides rule studio and locks player")
	check(expected(world,"experiment"),"shared world preview exactly matches")
	var editor:Control=app.environment_panel
	editor.load_profile(Profiles.preset("Alien World"))
	check(signature(world)!=default_sky and expected(world,"action"),"actual live mode preview")
	check(not app.save_project(args[1]+"/draft.zip") and not await app.select_game_mode(2),"draft blocks export and mission")
	await press(app,KEY_ESCAPE)
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	check(app.environment_panel==null and app.rules_panel==panel and panel.visible and not world.get_node("Player").enabled and expected(world,"experiment"),"Esc cancels nested editor and restores world, retaining rule draft")
	check(Rules.mode_atmosphere(panel.draft,"horror")=="world","cancel does not change mode selection")
	panel.apply_button.pressed.emit()
	await settle()
	check(app.rules_store.read(key)==app.mode_rules and app.rules_panel==null,"one atomic config saves rules and atmosphere")
	check(await app.select_game_mode(1) and app.horror.use_authored_environment and expected(world,"horror-world") and app.horror.torch.visible,"explicit world atmosphere honored in horror")
	check(app.save_project(args[1]+"/horror-world.zip"),"export exact world horror")
	check(await app.select_game_mode(0) and expected(world,"experiment"),"switch restores original world")
	app.open_rules_panel()
	await settle()
	panel=app.rules_panel
	panel.tabs.current_tab=0
	panel.atmosphere_buttons.horror.pressed.emit()
	await settle()
	editor=app.environment_panel
	editor.load_profile(Profiles.preset("Horror Night"))
	editor.fields.sun_energy.value=.15
	editor.fields.sun_elevation.value=18
	editor.fields.sun_azimuth.value=104
	editor.fields.ambient_energy.value=.2
	editor.fields.fog_density.value=.031
	check(expected(world,"horror"),"custom values previewed")
	var horror_profile:Dictionary=editor.draft.duplicate(true)
	editor.apply_button.pressed.emit()
	await settle()
	check(app.environment_panel==null and panel.visible and Rules.mode_atmosphere(panel.draft,"horror")==horror_profile and panel.atmosphere_pickers.horror.get_item_text(panel.atmosphere_pickers.horror.selected)=="Custom atmosphere","Use for mode stages complete profile")
	check(Rules.mode_atmosphere(app.mode_rules,"horror")=="world" and expected(world,"experiment"),"nested apply does not persist or alter base")
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	await settle()
	check(Rules.mode_atmosphere(app.mode_rules,"horror")=="world","outer Cancel discards atmosphere")
	app.open_rules_panel()
	await settle()
	panel=app.rules_panel
	panel.atmosphere_buttons.horror.pressed.emit()
	await settle()
	editor=app.environment_panel
	editor.load_profile(horror_profile)
	editor.apply_button.pressed.emit()
	await settle()
	panel.fields.horror.start_charge.value=19
	panel.play_button.pressed.emit()
	await settle()
	for i in 180:
		if not app.busy: break
		await physics_frame
	check(app.game_mode==1 and expected(world,"horror") and app.horror.use_authored_environment and is_equal_approx(app.horror.initial_charge,19.0),"Apply & Play starts selected custom Horror including gameplay rules")
	check(app.snapshot==snapshot and app.current_world==world,"no geometry regeneration")
	check(app.save_project(args[1]+"/horror.zip"),"export custom Horror")
	check(await app.select_game_mode(0) and expected(world,"experiment") and signature(world)==default_sky,"restore all world light properties")
	check(app.environment_store.delete_preset("Red planet") and Rules.mode_atmosphere(app.mode_rules,"action")==named,"attached preset is snapshot not reference")
	check(app.save_project(args[1]+"/experiment.zip"),"base Experiment export independent of overrides")
	var configured:Dictionary=app.mode_rules.duplicate(true)
	var ids:=["action","survival","exploration"]
	var hashes:Array[String]=[default_sky]
	for i in 3:
		var mode:String=ids[i]
		check(await app.select_game_mode(i+2) and expected(world,mode),"resolved distinct "+mode+" atmosphere")
		var hash:=signature(world)
		check(hash!="" and hash not in hashes,"distinct panorama "+mode)
		hashes.append(hash)
		check(app.save_project(args[1]+"/"+mode+".zip"),"export "+mode)
		# Direct mode-to-mode transition tests the restore path, without reimport.
	check(await app.select_game_mode(0) and expected(world,"experiment") and signature(world)==default_sky,"direct switches restore shared world")
	var clone:=snapshot.instantiate()
	check(expected(clone,"experiment") and signature(clone)==default_sky,"committed snapshot untouched by all missions")
	clone.free()
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,app.vegetation_mix,app.render_settings,"wasteland") and app.mode_rules==configured,"asset pack rebuild retains mode atmosphere")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[2])) and app.mode_rules==Rules.defaults(),"different world inherits without leaked atmosphere")
	check(await app.import_studio_world(bytes) and app.mode_rules==configured,"reimport recalls complete profile")
	check(app.apply_environment(Profiles.preset("Overcast")),"change shared atmosphere with overrides present")
	check(await app.select_game_mode(2) and expected(app.current_world,"action"),"explicit mode unaffected by shared changes")
	check(await app.select_game_mode(0) and expected(app.current_world,"survival"),"changed base restores")
	app.open_rules_panel()
	await settle()
	panel=app.rules_panel
	panel.tabs.current_tab=1
	panel.reset_button.pressed.emit()
	check(Rules.mode_atmosphere(panel.draft,"action")==null and Rules.mode_atmosphere(panel.draft,"horror")==horror_profile,"reset only selected mode")
	panel.apply_button.pressed.emit()
	await settle()
	check(await app.select_game_mode(2) and expected(app.current_world,"survival"),"inheritance tracks new shared profile")
	print("R33 MODE ATMOSPHERES: ",errors," errors / ",checks," checks")
	quit(errors)
