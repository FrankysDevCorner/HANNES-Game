extends RefCounted
## Snapshot is packed once, before play; no rerolling or rebuilding on export.
var error := ""
const COPY_BLOCK_BYTES := 1024 * 1024
const PROJECT_TEMPLATE := "res://templates/export_project.godot.txt"

func export_project(snapshot: PackedScene, path: String, includes_bundled_assets := false, pack_notices := "", world_title := "My World", max_bytes := 0) -> bool:
	error = ""
	if snapshot == null or snapshot.get_state().get_node_count()==0:
		error = "No generated world."
		return false
	# Portable CPU transforms are authoritative; never require GPU buffer
	# serialization, including the Web/headless renderers.
	var has_instancing:=false
	var has_spatial_water:=false
	var has_footsteps:=false
	var has_events:=false
	var has_horror:=false
	var has_action:=false
	var has_survival:=false
	var has_ridge:=false
	var has_exploration:=false
	var state:=snapshot.get_state()
	var mode_rules: Dictionary={}
	var objectives:Array=[]
	for i in state.get_node_count():
		if state.get_node_type(i)=="MultiMeshInstance3D": has_instancing=true
		if state.get_node_type(i)=="AudioStreamPlayer3D" and state.get_node_name(i)=="water": has_spatial_water=true
		if state.get_node_type(i)=="AudioStreamPlayer" and state.get_node_name(i)=="Footsteps": has_footsteps=true
		if state.get_node_type(i)=="Node3D" and state.get_node_name(i)=="EventAudio": has_events=true
		if state.get_node_name(i)=="HorrorMode": has_horror=true
		if state.get_node_name(i)=="ActionMode": has_action=true
		if state.get_node_name(i)=="SurvivalMode": has_survival=true
		if state.get_node_name(i)=="ExplorationMode": has_exploration=true
		if state.get_node_name(i)=="RidgeMode": has_ridge=true
		if state.get_node_name(i) in ["RidgeMode","HorrorMode","ActionMode","SurvivalMode","ExplorationMode"]:
			for j in state.get_node_property_count(i):
				if state.get_node_property_name(i,j)=="mission":
					var data:Dictionary=state.get_node_property_value(i,j)
					mode_rules=data.get("rules",{})
					objectives=data.get("objectives",[])
	var portable:=snapshot
	if has_instancing:
		var root:=snapshot.instantiate()
		for node in root.find_children("*","MultiMeshInstance3D",true,false):
			if node.has_meta("vegetation_batch"): node.multimesh=null
		portable=PackedScene.new()
		var packed:=portable.pack(root)
		root.free()
		if packed!=OK:
			error="Could not pack portable vegetation batches."
			return false
	# Unique staging files: a failure must never delete an earlier valid export.
	var token:="%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var scene_path:="user://world_snapshot-"+token+".scn"
	var stage:=path+".part-"+token+".zip"
	var files := {"scripts/walker.gd":"res://templates/walker.gd.txt","world.scn":scene_path,"LICENSE":"res://templates/LICENSE.txt"}
	if mode_rules.has("events"): files["scripts/world_events.gd"]="res://templates/world_events.gd.txt"
	for rule in mode_rules.get("events",[]):
		if rule.trigger in ["generator","switch"]:
			files["scripts/event_devices.gd"]="res://templates/event_devices.gd.txt"
			break
	if not objectives.is_empty(): files["scripts/mission_sequence.gd"]="res://templates/mission_sequence.gd.txt"
	if has_footsteps:
		files["scripts/footstep_player.gd"]="res://templates/footstep_player.gd.txt"
	if has_events:
		files["scripts/event_audio.gd"]="res://templates/event_audio.gd.txt"
	if has_spatial_water:
		files["scripts/spatial_water_player.gd"]="res://templates/spatial_water_player.gd.txt"
	if has_instancing:
		files["scripts/vegetation_batch.gd"]="res://templates/vegetation_batch.gd.txt"
	if has_horror or has_action:
		files["scripts/chase_navigation.gd"]="res://templates/chase_navigation.gd.txt"
	if has_horror:
		files["scripts/horror_mode.gd"]="res://templates/horror_mode.gd.txt"
	if has_action:
		files["scripts/action_mode.gd"]="res://templates/action_mode.gd.txt"
	if has_survival:
		files["scripts/survival_mode.gd"]="res://templates/survival_mode.gd.txt"
	if has_ridge:
		for script in ["ridge_mode","ridge_visuals"]:
			files["scripts/"+script+".gd"]="res://templates/"+script+".gd.txt"
	if has_exploration:
		files["scripts/exploration_mode.gd"]="res://templates/exploration_mode.gd.txt"
	if includes_bundled_assets:
		files["HANNES-MODELS.txt"]="res://templates/HANNES-MODELS.txt"
	# Validate every template before creating the archive. Script UID sidecars
	# retain Godot's source identity in a fresh, independent project.
	var generated:Dictionary={}
	var title:=world_title.strip_edges().replace("\r"," ").replace("\n"," ").replace("\t"," ").validate_filename()
	if title.is_empty(): title="My World"
	if not FileAccess.file_exists(PROJECT_TEMPLATE):
		error="Missing Godot project template."
		return false
	var template:=FileAccess.get_file_as_string(PROJECT_TEMPLATE)
	if template.count('config/name="My World"')!=1:
		error="Invalid Godot project template."
		return false
	generated["project.godot"]=template.replace('config/name="My World"',"config/name="+var_to_str(title)).to_utf8_buffer()
	for name in files:
		if name=="world.scn": continue
		var source:String=files[name]
		if not FileAccess.file_exists(source):
			error="Missing export resource: "+name
			return false
		if str(name).ends_with(".gd"):
			var script_path:="res://"+str(name)
			var uid:=ResourceLoader.get_resource_uid(script_path)
			if uid==ResourceUID.INVALID_ID:
				error="Missing Godot script UID: "+str(name)
				return false
			generated[str(name)+".uid"]=(ResourceUID.id_to_text(uid)+"\n").to_utf8_buffer()
	if not pack_notices.is_empty(): generated["ASSET-PACK-NOTICES.txt"]=pack_notices.to_utf8_buffer()
	if ResourceSaver.save(portable,scene_path)!=OK:
		error="Could not serialize the world scene."
		remove_staging(scene_path,stage)
		return false
	# Serialized external dependencies must be real exported scripts. Images,
	# meshes, audio and materials belong in the scene as local subresources.
	for dependency in ResourceLoader.get_dependencies(scene_path):
		var dependency_path:=dependency.get_slice("::",dependency.get_slice_count("::")-1)
		if not dependency_path.begins_with("res://") or not dependency_path.ends_with(".gd") or not files.has(dependency_path.trim_prefix("res://")):
			error="Godot export has an unresolved external dependency: "+dependency
			remove_staging(scene_path,stage)
			return false
	var mode_readme:=""
	if has_horror:
		mode_readme="\nSurvival Horror\n"
		var steps:=PackedStringArray()
		if mode_rules.get("require_fuse",false):
			steps.append("Open the supply cabinet [E], then take the fuse [E]. ")
		if mode_rules.get("link_antenna",false):
			steps.append("Link the antenna [E] and wait for the green light. ")
		if mode_rules.get("antenna_first",false): steps.reverse()
		mode_readme+="".join(steps)
		mode_readme+="Activate the relay [E]. "
		if mode_rules.get("hold_seconds",0)>0:
			mode_readme+="Stay within 5 m for %d seconds. The transmission pauses outside this area. Aim the flashlight at the threat to stop it during transmission. "%mode_rules.hold_seconds
		mode_readme+="The mission ends at the relay. " if mode_rules.get("finish_at_relay",false) else "Return to extraction [E]. "
		mode_readme+="Walk over batteries to recharge. F toggles the flashlight. The threat moves in the dark. R restarts the mission.\n"
	if has_action: mode_readme+="\nAction FPS: clear the fictional zombie encounter. Click to capture, then left click to fire. R reloads, approach ammo and health supplies, T restarts the entire encounter, Esc releases/pause. The standalone scene starts a fresh encounter.\n"
	if has_action and mode_rules.get("senses",false):
		mode_readme+="Sight & Sound is active. Break line of sight, walk to make less noise and move away from the last place they heard you. Step back or sidestep as a zombie raises its arms.\n"
	if has_survival: mode_readme+="\nSurvival: collect wood, food and water using E near supplies. Q eats, F drinks. Collect the required logs and light the signal fire [E], survive the configured active time. R restarts; Esc pauses. Standalone starts a fresh expedition.\n"
	if has_exploration: mode_readme+="\nExploration: survey the configured stations [E] nearby. M opens/closes the terrain map and journal. R resets the survey. After all stations are recorded, continue freely. Standalone starts a fresh survey.\n"
	if not objectives.is_empty():
		mode_readme="\nCustom mission\n"
		for n in objectives.size(): mode_readme+="%d. %s\n"%[n+1,objectives[n].name]
		mode_readme+="Follow the steps in order. Move inside the gold ring for location steps. Hold timers pause outside 3 m.\n"
		if has_action: mode_readme+="Click to fire, R to reload and T to restart. Defeated targets count even if cleared early.\n"
		if has_exploration: mode_readme+="E records the active station. M opens the map and R restarts.\n"
		if has_horror: mode_readme+="Use E to interact and F for the flashlight. Stay within 5 m during transmission. R restarts.\n"
		if has_survival: mode_readme+="E collects supplies and lights the fire, Q eats, F drinks and R restarts. Rescue time runs from the start.\n"
	if has_ridge:
		mode_readme+="\nSignal Ridge — Hold E at a gold deposit to mine one energy cell. Press E at a research station to power it. Q spends a cell on a 12 m EMP. Move out of range or break line of sight before a drone fires. Deposits regrow after 12 s. Power all stations and finish any scripted steps. R starts a new run. Esc pauses.\n"
		if mode_rules.has("rescue_seconds"):
			mode_readme+="After the objectives, stay in the cyan ring at the %s for %d seconds. Leaving pauses the countdown. Drones can still attack. Q spends one cell to jam them.\n"%["pinned pickup" if mode_rules.get("anchors",{}).has("extraction") else "player start",mode_rules.rescue_seconds]
	if mode_rules.has("events"):
		mode_readme+="\nWorld Events run once per playthrough. See scripts/world_events.gd and the events list in the mission rules. Restart the mission to reset effects and timers.\n"
	if files.has("scripts/event_devices.gd"):
		mode_readme+="\nInteractive objects: approach the numbered generator or switch and press E. Its matching gate or light activates once per run. Restart to reset the devices.\n"
	if not mode_rules.is_empty(): mode_readme+="\nConfigured game rules (embedded in the mission):\n"+JSON.stringify(mode_rules,"  ")+"\n"
	if has_footsteps: mode_readme+="\nFootsteps: one player with embedded one-shot clips and authored road geometry. Edit its volume and clips; collision ancestry chooses the sound surface.\n"
	if has_events: mode_readme+="\nGame events: editable one-shot audio under EventAudio, embedded clips, separate local and 3D enemy gains. Runtime players are created on demand. Enemy sounds share three positional voices. Steps follow travel distance. Sight & Sound adds a snarl on detection and a warning as an attack starts.\n"
	if has_spatial_water: mode_readme+="\nSpatial water: a single positional water source follows the nearest sampled water surface (editable range and positions). The standalone script and mono loop are embedded.\n"
	generated["README.md"]=("# "+title+"\n\nOpen project.godot in Godot 4.8 and open world.scn from the FileSystem dock to edit the original terrain chunks, assets, colliders, lighting and player. Press F5 to play the independent project. All material textures, skies and enabled audio are embedded in the editable scene. MultiMesh vegetation batches retain the portable transform data and rebuild through their included script. The selected game mode starts a fresh mission. The exported project uses the Compatibility renderer and its default display settings; local HANNES Game graphics preferences are deliberately not included. No HANNES app, external project folder or plugin is required.\n\nClick to capture the mouse. Use WASD to move, Shift to sprint, Space to jump and Esc to release the mouse. The upper-right counter shows engine-reported FPS.\n\nThe included MIT license covers HANNES-authored code and original assets. Imported user models and textures retain their original licenses; the project author is responsible for preserving those notices and having redistribution rights.\n"+mode_readme).to_utf8_buffer()
	var zip:=ZIPPacker.new()
	if zip.open(stage)!=OK:
		error="Could not create temporary project ZIP."
		remove_staging(scene_path,stage)
		return false
	for name in files:
		if not add_disk_file(zip,name,files[name]):
			error="Could not write "+name
			break
	if error.is_empty():
		for name in generated:
			if not add_file(zip,name,generated[name]):
				error="Could not write "+name
				break
	if zip.close()!=OK and error.is_empty(): error="Could not finalize project ZIP."
	DirAccess.remove_absolute(scene_path)
	if error.is_empty():
		var archive:=FileAccess.open(stage,FileAccess.READ)
		var length:=archive.get_length() if archive!=null else 0
		if archive!=null: archive.close()
		if length<=0: error="Project ZIP is empty."
		elif max_bytes>0 and length>max_bytes: error="Project ZIP exceeds the browser transfer limit. Reduce world or texture size and try again."
	if error.is_empty():
		var expected:=files.keys()+generated.keys()
		if not verify_archive(stage,expected,generated["project.godot"]):
			error="Project ZIP failed the final file inventory check."
	if error.is_empty() and DirAccess.rename_absolute(stage,path)!=OK:
		error="Could not replace the destination project ZIP."
	if not error.is_empty():
		remove_staging(scene_path,stage)
		return false
	return true

func remove_staging(scene_path:String,stage:String)->void:
	for path in [scene_path,stage]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)

func verify_archive(path:String,expected:Array,project:PackedByteArray)->bool:
	var archive:=ZIPReader.new()
	if archive.open(path)!=OK: return false
	var actual:Array=[]
	for name in archive.get_files():
		if not name.ends_with("/"): actual.append(name)
	actual.sort()
	expected.sort()
	var ok:=actual==expected and archive.read_file("project.godot")==project
	archive.close()
	return ok

func add_disk_file(zip:ZIPPacker,name:String,source:String)->bool:
	var file:=FileAccess.open(source,FileAccess.READ)
	if file==null: return false
	var length:=file.get_length()
	if length<=0 or zip.start_file(name)!=OK:
		file.close()
		return false
	var ok:=true
	# Stream the potentially hundreds-of-MiB scene instead of copying it all
	# into a second PackedByteArray on the Web heap.
	while file.get_position()<length:
		var count:=mini(COPY_BLOCK_BYTES,length-file.get_position())
		var bytes:=file.get_buffer(count)
		if bytes.size()!=count or zip.write_file(bytes)!=OK:
			ok=false
			break
	file.close()
	return zip.close_file()==OK and ok

func add_file(zip: ZIPPacker, name: String, data: PackedByteArray) -> bool:
	return zip.start_file(name) == OK and zip.write_file(data) == OK and zip.close_file() == OK
