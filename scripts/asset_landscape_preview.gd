extends "res://scripts/world_builder.gd"
## A temporary, collision-free layer. Query the existing terrain instead of
## importing another copy of its GLB, physics mesh, lighting and textures.
const Design=preload("res://scripts/world_design.gd")
signal complete
signal progress(family:String,percent:int)
var last_step:=""
var terrain:RefCounted
var scale_factor:=1.0
var terrain_rects:Array[Rect2]=[]
var tree:SceneTree
var cancelled:=false
var hidden:Array[Node3D]=[]
var original:Node3D

func height_at(u:float,v:float)->float:
	return terrain.height_at(u,v)

func start_preview(parent:Node3D,ground:RefCounted,prepared:Dictionary)->void:
	terrain=ground
	original=terrain.world
	tree=parent.get_tree()
	scale_factor=terrain.scale_factor
	terrain_rects=terrain.terrain_rects
	# Keep the scaled rivers, masks, pad dimensions and water levels.
	spec=terrain.spec.duplicate(false)
	for key in ["game_vegetation_template","game_vegetation_mix","game_vegetation_pools","game_design","game_render_settings","assets"]:
		spec.erase(key)
		if prepared.has(key): spec[key]=prepared[key]
	world=Node3D.new()
	world.name="LandscapePreview"
	Design.apply(world,spec.game_design)
	if original.get_meta("world_design","")!=spec.game_design:
		for section in ["Buildings","Bridges"]:
			var records:Array=spec.buildings if section=="Buildings" else spec.bridges
			var layer:=group(world,section)
			for i in records.size():
				if records[i].has("model"): continue
				var label:=("Building_%02d" if section=="Buildings" else "Bridge_%02d")%(i+1)
				var placed:=original.get_node_or_null(section+"/"+label) as Node3D
				if placed==null or not placed.visible: continue
				if section=="Buildings": building(layer,records[i],i+1)
				else: bridge(layer,records[i],i+1)
				if layer.has_node(label): hidden.append(placed)
		# Building and bridge providers also generate physics for gameplay.
		for body in world.find_children("*","CollisionObject3D",true,false): body.free()
	var plants:=original.get_node_or_null("Vegetation") as Node3D
	if plants!=null and plants.visible:
		var spawn:Vector3=original.get_node("Player").home.origin-Vector3.UP*1.1
		await VegetationAsset.populate(self,group(world,"Vegetation"),spec,spawn,self)
		if cancelled: return
		hidden.append(plants)
	if not is_instance_valid(parent) or not is_instance_valid(original) or not original.is_inside_tree():
		discard()
		return
	parent.add_child(world)
	for node in hidden: node.hide()
	complete.emit()

func report(family:String,visit:int,total:int)->void:
	var percent:=floori(100.0*visit/maxi(1,total))
	var step:=family+str(percent)
	if step!=last_step:
		last_step=step
		progress.emit(family,percent)

func discard()->void:
	cancelled=true
	if is_instance_valid(world):
		if world.is_inside_tree():
			for node in hidden:
				if is_instance_valid(node): node.show()
		world.free()
	hidden.clear()
