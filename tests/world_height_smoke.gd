extends SceneTree
# Real Studio GLBs, source metadata, physical raycasts and portable geometry.
var checks:=0
var errors:=0
var app:Node
var expected_bounds:=AABB()
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func xz(v:Vector3)->Vector2: return Vector2(v.x,v.z)
func terrain_bounds(world:Node)->AABB:
	var box:=AABB()
	var first:=true
	for chunk in world.get_node("Terrain").get_children():
		var m:MeshInstance3D=chunk.get_node("Mesh")
		var next:=m.transform*m.mesh.get_aabb()
		box=next if first else box.merge(next)
		first=false
	return box
func bounds_match(a:AABB,b:AABB)->bool:
	return a.position.distance_to(b.position)<.001 and a.size.distance_to(b.size)<.001
func scaled_height(y:float,base:float,factor:float)->float:
	return base+(y-base)*factor
func sample_heights()->Array:
	var result:=[]
	for uv in [Vector2(.16,.3),Vector2(.27,.65),Vector2(.5,.5),Vector2(.77,.24),Vector2(.9,.9)]:
		result.append(app.glb_builder.height_at(uv.x,uv.y))
	return result
func heights_match(original:Array,now:Array,base:float,factor:float)->bool:
	for i in original.size():
		if not is_finite(original[i]) or not is_finite(now[i]) or absf(now[i]-scaled_height(original[i],base,factor))>.002: return false
	return true
func water_vertices(world:Node)->Dictionary:
	var result:={}
	for node in world.get_node("Water").get_children():
		var verts:PackedVector3Array=node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var transformed:=PackedVector3Array()
		for v in verts: transformed.append(node.transform*v)
		result[str(node.name)]=transformed
	return result
func water_matches(before:Dictionary,after:Dictionary,transform:Transform3D)->bool:
	if before.size()!=after.size():return false
	for key in before:
		if not after.has(key) or before[key].size()!=after[key].size(): return false
		for i in before[key].size():
			if (transform*before[key][i]).distance_to(after[key][i])>.005: return false
	return true
func sample(settings:Dictionary,_view:int,_repeat:bool)->Dictionary:
	for child in app.get_children():
		if child is Node3D and child.has_node("Terrain") and not bounds_match(terrain_bounds(child),expected_bounds): return {}
	var ms:=6.0 if settings.mode=="instanced" else 10.0
	return {"median":ms*.9,"p90":ms}
func apply(x:Variant=null,y:Variant=null)->bool:
	return await app.apply_asset_choices(app.anchor_choices,app.forest_profile,null,null,null,"",x,y)
func await_editor()->bool:
	for frame in range(150):
		if not app.busy and app.asset_panel==null: return true
		if not app.busy and is_instance_valid(app.asset_panel) and frame>3:
			print("Editor feedback: ",app.asset_panel.message.text)
			return false
		await physics_frame
	return false
func check_reset_floor(world:Node)->void:
	var player=world.get_node("Player")
	var home:Transform3D=player.home
	var saved:Vector3=player.global_position
	var floor_y:float=terrain_bounds(world).position.y
	player.enabled=true
	player.home.origin.y=saved.y+500.0
	player.move_player(.016,Vector3.ZERO,false,false)
	check(player.global_position.distance_to(saved)<2.0 and is_equal_approx(player.terrain_reset_floor,floor_y-50.0),"deep valley below distant spawn is playable")
	player.global_position=Vector3(saved.x,floor_y-100.0,saved.z)
	player.move_player(.016,Vector3.ZERO,false,false)
	check(player.global_position.is_equal_approx(player.home.origin),"fall below real world still resets")
	player.home=home
	player.global_position=saved
	player.velocity=Vector3.ZERO

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world:Node3D=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var b:=terrain_bounds(world)
		check(xz(b.size).is_equal_approx(Vector2(240,240)) and world.get_node("Terrain").get_child_count()==64,"portable footprint and chunks")
		var matched:=true
		for chunk in world.get_node("Terrain").get_children():
			var m:MeshInstance3D=chunk.get_node("Mesh")
			var c:CollisionShape3D=chunk.get_node("Ground/Collision")
			var faces:=m.mesh.get_faces()
			var collision:PackedVector3Array=c.shape.get_faces()
			if faces.size()!=collision.size():
				matched=false
				break
			for i in faces.size():
				if (m.global_transform*faces[i]).distance_to(c.global_transform*collision[i])>.001:
					matched=false
					break
			if not matched: break
		check(matched,"portable exact physical height-stretched collision")
		var p:=Vector3(90,b.end.y+2,90)
		var hit:=world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p,Vector3(p.x,b.position.y-2,p.z),8))
		check(not hit.is_empty() and world.has_node("Player/Eyes"),"portable real raycast and player")
		check(world.has_node("Water/River_01") and world.has_node("Water/WaterBody_01"),"portable adjusted river and lake")
		check_reset_floor(world)
		print("R42 STANDALONE: ",errors," errors / ",checks," checks"); quit(errors);return
	if args.size()!=3: quit(1);return
	var scale=load("res://scripts/world_scale.gd")
	check(scale.validated_height(NAN)==1.0 and scale.validated_height("2")==1.0 and scale.validated_height(0)==1.0 and scale.validated_height(11)==1.0,"strict height validation")
	check(scale.fits_height(500,2.0) and not scale.fits_height(500,2.1) and scale.max_height_factor(500)==2.0,"physical relief bound")
	var meta:={"water_level":-4.0,"water_bodies":[{"level":-3.0,"rects":[[0,0,1,1]]}],"rivers":[{"width":2.0,"shoulder":1.0,"depth":.5,"points":[[0,0],[1,1]]}]}
	var original_meta:Dictionary=meta.duplicate(true)
	var staged:Dictionary=meta.duplicate(false)
	scale.apply_metadata(staged,1.0,2.0,-10.0)
	check(staged.water_level==2.0 and staged.water_bodies[0].level==4.0 and staged.rivers[0].depth==1.0 and staged.rivers[0].width==2.0 and meta==original_meta,"global water, lake and river affine transform without source mutation")
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://r42-test-"+str(Time.get_ticks_usec())+".cfg"
	var input:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(input),"import real Studio terrain")
	if app.current_world==null: quit(1);return
	var source:Dictionary=app.source_world
	var original_bounds:=terrain_bounds(app.current_world)
	var base:=original_bounds.position.y
	var h:=sample_heights()
	var water:=water_vertices(app.current_world)
	var river_depth:=float(source.rivers[0].depth)
	var lake_level:=float(source.water_bodies[0].level)
	var player_shape:CapsuleShape3D=app.current_world.get_node("Player/Capsule").shape
	var original_size:=Vector2(original_bounds.size.x,original_bounds.size.z)
	var world_key:String=app.world_key
	check(app.world_height_scale==1.0 and app.asset_choices.read_height_scale(world_key)==1.0 and original_bounds.size.y>0.0,"old/missing setting defaults to 100%")
	app.map_size_button.pressed.emit()
	var editor=app.asset_panel
	await process_frame
	await process_frame
	check(editor.size_panel.height_input.editable and editor.size_panel.height_input.value==100.0 and editor.dock.get_global_rect().encloses(editor.size_panel.height_input.get_global_rect()) and editor.footer.get_global_rect().encloses(editor.size_panel.reset_button.get_global_rect()),"height input fits inspector and reset fits footer")
	editor.size_panel.size_input.value=240.0
	editor.size_panel.height_input.value=200.0
	check(is_equal_approx(editor.size_panel.scale_factor,2.0) and editor.size_panel.height_factor==2.0 and editor.size_panel.relief_label.text==("Relief after Apply   %.2f m"%(2.0*editor.size_panel.original_relief)),"independent controls and updated relief")
	editor.apply_button.pressed.emit()
	check(await await_editor(),"actual apply signal carries both dimensions")
	if is_instance_valid(app.asset_panel): quit(1);return
	var t:=Transform3D(Basis.from_scale(Vector3(2,2,2)),Vector3(0,-base,0))
	expected_bounds=t*original_bounds
	var resized:=terrain_bounds(app.current_world)
	check(bounds_match(resized,expected_bounds) and app.world_scale==2.0 and app.world_height_scale==2.0,"combined dimensions, lowest elevation unchanged")
	check(heights_match(h,sample_heights(),base,2.0),"physics ray height equals affine transform")
	check(water_matches(water,water_vertices(app.current_world),t),"rendered river and lake match transformed original surfaces")
	check(is_equal_approx(app.glb_builder.spec.rivers[0].depth,river_depth*2) and is_equal_approx(app.glb_builder.spec.water_bodies[0].level,scaled_height(lake_level,base,2.0)),"internal water elevations correct")
	check(source.rivers[0].depth==river_depth and source.water_bodies[0].level==lake_level,"immutable Studio metadata")
	var new_shape:CapsuleShape3D=app.current_world.get_node("Player/Capsule").shape
	check(new_shape.height==player_shape.height and new_shape.radius==player_shape.radius,"player dimensions unscaled")
	check(app.current_world.get_node("Buildings").get_child_count()==1 and app.current_world.get_node("Bridges").get_child_count()==1 and app.current_world.get_node("Vegetation").get_meta("tree_count",0)>0,"authored buildings bridges and regenerated vegetation retained")
	check(app.asset_choices.read_scale(world_key)==2.0 and app.asset_choices.read_height_scale(world_key)==2.0,"save both independent factors")
	check_reset_floor(app.current_world)
	check(await app.optimize_world(sample) and bounds_match(terrain_bounds(app.current_world),expected_bounds) and app.world_height_scale==2.0,"optimizer trials preserve both factors")
	check(app.save_project(args[2]),"independent project export")
	check(await app.import_studio_world(input) and bounds_match(terrain_bounds(app.current_world),expected_bounds) and app.world_height_scale==2.0,"reimport applies factors once")
	app.map_size_button.pressed.emit()
	editor=app.asset_panel
	check(editor.size_panel.scale_factor==2.0 and editor.size_panel.height_factor==2.0 and editor.size_panel.height_input.value==200.0,"reopened height draft preserves saved setting")
	editor.size_panel.reset_button.pressed.emit()
	check(editor.size_panel.scale_factor==1.0 and editor.size_panel.height_factor==1.0 and editor.size_panel.height_input.value==100.0,"reset both dimensions")
	editor.apply_button.pressed.emit()
	check(await await_editor() and bounds_match(terrain_bounds(app.current_world),original_bounds),"actual reset restores original terrain")
	var old:Node=app.current_world
	var old_builder:RefCounted=app.glb_builder
	check(not await apply(null,11.0) and app.current_world==old and app.glb_builder==old_builder and app.world_height_scale==1.0,"invalid height rejected transactionally")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])),"another map imports")
	check(app.world_scale==1.0 and app.world_height_scale==1.0,"height preference isolated per world")
	old=app.current_world
	var a:Node3D=old.get_node("Assets").get_child(0)
	var pos:=a.position
	var basis:=a.basis
	var anchor_base:=terrain_bounds(old).position.y
	var anchor_bounds:=terrain_bounds(old)
	check(await apply(null,1.5),"height-only resize")
	a=app.current_world.get_node("Assets").get_child(0)
	check(xz(a.position).is_equal_approx(xz(pos)) and absf(a.position.y-scaled_height(pos.y,anchor_base,1.5))<.002 and a.basis.is_equal_approx(basis),"asset follows real elevation without scaling model")
	check(xz(terrain_bounds(app.current_world).size).is_equal_approx(xz(anchor_bounds.size)) and absf(terrain_bounds(app.current_world).size.y-anchor_bounds.size.y*1.5)<.001,"height change leaves footprint unchanged")
	check(await apply(null,.5) and absf(terrain_bounds(app.current_world).size.y-anchor_bounds.size.y*.5)<.001,"flattening relative to original, no cumulative stretch")
	app.map_size_button.pressed.emit()
	editor=app.asset_panel
	editor.size_panel.height_input.value=300.0
	var unchanged:Node=app.current_world
	app.close_asset_panel()
	check(app.current_world==unchanged and app.world_height_scale==.5,"cancel discards height draft")
	var fixture_dir:=args[0].get_base_dir()
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixture_dir.path_join("studio-water.zip"))),"global-water Studio fixture")
	var global_before:=water_vertices(app.current_world)
	var global_base:=terrain_bounds(app.current_world).position.y
	var global_level:float=app.source_world.water_level
	check(await apply(2.0,2.0),"stretch global-water world")
	var global_t:=Transform3D(Basis.from_scale(Vector3(2,2,2)),Vector3(0,-global_base,0))
	check(water_matches(global_before,water_vertices(app.current_world),global_t) and is_equal_approx(app.glb_builder.spec.water_level,scaled_height(global_level,global_base,2.0)) and app.source_world.water_level==global_level,"actual global water plane and river follow height")
	# Place a legal 3 m building on the actual R39 diagonal slope. At 2x
	# horizontal stretch the 5x5 footprint satisfies the 1 m pad limit.
	# Doubling relief would make that same pad invalid; preserve the world.
	var slope:Dictionary=app.importer.read_bytes(FileAccess.get_file_as_bytes(fixture_dir.path_join("studio-grounding-slope.zip")),"slope.zip")
	slope.erase("vegetation_zones")
	slope.name="R42 rollback slope"
	slope.buildings=[{"center":[.5,.5],"width":3.0,"depth":3.0}]
	check(await app.accept_world(slope) and await apply(2.0,1.0) and app.current_world.get_node("Buildings").get_child_count()==1,"slope pad legal after horizontal stretch")
	old=app.current_world
	old_builder=app.glb_builder
	check(not await apply(null,2.0) and app.current_world==old and app.glb_builder==old_builder and app.world_height_scale==1.0 and app.current_world.get_node("Buildings").get_child_count()==1 and app.status.text.contains("Building"),"height-induced invalid pad rolls back without removal")
	print("R42 WORLD HEIGHT: ",errors," errors / ",checks," checks")
	DirAccess.remove_absolute(app.asset_choices.path)
	quit(errors)
