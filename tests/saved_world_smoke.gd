extends SceneTree
const Archive=preload("res://scripts/saved_world.gd")
const EnvProfiles=preload("res://scripts/environment_profiles.gd")
const SoundLibrary=preload("res://scripts/sound_library.gd")
const Veg=preload("res://scripts/vegetation_config.gd")
var checks:=0
var errors:=0
var app:Node
var fixture_dir:String
var base:String
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		push_error(label)
	else: print("PASS ",label)
func app_new()->Node:
	var node:Node=load("res://main.tscn").instantiate()
	root.add_child(node)
	node.asset_choices.path=base+"-assets.cfg"
	node.rules_store.path=base+"-rules.cfg"
	node.environment_store.path=base+"-env.cfg"
	node.audio_store.path=base+"-audio.cfg"
	return node
func tamper(path:String,edit:Callable,extra:bool=false)->PackedByteArray:
	var reader:=ZIPReader.new()
	reader.open(path)
	var writer:=ZIPPacker.new()
	var out:=base+"-tamper.zip"
	writer.open(out)
	for name in reader.get_files():
		var bytes:=reader.read_file(name)
		if name=="settings.json":
			var m:Dictionary=JSON.parse_string(bytes.get_string_from_utf8())
			edit.call(m)
			bytes=JSON.stringify(m,"",true,true).to_utf8_buffer()
		writer.start_file(name);writer.write_file(bytes);writer.close_file()
	if extra:
		writer.start_file("../outside.txt");writer.write_file("bad".to_utf8_buffer());writer.close_file()
	reader.close();writer.close()
	return FileAccess.get_file_as_bytes(out)
func close_test_app()->void:
	preload("res://scripts/audio_mixer.gd").stop_all(app.current_world)
	app.queue_free()
	await process_frame
	# Allow the audio thread to release WAV playback after the last mix.
	# Scene time can advance in a single large step after archive I/O.
	var until:=Time.get_ticks_msec()+500
	while Time.get_ticks_msec()<until:
		await process_frame

func run()->void:
	var args:=OS.get_cmdline_user_args()
	fixture_dir=args[0] if args.size()>0 else "res://fixtures"
	base="user://r45-world-test-"+str(Time.get_ticks_usec())
	app=app_new()
	await process_frame
	# Create one combined real source ZIP from existing original fixtures.
	var anchors:=ZIPReader.new();anchors.open(fixture_dir.path_join("studio-neutral-anchors.zip"))
	var terrain:=ZIPReader.new();terrain.open(fixture_dir.path_join("studio-two-vegetation-overlap.zip"))
	var manifest:Dictionary=JSON.parse_string(terrain.read_file("world.json").get_string_from_utf8())
	manifest.assets=JSON.parse_string(anchors.read_file("world.json").get_string_from_utf8()).assets
	anchors.close()
	var writer:=ZIPPacker.new();writer.open(base+"-original.zip")
	writer.start_file("world.json");writer.write_file(JSON.stringify(manifest).to_utf8_buffer());writer.close_file()
	for name in terrain.get_files():
		if name=="world.json":continue
		writer.start_file(name);writer.write_file(terrain.read_file(name));writer.close_file()
	terrain.close();writer.close()
	var source:=FileAccess.get_file_as_bytes(base+"-original.zip")
	check(await app.import_studio_world(source),"import real chunked terrain, anchors and two vegetation zones")
	if app.current_world==null:quit(1);return
	var model_zip:=ZIPReader.new();model_zip.open(fixture_dir.path_join("studio-custom-models.zip"))
	var glb:=PackedByteArray()
	for name in model_zip.get_files():
		if name.begins_with("models/"):glb=model_zip.read_file(name)
	model_zip.close()
	var pack:={"format":"hannes-asset-pack","version":1,"id":"r45-portable","name":"Portable test","author":"HANNES test","license":"MIT","notice":"Original test geometry.","models":[{"id":"module","name":"Module","category":"Props","size_m":1.0,"collision":"static","glb":Marshalls.raw_to_base64(glb)}],"replacements":{"crate":"local:module"}}
	var pack_bytes:=JSON.stringify(pack).to_utf8_buffer()
	check(app.asset_library.packs.import_bytes(pack_bytes,false)=="r45-portable","temporary custom pack with actual GLB")
	var choices:={"0":"pack.r45-portable.module"}
	var transforms:={"0":{"rotation":35.0,"scale":1.25}}
	var mix:={}
	for i in Veg.zone_count(app.source_world):
		var r:=Veg.default_recipe(app.source_world,i)
		for category in Veg.CATEGORIES:r.densities[category]=0
		r.densities.Grass=20+i*10;r.spacing.Grass=1.5+i*.25
		mix[str(i)]=r
	var rendering:Dictionary=app.render_settings.duplicate(true);rendering.mode="instanced";rendering.divisions.Grass=2
	check(await app.apply_asset_choices(choices,"original",transforms,mix,rendering,"r45-portable",1.25,1.3),"apply asset, render, vegetation and size overrides")
	var env:=EnvProfiles.preset("Golden Hour");env.fog_color=Color(.123456,.23,.7,1)
	check(await app.apply_environment(env),"apply custom atmosphere")
	var audio:Dictionary=app.audio_config.duplicate(true);audio.world.wind=35;audio.modes.horror=audio.world.duplicate(true);audio.modes.horror.wind=15
	var pcm:=PackedByteArray();pcm.resize(1600)
	var record:=SoundLibrary.parse("wind","custom.wav",SoundLibrary.wave_bytes(pcm,8000,1))
	app.sound_records={"wind":record}
	check(app.apply_audio_config(audio),"apply audio mix with embedded WAV")
	var rules:Dictionary=app.mode_rules.duplicate(true);rules.atmospheres={"horror":EnvProfiles.preset("Horror Night"),"action":EnvProfiles.preset("Alien World")}
	check(await app.apply_mode_rules(rules),"apply rules and independent mode atmosphere")
	var count:Dictionary=app.current_world.get_node("Vegetation").get_meta("scatter_category_counts",{}).duplicate(true)
	check(await app.select_game_mode(4),"select exploration mission")
	var path:=base+".hannesworld"
	check(app.save_editable_world(path),"save portable world: "+app.status.text)
	var saved:=FileAccess.get_file_as_bytes(path)
	if saved.is_empty():quit(1);return
	var read:=Archive.new();var decoded:=read.read(saved)
	check(not decoded.is_empty(),"archive validation: "+read.error)
	if decoded.is_empty():quit(1);return
	check(decoded.world==source and decoded.library.packs.packs["r45-portable"].source==pack_bytes and decoded.sounds.wind.hash==record.hash,"identical original ZIP, custom GLB pack and WAV")
	var initial_key:String=app.world_key
	await close_test_app()
	# A different cache location: no records, no installed custom pack.
	base+="-fresh"
	app=app_new();await process_frame
	check(not app.asset_library.packs.has_pack("r45-portable"),"fresh library has no custom pack")
	check(await app.load_editable_world(saved),"open saved world: "+app.status.text)
	if app.current_world==null:quit(1);return
	check(app.world_key!=initial_key and app.original_world_bytes==source,"archive identity isolated from source cache")
	check(app.anchor_choices==choices and app.anchor_transforms==transforms and app.vegetation_mix==mix and app.render_settings==rendering and app.world_scale==1.25 and app.world_height_scale==1.3,"all world editor values round-trip")
	check(app.environment_profile==env and app.audio_config==audio and app.sound_records.wind.hash==record.hash and app.mode_rules==rules,"all environment, audio and rule fields round-trip")
	check(app.game_mode==4 and is_instance_valid(app.exploration),"fresh selected mission loaded")
	check(app.current_world.get_node("Vegetation").get_meta("scatter_category_counts",{})==count and app.current_world.get_node("Assets").get_child(0).get_meta("asset_id")=="pack.r45-portable.module","actual vegetation and custom placed asset restored")
	var old:Node=app.current_world
	var bad:=tamper(path,func(m):m.version=99)
	check(not await app.load_editable_world(bad) and app.current_world==old and app.game_mode==4,"unknown version rejected without changing loaded mission")
	bad=tamper(path,func(m):m.world_hash="wrong")
	check(not await app.load_editable_world(bad) and app.current_world==old,"invalid terrain hash rejected")
	bad=tamper(path,func(m):m.scale=999)
	check(not await app.load_editable_world(bad) and app.current_world==old,"invalid scale rejected")
	bad=tamper(path,func(m):m.packs.clear())
	check(not await app.load_editable_world(bad) and app.current_world==old,"missing pack declaration rejected")
	bad=tamper(path,func(_m):pass,true)
	check(not await app.load_editable_world(bad) and app.current_world==old,"unexpected/traversal archive entry rejected")
	check(app.save_editable_world(base+"-resaved.hannesworld"),"restored world can be saved again without installed pack")
	await close_test_app()
	print("R45 SAVED WORLDS: ",checks-errors,"/",checks," passed");quit(errors)
