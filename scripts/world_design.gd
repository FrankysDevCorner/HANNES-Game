extends RefCounted
## Only the resolved palette goes into a playable world. No pack files are
## needed at runtime in the independent project.
# siding, frame, roof, accent, alloy, glass, equipment paint
const STYLES:={
	"ember-vale":["ba9163","523c34","345449","e8a53d","979991","95cbd5","d98a33"],
	"deadwood":["645149","312b30","393b41","bd6040","988d73","8ca599","855043"],
	"rust-county":["a64d30","373339","574a48","ffc048","aaa69d","92b5b6","c45f2d"],
	"sunny-shores":["fbdb94","12636a","1c9790","f56845","ffe9c3","81e7ed","2a9fa0"],
	"frost-relay":["cedfea","273854","436988","f28d45","9bb5cf","61ddfd","4681a5"],
	"signal-ridge":["4c4471","211f3c","393460","53e6dc","bdc9db","8ce4e6","8562c8"]
}

static func apply(world:Node3D,id:String)->void:
	var name:=id if STYLES.has(id) else "ember-vale"
	var palette:=PackedColorArray()
	for value in STYLES[name]: palette.append(Color(value))
	world.set_meta("world_design",name)
	world.set_meta("design_colors",palette)

# Group paint, fascia and hardware into one editable surface per structure.
# Collision stays on the main structure and the walkable roof panels.
class Trim:
	var surface:=SurfaceTool.new()
	var cube:=BoxMesh.new().get_faces()
	func _init()->void:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	func triangle(a:Vector3,b:Vector3,c:Vector3,col:Color)->void:
		var n:=(c-a).cross(b-a).normalized()
		for p in [a,b,c]:
			surface.set_normal(n)
			surface.set_color(col)
			surface.add_vertex(p)
	func box(size:Vector3,pos:Vector3,col:Color,angle:=0.0)->void:
		var tr:=Transform3D(Basis(Vector3.BACK,angle)*Basis.from_scale(size),pos)
		for i in range(0,cube.size(),3):
			triangle(tr*cube[i],tr*cube[i+1],tr*cube[i+2],col)
	func finish(builder:RefCounted,g:Node3D)->void:
		var visual:=MeshInstance3D.new()
		var paint:=StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo=true
		paint.vertex_color_is_srgb=true
		paint.roughness=.85
		paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		surface.set_material(paint)
		visual.mesh=surface.commit()
		builder.attach(g,visual,"DesignTrim")

static func house(builder:RefCounted,g:Node3D,w:float,length:float,front:float,opening:float,window:float,roof:Material)->void:
	var design:String=builder.world.get_meta("world_design")
	var p:PackedColorArray=builder.world.get_meta("design_colors")
	var mid:=front-length*.5
	var rear:=front-length
	var edge:=w*.5
	var t:=Trim.new()
	g.set_meta("world_design",design)
	for k in [-1,1]:
		var s:=float(k)
		t.box(Vector3(.11,2.18,.08),Vector3(s*(opening*.5+.065),1.21,front+.028),p[1])
		t.box(Vector3(.11,1.08,.12),Vector3(s*(window*.5+.06),1.52,rear),p[1])
		t.box(Vector3(.12,2.84,.12),Vector3(s*(edge-.02),1.52,front-.012),p[1])
		t.box(Vector3(.11,2.84,.13),Vector3(s*(edge-.02),1.52,rear+.012),p[1])
		t.box(Vector3(.08,.2,length),Vector3(s*edge,.29,mid),p[1])
		t.box(Vector3(.08,.12,length),Vector3(s*edge,2.71,mid),p[1])
		t.box(Vector3(window+.3,.1,.17),Vector3(0,1.52+s*.505,rear),p[1])
		var studs:=clampi(floori(length/2.2),1,14)
		for j in range(1,studs):
			t.box(Vector3(.083,2.4,.09),Vector3(s*edge,1.51,rear+j*length/studs),p[1])
		var x:=s*(edge+opening*.5)*.5
		var span:=minf(1.47,edge-opening*.5-.34)
		# Framed shutters flank the entrance without closing the opening.
		t.box(Vector3(span,.92,.07),Vector3(x,1.57,front+.018),p[1])
		for j in 5:
			t.box(Vector3(span-.09,.128,.071),Vector3(x,1.25+j*.16,front+.066),p[2] if j!=4 else p[3])
		if design=="deadwood":
			t.box(Vector3(span+.09,.12,.068),Vector3(x,1.55,front+.135),p[0],s*.34)
	t.box(Vector3(.055,.91,.084),Vector3(0,1.52,rear),p[1])
	t.box(Vector3(opening+.36,.15,.13),Vector3(0,2.255,front+.02),p[1])
	t.box(Vector3(opening+.56,.1,.52),Vector3(0,2.52,front+.189),p[2])
	t.box(Vector3(opening+.56,.084,.063),Vector3(0,2.51,front+.444),p[3])
	var y:=3.16
	if design in ["ember-vale","deadwood","sunny-shores"]:
		var peak_height:=minf(edge*(.66 if design=="deadwood" else .4),2.65)
		var half:=edge+.085
		var slope:=atan2(peak_height,half)
		var pitch:=Vector2(half,peak_height).length()
		for sign_value in [-1,1]:
			var sign_f:=float(sign_value)
			var panel:MeshInstance3D=builder.box(g,"RoofSlope",Vector3(pitch+.034,.133,length+.186),Vector3(sign_f*half*.5,y+peak_height*.5,mid),roof)
			panel.rotation.z=-sign_f*slope
			var z:=front if sign_value==1 else rear
			t.triangle(Vector3(-half*sign_f,y-.02,z),Vector3(0,y+peak_height,z),Vector3(half*sign_f,y-.02,z),p[0])
			t.box(Vector3(.105,peak_height,.086),Vector3(0,y+peak_height*.5,z),p[1])
			t.box(Vector3(.11,.18,length+.18),Vector3(sign_f*edge,y-.053,mid),p[1])
		t.box(Vector3(.17,.18,length+.2),Vector3(0,y+peak_height,mid),p[1])
		if design=="sunny-shores":
			for j in 7:
				t.box(Vector3((opening+.55)/7,.083,.46),Vector3((j-3)*(opening+.55)/7,2.586,front+.21),p[3] if j%2==0 else p[4])
		else:
			t.box(Vector3(.38,peak_height+.32,.42),Vector3(edge*.55,y+peak_height*.5,mid-.32),p[1])
			t.box(Vector3(.51,.095,.55),Vector3(edge*.55,y+peak_height+.153,mid-.32),p[0])
	else:
		# Ribbed industrial roof, insulated snow station or an antenna station.
		for s in [-1.0,1.0]:
			t.box(Vector3(.15,.26,length+.14),Vector3(s*edge,y,mid),p[1])
			t.box(Vector3(.13,.1,length+.18),Vector3(s*edge,y+.12,mid),p[3])
		var vents:=2 if design=="rust-county" else 1
		for i in vents:
			var x:=edge*.53*(-1 if i==0 else 1)
			t.box(Vector3(.81,.47,.86),Vector3(x,y+.22,mid),p[1])
			for j in 4:t.box(Vector3(.65,.04,.034),Vector3(x,y+.09+j*.084,mid+.44),p[4])
		if design=="signal-ridge":
			t.box(Vector3(.083,1.66,.083),Vector3(0,y+.82,mid),p[4])
			for h in 3:t.box(Vector3(1.17-.23*h,.059,.11),Vector3(0,y+1.09+h*.25,mid),p[3])
		elif design=="frost-relay":
			for s in [-1.0,1.0]:
				t.box(Vector3(.19,2.73,.19),Vector3(s*(edge-.11),1.57,front+.055),p[4])
				t.box(Vector3(.205,.35,.21),Vector3(s*(edge-.11),.62,front+.055),p[3])
	t.finish(builder,g)

static func bridge(builder:RefCounted,g:Node3D,w:float,length:float,kind:String)->void:
	var design:String=builder.world.get_meta("world_design")
	var p:PackedColorArray=builder.world.get_meta("design_colors")
	var t:=Trim.new()
	g.set_meta("world_design",design)
	var count:=clampi(ceili(length/4.5),1,36)
	var top:=1.75 if kind=="steel" else 1.05
	for s in [-1.0,1.0]:
		var x:float=s*(w*.5-.11)
		for j in count+1:
			var z:=(j/float(count)-.5)*(length-.25)
			t.box(Vector3(.203,.17,.203),Vector3(x,top,z),p[1])
			t.box(Vector3(.216,.056,.216),Vector3(x,top+.085,z),p[3])
			if j==0 or j==count:
				t.box(Vector3(.097,.37,.097),Vector3(x,top+.26,z),p[1])
				t.box(Vector3(.179,.22,.179),Vector3(x,top+.45,z),p[5] if design!="deadwood" else p[3])
				t.box(Vector3(.234,.06,.234),Vector3(x,top+.59,z),p[1])
		if design in ["signal-ridge","frost-relay","rust-county"]:
			t.box(Vector3(.189,.051,length-.14),Vector3(x,top-.072,0),p[3])
	t.finish(builder,g)
