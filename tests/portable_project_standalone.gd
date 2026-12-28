extends SceneTree
## Runs in the exported project alone, with no imported HANNES resources.
var errors:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	if ok: print("PASS ",label)
	else:
		errors+=1
		push_error(label)
func run()->void:
	var mode:String=OS.get_cmdline_user_args()[0]
	var title:String=OS.get_cmdline_user_args()[1]
	check(ProjectSettings.get_setting("application/config/name")==title,"World name preserved in project settings")
	check(ProjectSettings.get_setting("rendering/renderer/rendering_method")=="gl_compatibility" and is_equal_approx(root.scaling_3d_scale,1.0) and Engine.max_fps==0 and root.msaa_3d==Viewport.MSAA_DISABLED,"Independent project uses original display defaults")
	var deps:=ResourceLoader.get_dependencies("res://world.scn")
	var dependency_ok:=not deps.is_empty()
	for dependency in deps:
		var path:=dependency.get_slice("::",dependency.get_slice_count("::")-1)
		dependency_ok=dependency_ok and path.begins_with("res://scripts/") and FileAccess.file_exists(path) and FileAccess.file_exists(path+".uid")
	check(dependency_ok,"Scene dependency paths and UID sidecars are all local")
	var packed:=load("res://world.scn") as PackedScene
	check(packed!=null,"Independent scene loads")
	if packed==null:quit(1);return
	var world:=packed.instantiate()
	root.add_child(world)
	for i in 3: await physics_frame
	var terrain:=world.get_node_or_null("Terrain")
	check(terrain!=null and terrain.get_child_count()==64,"All 64 chunks retained")
	check(world.get_node_or_null("Player")!=null,"Playable player retained")
	if mode=="textured":
		var textures:Dictionary={}
		var valid:=true
		var albedos:Array[Image]=[]
		for chunk in terrain.get_children():
			var mesh:Mesh=chunk.get_node("Mesh").mesh
			var mat:=mesh.surface_get_material(0) as StandardMaterial3D
			if mat==null or mat.albedo_texture==null or mat.normal_texture==null or mat.roughness_texture==null:
				valid=false
				continue
			valid=valid and mat.albedo_texture.get_width()==528 and mat.albedo_texture.get_height()==528
			textures[mat.albedo_texture.get_instance_id()]=true
			albedos.append(mat.albedo_texture.get_image())
		check(valid and textures.size()==64,"All independently baked PBR textures retained")
		var seams:=albedos.size()==64
		if seams:
			for row in range(8):
				for col in range(7):
					var i:=row*8+col
					for y in [8,128,256,519]:
						seams=seams and albedos[i].get_pixel(519,y).is_equal_approx(albedos[i+1].get_pixel(8,y))
			for row in range(7):
				for col in range(8):
					var i:=row*8+col
					for x in [8,128,256,519]:
						seams=seams and albedos[i].get_pixel(x,519).is_equal_approx(albedos[i+8].get_pixel(x,8))
		check(seams,"Chunk core edges match after independent export")
	elif mode!="free":
		var mission:=world.get_node_or_null({"horror":"HorrorMode","action":"ActionMode","survival":"SurvivalMode","exploration":"ExplorationMode"}[mode])
		check(mission!=null and mission.ready_ok,"Standalone mission initializes: "+mode)
	else:
		check(world.get_node_or_null("Vegetation")!=null,"Controlled vegetation retained")
	print("R54 STANDALONE "+mode+": %d errors"%errors)
	quit(1 if errors else 0)
