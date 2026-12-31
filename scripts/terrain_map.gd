extends RefCounted
## Orthographic backdrop for placement views. Markers stay in each editor.
const Rules=preload("res://scripts/game_rules.gd")
static func draw(canvas:Control,screen:Callable,extent:Vector2,factor:float,relief:Texture2D,roads:PackedVector3Array,buildings:Array,bridges:Array,edge:=Color.TRANSPARENT)->void:
	var rect:=Rect2(screen.call(-extent*.5),extent*factor)
	if relief: canvas.draw_texture_rect(relief,rect,false)
	if edge.a>0: canvas.draw_rect(rect,edge,false,1)
	for i in range(0,roads.size(),2):
		var a:=roads[i]
		var b:=roads[i+1]
		canvas.draw_line(screen.call(Vector2(a.x,a.z)),screen.call(Vector2(b.x,b.z)),Color("#cdb990aa"),maxf(1,2*a.y*factor),true)
	for pad in buildings:
		var corners:=PackedVector2Array()
		for sign_xy in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,-1)]:
			var delta:Vector2=sign_xy*Vector2(pad.width,pad.depth)*.5
			corners.append(screen.call(Rules.Anchors.offset(pad.center,extent)+delta.rotated(deg_to_rad(pad.get("rotation",0)))))
		canvas.draw_colored_polygon(corners,Color("#423d38"))
	for bridge in bridges:
		canvas.draw_line(screen.call(Rules.Anchors.offset(bridge.a,extent)),screen.call(Rules.Anchors.offset(bridge.b,extent)),Color("#d2b798"),maxf(1,bridge.width*factor),true)
