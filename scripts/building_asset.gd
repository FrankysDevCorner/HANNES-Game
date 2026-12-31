extends RefCounted
## Default procedural building provider. Placement/terrain analysis stays in WorldBuilder.
## A future provider can populate the same local pad frame with a user asset.

static func populate(builder: RefCounted, g: Node3D, w: float, d: float, rise: float) -> void:
	var paint:PackedColorArray=builder.world.get_meta("design_colors")
	var concrete: Material = builder.material(paint[4].darkened(.23))
	var siding: Material = builder.material(paint[0])
	var roof: Material = builder.material(paint[2])
	var glass: StandardMaterial3D = builder.material(paint[5])
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = .36
	# Keep the entire building and threshold ramp inside the authored pad.
	var front := d*.5-.70
	var back := -d*.5+.10
	var length := front-back
	var mid := (front+back)*.5
	var floor_y := .12
	var wall_h := 2.8
	var wall_t := .16
	var head := 2.06
	var opening := 1.0 if w < 3.3 else 1.08
	var wing := (w-opening)*.5
	builder.box(g,"Foundation",Vector3(w,rise+.30,length),Vector3(0,floor_y-(rise+.30)*.5,mid),concrete)
	# Entry ramp replaces the formerly vertical foundation step.
	var ramp_len := .65
	var drop := rise+floor_y+.03
	var slope := atan2(drop,ramp_len)
	var ramp_center := Vector3(0,floor_y-drop*.5,front+ramp_len*.5)-Vector3(0,cos(slope),sin(slope))*.06
	var ramp: MeshInstance3D = builder.box(g,"EntryRamp",Vector3(opening+.28,.12,sqrt(ramp_len*ramp_len+drop*drop)),ramp_center,concrete)
	ramp.rotation.x = slope
	var wall_y := floor_y+wall_h*.5
	for sign_value in [-1,1]:
		var s := float(sign_value)
		builder.box(g,"FrontWall",Vector3(wing,wall_h,wall_t),Vector3(s*(opening*.5+wing*.5),wall_y,front-wall_t*.5),siding)
		builder.box(g,"SideWall",Vector3(wall_t,wall_h,length-2*wall_t),Vector3(s*(w*.5-wall_t*.5),wall_y,mid),siding)
	builder.box(g,"Lintel",Vector3(opening,wall_h-head,wall_t),Vector3(0,floor_y+head+(wall_h-head)*.5,front-wall_t*.5),siding)
	# Rear window is a true opening, glazed with a separate collider.
	var window_w := minf(1.2,w*.4)
	var flank := (w-window_w)*.5
	var sill := .95
	var window_h := .9
	for sign_value in [-1,1]:
		var s := float(sign_value)
		builder.box(g,"RearWall",Vector3(flank,wall_h,wall_t),Vector3(s*(window_w*.5+flank*.5),wall_y,back+wall_t*.5),siding)
	builder.box(g,"WindowSill",Vector3(window_w,sill,wall_t),Vector3(0,floor_y+sill*.5,back+wall_t*.5),siding)
	builder.box(g,"WindowHeader",Vector3(window_w,wall_h-sill-window_h,wall_t),Vector3(0,floor_y+sill+window_h+(wall_h-sill-window_h)*.5,back+wall_t*.5),siding)
	builder.box(g,"WindowGlass",Vector3(window_w,window_h,.06),Vector3(0,floor_y+sill+window_h*.5,back+wall_t*.5),glass)
	builder.box(g,"Roof",Vector3(w+.20,.24,length+.20),Vector3(0,floor_y+wall_h+.12,mid),roof)
	# The entrance stays open; only static meshes and collision shapes.
	# Optional simple furnishings, with plenty of space left for traversal.
	if w >= 5 and d >= 5:
		builder.box(g,"Bench",Vector3(.42,.48,1.4),Vector3(-w*.5+.44,floor_y+.24,mid),concrete)
	preload("res://scripts/world_design.gd").house(builder,g,w,length,front,opening,window_w,roof)
