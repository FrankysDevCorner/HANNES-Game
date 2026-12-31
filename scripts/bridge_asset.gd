extends RefCounted
## Default static bridge provider. All styles share one continuous collision deck.
## A later asset catalog can replace these providers without changing placement.

static func style_for(horizontal_span: float) -> String:
	if horizontal_span <= 16.0:
		return "timber"
	if horizontal_span <= 40.0:
		return "concrete"
	return "steel"

static func populate(builder: RefCounted, g: Node3D, width: float, length: float, style: String) -> void:
	g.set_meta("bridge_type",style)
	match style:
		"timber":
			timber(builder,g,width,length)
		"concrete":
			concrete(builder,g,width,length)
		_:
			steel(builder,g,width,length)
	preload("res://scripts/world_design.gd").bridge(builder,g,width,length,style)

static func timber(builder: RefCounted, g: Node3D, width: float, length: float) -> void:
	var wood: Material = builder.material(builder.world.get_meta("design_colors")[0])
	var rail: Material = builder.material(builder.world.get_meta("design_colors")[1])
	builder.box(g,"Deck",Vector3(width,.24,length),Vector3(0,-.12,0),wood)
	for s in [-1,1]:
		var x := float(s)*(width*.5-.09)
		builder.box(g,"Rail",Vector3(.13,.17,length),Vector3(x,.95,0),rail)
		var posts := maxi(2,ceili(length/3))
		for j in posts+1:
			builder.box(g,"Post",Vector3(.13,1.0,.13),Vector3(x,.5,(j/float(posts)-.5)*(length-.2)),rail)
		builder.box(g,"UnderBeam",Vector3(.18,.28,length),Vector3(x,-.38,0),rail)

static func concrete(builder: RefCounted, g: Node3D, width: float, length: float) -> void:
	var slab: Material = builder.material(builder.world.get_meta("design_colors")[4])
	var parapet: Material = builder.material(builder.world.get_meta("design_colors")[0])
	var cap: Material = builder.material(builder.world.get_meta("design_colors")[1])
	builder.box(g,"Deck",Vector3(width,.40,length),Vector3(0,-.20,0),slab)
	for s in [-1,1]:
		var x := float(s)*(width*.5-.12)
		builder.box(g,"Parapet",Vector3(.24,.90,length),Vector3(x,.45,0),parapet)
		builder.box(g,"ParapetCap",Vector3(.26,.08,length),Vector3(x,.94,0),cap)
		builder.box(g,"Girder",Vector3(.26,.38,length),Vector3(x,-.59,0),slab)

static func steel(builder: RefCounted, g: Node3D, width: float, length: float) -> void:
	var deck: Material = builder.material(builder.world.get_meta("design_colors")[4])
	var frame: Material = builder.material(builder.world.get_meta("design_colors")[2])
	var rail: Material = builder.material(builder.world.get_meta("design_colors")[1])
	builder.box(g,"Deck",Vector3(width,.30,length),Vector3(0,-.15,0),deck)
	var panels := maxi(2,ceili(length/5.0))
	for s in [-1,1]:
		var x := float(s)*(width*.5-.10)
		builder.box(g,"GuardRail",Vector3(.14,.16,length),Vector3(x,.95,0),rail)
		builder.box(g,"TopChord",Vector3(.18,.18,length),Vector3(x,1.65,0),frame)
		builder.box(g,"BottomChord",Vector3(.24,.36,length),Vector3(x,-.39,0),frame)
		for j in panels+1:
			var z := (j/float(panels)-.5)*(length-.22)
			builder.box(g,"TrussPost",Vector3(.16,1.65,.16),Vector3(x,.825,z),frame)
		for j in panels:
			var z0 := (j/float(panels)-.5)*(length-.22)
			var z1 := ((j+1)/float(panels)-.5)*(length-.22)
			var y0 := .14 if j%2==0 else 1.65
			var y1 := 1.65 if j%2==0 else .14
			var a := Vector3(x,y0,z0)
			var b := Vector3(x,y1,z1)
			# Visual lattice only: continuous solid rails and posts protect the walkway.
			var brace: MeshInstance3D = builder.box(g,"TrussBrace",Vector3(.12,.12,(b-a).length()),(a+b)*.5,frame,false)
			brace.basis = Basis.looking_at(b-a,Vector3.UP)
