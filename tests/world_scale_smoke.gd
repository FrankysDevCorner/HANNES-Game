extends SceneTree
var checks:=0
var errors:=0
var app:Node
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
func sample_heights()->Array:
	var result:=[]
	for uv in [Vector2(.16,.3),Vector2(.27,.65),Vector2(.5,.5),Vector2(.77,.24),Vector2(.9,.9)]:
		result.append(app.glb_builder.height_at(uv.x,uv.y))
	return result
func sample(settings:Dictionary,_view:int,_repeat:bool)->Dictionary:
	# Injected timings only; the candidate's geometry must still be correct.
	var ms:=6.0 if settings.mode=="instanced" else 10.0
	for child in app.get_children():
		if child is Node3D and child.has_node("Terrain"):
			if not xz(terrain_bounds(child).size).is_equal_approx(Vector2(240,240)):
				return {}
	return {"median":ms*.9,"p90":ms}

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var world:Node3D=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var b:=terrain_bounds(world)
		check(xz(b.size).is_equal_approx(Vector2(240,240)),"export footprint")
		var p:=Vector3(90,b.end.y+2,90)
		var hit:=world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p,Vector3(p.x,b.position.y-2,p.z),8))
		check(not hit.is_empty(),"export real stretched collider")
		check(world.has_node("Player/Eyes") and world.get_node("Terrain").get_child_count()==64,"independent play-ready chunks")
		print("R41 STANDALONE: ",errors," errors / ",checks," checks"); quit(errors);return
	if args.size()!=3: quit(1);return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://r41-test-"+str(Time.get_ticks_usec())+".cfg"
	var input:=FileAccess.get_file_as_bytes(args[0])
	check(await app.import_studio_world(input),"import actual Studio controlled vegetation")
	if app.current_world==null:quit(1);return
	var old:Node=app.current_world
	var source:Dictionary=app.source_world
	var original:Vector2=app.glb_builder.original_size
	var base:=terrain_bounds(old)
	var count:int=old.get_node("Terrain").get_child_count()
	var original_mesh:Mesh=old.get_node("Terrain").get_child(0).get_node("Mesh").mesh
	var h:=sample_heights()
	var bridge:Node3D=old.get_node("Bridges").get_child(0)
	var building:Node3D=old.get_node("Buildings").get_child(0)
	var bridge_center:=xz(bridge.position)
	var building_center:=xz(building.position)
	var water_count:int=old.get_node("Water").get_child_count()
	var river_width:=float(source.rivers[0].width)
	var road_width:=float(source.vegetation_zones.roads[0].width)
	var rendering:Dictionary=app.render_settings.duplicate(true)
	var key:String=app.world_key
	check(original.is_equal_approx(Vector2(120,120)) and app.world_scale==1.0,"initial map size")
	app.map_size_button.pressed.emit()
	var editor=app.asset_panel
	check(editor.size_panel.visible and not editor.vegetation_panel.visible and not editor.anchor_layout.visible,"beginner map size tab")
	editor.size_panel.size_input.value=240.0
	check(is_equal_approx(editor.size_panel.scale_factor,2.0) and editor.size_panel.result_label.text.contains("240.00"),"size input in metres")
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,app.vegetation_mix,app.render_settings,app.pack_id,editor.size_panel.scale_factor),"apply stretch")
	var resized:Node=app.current_world
	var b:=terrain_bounds(resized)
	check(xz(b.size).is_equal_approx(original*2) and is_equal_approx(base.size.y,b.size.y),"horizontal only")
	check(resized.get_node("Terrain").get_child_count()==count,"same chunks")
	var mesh:Mesh=resized.get_node("Terrain").get_child(0).get_node("Mesh").mesh
	check(mesh.surface_get_arrays(0)==original_mesh.surface_get_arrays(0),"same mesh vertices UV and indices")
	var heights:=sample_heights()
	var same:=true
	for i in heights.size():
		if not is_equal_approx(float(heights[i]),float(h[i])): same=false
	check(same,"physics matches original heights at normalized positions")
	check(resized.get_node("Buildings").get_child_count()==1 and xz(resized.get_node("Buildings").get_child(0).position).is_equal_approx(building_center*2),"building anchor follows map")
	check(resized.get_node("Bridges").get_child_count()==1 and xz(resized.get_node("Bridges").get_child(0).position).is_equal_approx(bridge_center*2),"bridge anchors follow map")
	check(resized.get_node("Water").get_child_count()==water_count,"all water surfaces retained")
	check(is_equal_approx(app.glb_builder.spec.rivers[0].width,river_width*2) and is_equal_approx(app.glb_builder.spec.vegetation_zones.roads[0].width,road_width*2),"road and river widths follow terrain")
	check(source.rivers[0].width==river_width and source.vegetation_zones.roads[0].width==road_width,"source metadata unchanged")
	check(resized.get_node("Vegetation").get_meta("tree_count",0)>0 and app.render_settings==rendering,"vegetation rebuilt, renderer unchanged")
	check(app.asset_choices.read_scale(key)==2.0,"scale saved per world")
	check(await app.optimize_world(sample),"scaled candidate optimized")
	check(app.world_scale==2.0 and xz(terrain_bounds(app.current_world).size).is_equal_approx(original*2) and app.render_settings.mode=="instanced","optimizer preserves scale and commits renderer")
	check(app.save_project(args[2]),"export scaled project")
	check(await app.import_studio_world(input) and app.world_scale==2.0 and xz(terrain_bounds(app.current_world).size).is_equal_approx(original*2),"reimport reuses factor once")
	app.map_size_button.pressed.emit()
	editor=app.asset_panel
	var restored_draft:bool=editor.size_panel.scale_factor==2.0 and is_equal_approx(editor.size_panel.size_input.value,240.0)
	editor.size_panel.reset_button.pressed.emit()
	check(restored_draft and editor.size_panel.scale_factor==1.0,"reopened draft preserves saved scale; reset UI")
	editor.apply_button.pressed.emit()
	for frame in range(120):
		if not app.busy and app.asset_panel==null: break
		await process_frame
	check(not app.busy and app.asset_panel==null,"reset applies via actual Apply & Close button")
	check(xz(terrain_bounds(app.current_world).size).is_equal_approx(original) and app.asset_choices.read_scale(key)==1.0,"original exactly restored")
	var before:Node=app.current_world
	var builder:RefCounted=app.glb_builder
	check(not await app.apply_asset_choices({},app.forest_profile,null,null,null,"",10.0) and app.current_world==before and app.glb_builder==builder,"oversized rejected with old world intact")
	check(not await app.apply_asset_choices({},app.forest_profile,null,null,null,"",8.0) and app.current_world==before and app.glb_builder==builder and app.world_scale==1.0,"overlong bridge rejected transactionally")
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[1])),"another map imports")
	check(app.world_scale==1.0,"different world independent")
	old=app.current_world
	var a:Node3D=old.get_node("Assets").get_child(0)
	var asset_center:=xz(a.position)
	var asset_basis:=a.basis
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,null,null,null,"",1.5),"stretch neutral anchors")
	a=app.current_world.get_node("Assets").get_child(0)
	check(xz(a.position).is_equal_approx(asset_center*1.5) and a.basis.is_equal_approx(asset_basis),"asset anchor follows map without scaling model")
	print("R41 WORLD SIZE: ",errors," errors / ",checks," checks")
	DirAccess.remove_absolute(app.asset_choices.path)
	quit(errors)
