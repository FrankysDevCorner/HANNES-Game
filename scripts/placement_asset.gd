extends RefCounted
## Original primitive-based assets, baked into the played/exported scene.
## Stable catalog IDs, never paths or imported scripts.
const CustomModel = preload("res://scripts/custom_model.gd")
const GameAssets = preload("res://scripts/game_asset_library.gd")
const MAX_ASSETS := 256
const DEFAULT_ANCHOR_ASSET := "crate" # Game-owned default until the selection UI lands.
const FOOTPRINTS := {"crate":Vector2(1.0,1.0),"rock":Vector2(1.6,1.4),"pine":Vector2(2.6,2.6),"vehicle":Vector2(2.1,4.4)}

static func valid_id(id: Variant) -> bool:
	return id is String and FOOTPRINTS.has(id)

static func half_size(asset: Dictionary) -> Vector2:
	var footprint: Vector2 = asset.get("footprint",FOOTPRINTS.get(asset.id,Vector2.ONE))
	return footprint*float(asset.scale)*.5

static func blocks(asset: Dictionary, center: Vector2, position: Vector2, margin: float) -> bool:
	var local := (position-center).rotated(deg_to_rad(float(asset.rotation)))
	var half := half_size(asset)+Vector2.ONE*margin
	return absf(local.x)<half.x and absf(local.y)<half.y

static func mesh_node(builder: RefCounted, parent: Node3D, label: String, mesh: PrimitiveMesh, pos: Vector3, color: Color) -> MeshInstance3D:
	mesh.material=builder.material(color)
	var instance := MeshInstance3D.new()
	instance.mesh=mesh
	instance.position=pos
	builder.attach(parent,instance,label)
	return instance

static func box(builder: RefCounted,parent: Node3D,label: String,size: Vector3,pos: Vector3,color: Color,s: float) -> void:
	builder.box(parent,label,size*s,pos*s,builder.material(color),false)

static func cylinder(builder: RefCounted,parent: Node3D,label: String,base: float,tip: float,height: float,pos: Vector3,color: Color,s: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius=tip*s
	mesh.bottom_radius=base*s
	mesh.height=height*s
	mesh.radial_segments=9
	mesh.rings=1
	return mesh_node(builder,parent,label,mesh,pos*s,color)

static func collider(builder: RefCounted,parent: Node3D,shape: Shape3D,pos: Vector3) -> void:
	var body := StaticBody3D.new()
	builder.attach(parent,body,"Body")
	var collision := CollisionShape3D.new()
	collision.shape=shape
	collision.position=pos
	builder.attach(body,collision,"Collision")

static func box_collision(builder: RefCounted,parent: Node3D,size: Vector3,pos: Vector3,s: float) -> void:
	var shape := BoxShape3D.new()
	shape.size=size*s
	collider(builder,parent,shape,pos*s)

static func crate_visual(builder: RefCounted,node: Node3D,s: float) -> void:
	box(builder,node,"Wood",Vector3(1,.95,1),Vector3(0,.475,0),Color("#997147"),s)
	for x in [-.42,.42]:
		for z in [-.42,.42]:
			box(builder,node,"Corner",Vector3(.14,1.0,.14),Vector3(x,.5,z),Color("#62482f"),s)
	for z in [-.405,.405]:
		box(builder,node,"Top rail",Vector3(1,.1,.18),Vector3(0,.98,z),Color("#bd9262"),s)

static func populate(builder: RefCounted,parent: Node3D,assets: Array) -> void:
	for i in assets.size():
		var a: Dictionary = assets[i]
		var pos: Vector3 = builder.position_at(a.center)
		if not pos.is_finite():
			builder.warnings.append("Asset %d (%s) skipped: no ground at marker." % [i+1,a.id])
			continue
		var is_custom := CustomModel.valid_id(a.id)
		var label := str(a.get("model_name","Custom model")) if is_custom else str(a.id).capitalize()
		var node: Node3D = builder.group(parent,"%s_%03d" % [label.validate_node_name(),i+1])
		node.position=pos
		node.rotation_degrees.y=float(a.rotation)
		node.set_meta("asset_id",a.id)
		node.set_meta("asset_scale",a.scale)
		var s := float(a.scale)
		if a.get("neutral_anchor",false):
			node.set_meta("anchor_index",i)
		if a.has("game_asset"):
			GameAssets.populate(builder,node,a.game_asset,s)
			continue
		if is_custom:
			CustomModel.populate(builder,node,builder.spec.model_templates[a.id],s)
			continue
		match a.id:
			"crate":
				crate_visual(builder,node,s)
				box_collision(builder,node,Vector3(1,1.04,1),Vector3(0,.52,0),s)
			"rock":
				var mesh := SphereMesh.new()
				mesh.radius=.8*s
				mesh.height=1.15*s
				mesh.radial_segments=7
				mesh.rings=3
				var rock := mesh_node(builder,node,"Rock",mesh,Vector3(0,.45*s,0),Color("#777d7e"))
				rock.scale=Vector3(1,1,.875)
				# The convex hull matches the low-poly mesh; no scaled collision nodes.
				var points := PackedVector3Array()
				var arrays := mesh.get_mesh_arrays()
				for v in arrays[Mesh.ARRAY_VERTEX]:
					points.append(Vector3(v.x,v.y,v.z*.875))
				var hull := ConvexPolygonShape3D.new()
				hull.points=points
				collider(builder,node,hull,rock.position)
			"pine":
				cylinder(builder,node,"Trunk",.19,.13,2.9,Vector3(0,1.45,0),Color("#674f37"),s)
				cylinder(builder,node,"Lower crown",1.3,0,2.4,Vector3(0,2.45,0),Color("#365b3d"),s)
				cylinder(builder,node,"Upper crown",.94,0,2.0,Vector3(0,3.55,0),Color("#466c46"),s)
				var trunk := CylinderShape3D.new()
				trunk.radius=.19*s
				trunk.height=2.9*s
				collider(builder,node,trunk,Vector3(0,1.45,0)*s)
			"vehicle":
				box(builder,node,"Chassis",Vector3(1.9,.45,4.3),Vector3(0,.63,0),Color("#43564b"),s)
				box(builder,node,"Hood",Vector3(1.86,.42,1.2),Vector3(0,1.03,-1.47),Color("#718071"),s)
				box(builder,node,"Cab",Vector3(1.8,.85,1.8),Vector3(0,1.25,-.1),Color("#68796d"),s)
				box(builder,node,"Windshield",Vector3(1.62,.45,.055),Vector3(0,1.42,-1.01),Color("#344a55"),s)
				for x in [-.915,.915]:
					box(builder,node,"Side window",Vector3(.05,.4,1.4),Vector3(x,1.43,-.1),Color("#344a55"),s)
					for z in [-1.34,1.34]:
						var tyre := cylinder(builder,node,"Tyre",.42,.42,.3,Vector3(x,.42,z),Color("#292c2c"),s)
						tyre.rotation_degrees.z=90
				box(builder,node,"Rear bed",Vector3(1.85,.3,1.22),Vector3(0,.98,1.45),Color("#526358"),s)
				for x in [-.67,.67]:
					box(builder,node,"Headlamp",Vector3(.34,.18,.07),Vector3(x,.95,-2.14),Color("#d4d7b6"),s)
				box_collision(builder,node,Vector3(2.1,1.7,4.4),Vector3(0,.85,0),s)
