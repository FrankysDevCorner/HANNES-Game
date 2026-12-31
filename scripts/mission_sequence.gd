extends RefCounted
## Portable runtime. All target indices are resolved by the mission planner.
## Progress belongs to this playthrough, never to the saved objectives.
var steps:Array
var cursor:=0
var remaining:=0.0
var current:Dictionary={}
var ring:MeshInstance3D
var positions:PackedVector3Array
var guidance:=true
var target:=Vector3.ZERO
var kind:=""
const REACH:=1.6
const HOLD:=3.0

func setup(parent:Node3D,data:Dictionary,guide:=true)->void:
	steps=data.objectives
	positions=data.positions
	guidance=guide
	ring=MeshInstance3D.new()
	ring.name="ActiveObjective"
	var mesh:=TorusMesh.new()
	mesh.inner_radius=.86
	mesh.outer_radius=1.0
	mesh.ring_segments=32
	mesh.rings=10
	ring.mesh=mesh
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("#ffce69")
	ring.material_override=mat
	parent.add_child(ring)

func restart()->void:
	cursor=0
	select_step()

func select_step()->void:
	ring.hide()
	current={}
	kind=""
	remaining=0.0
	if done(): return
	current=steps[cursor]
	kind=current.kind
	remaining=current.seconds
	if current.index>=0:
		target=positions[current.index]
		ring.position=target+Vector3.UP*.11
		if kind=="hold":
			ring.scale=Vector3(HOLD,.45,HOLD)
		else: ring.scale=Vector3(1,.55,1)
		ring.visible=kind in ["reach","hold","record","collect","fire"]

func done()->bool:
	return cursor>=steps.size()

func advance()->void:
	if done(): return
	cursor+=1
	select_step()

func tick(foot:Vector3,delta:float)->bool:
	if kind=="reach": return foot.distance_to(target)<=REACH
	if kind=="hold" and foot.distance_to(target)<=HOLD:
		remaining=maxf(0,remaining-delta)
		return remaining<=.00001
	return false

func prefix()->String:
	return "%02d / %02d   "%[cursor+1,steps.size()]

func heading()->String:
	if done(): return "MISSION COMPLETE"
	return prefix()+("Hold at %s  ·  %d s"%[current.label.to_lower(),ceili(remaining)] if kind=="hold" else current.name)

func guide_to(player:Node3D,at:Vector3)->String:
	var d:=at-(player.global_position-Vector3.UP)
	var local:=player.global_basis.inverse()*Vector3(d.x,0,d.z).normalized()
	var bearing:="Ahead" if local.z<-.65 else ("Behind" if local.z>.65 else ("Right" if local.x>0 else "Left"))
	return "%s  ·  %d m"%[bearing,roundi(d.length())]

func hint(player:Node3D)->String:
	if done() or current.index<0: return ""
	if kind=="hold":
		if (player.global_position-Vector3.UP).distance_to(target)<=HOLD: return "Stay within 3 m"
		return "Timer paused  ·  Return within 3 m"+("  ·  "+guide_to(player,target) if guidance else "")
	return guide_to(player,target) if guidance else "Use the map to find your target"
