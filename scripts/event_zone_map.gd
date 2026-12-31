extends Control
## A terrain-space view. All overlay positions are recomputed from metres on
## resize or zoom. Nothing is attached to the live world.
signal placed(uv:Array)
signal outside
const Events=preload("res://scripts/world_events.gd")
const UI=preload("res://scripts/studio_theme.gd")
const Terrain=preload("res://scripts/terrain_map.gd")
const Anchors=preload("res://scripts/gameplay_anchors.gd")
const Survey=preload("res://scripts/exploration_planner.gd")
const GOLD=Color("#ffce69")
var extent:=Vector2.ZERO
var origin:=Vector2.ZERO
var zoom:=1.0
var relief:Texture2D
var roads:PackedVector3Array
var buildings:Array
var bridges:Array
var markers:Dictionary={}
var start:=Vector2.INF
var rules:Array
var selected:=-1
var ghost:=Vector2.INF
var dragging:=false
var ready_map:=false
var moving:="source"
var grab_offset:=Vector2.ZERO

func _ready()->void:
	clip_contents=true
	mouse_default_cursor_shape=CURSOR_CROSS
	mouse_filter=MOUSE_FILTER_STOP
	mouse_exited.connect(func():
		ghost=Vector2.INF
		tooltip_text=""
		queue_redraw())

func load_terrain(source:Dictionary,mode:String)->void:
	if ready_map or source.is_empty(): return
	var ground:RefCounted=source.ground
	extent=ground.size
	if extent.x<=0 or extent.y<=0: return
	var builder:RefCounted=ground.builder
	var data:=Survey.build_map(builder,ground,160)
	if not data.is_empty():
		relief=ImageTexture.create_from_image(Image.create_from_data(160,160,false,Image.FORMAT_RGBA8,data.pixels))
	roads=builder.footstep_road_segments()
	buildings=builder.spec.get("buildings",[])
	bridges=builder.spec.get("bridges",[])
	var mission:Dictionary=source.layout
	if not mission.is_empty():
		var slots:=Anchors.slots(mode,source.rules,mission)
		for id in slots:
			var slot:Dictionary=slots[id]
			if slot.group in ["enemy","enemies","drones"]: continue
			var p:Vector3=mission.positions[slot.index]
			var point:=Vector2(p.x,p.z)
			if id=="start": start=point
			elif point!=start: markers[point]=slot.title
	ready_map=true
	fit()

func display(items:Array,index:int)->void:
	rules=items
	moving="source"
	grab_offset=Vector2.ZERO
	mouse_default_cursor_shape=CURSOR_ARROW if items[index].trigger in Events.DEVICES else CURSOR_CROSS
	selected=index
	ghost=Vector2.INF
	dragging=false
	queue_redraw()

func fit()->void:
	zoom=1
	origin=Vector2.ZERO
	queue_redraw()

func pixels()->float:
	return maxf(.001,minf((size.x-26)/extent.x,(size.y-26)/extent.y)*zoom)

func screen(point:Vector2)->Vector2:
	return (point-origin)*pixels()+size*.5

func local_point(at:Vector2)->Vector2:
	return (at-size*.5)/pixels()+origin

func on_map(point:Vector2)->bool:
	return absf(point.x)<=extent.x*.5 and absf(point.y)<=extent.y*.5

func move_zone(point:Vector2)->void:
	var uv:Vector2=point/extent+Vector2(.5,.5)
	placed.emit([clampf(uv.x,0,1),clampf(uv.y,0,1)])

func tag_bounds(rule:Dictionary,part:String)->Rect2:
	var pos:=screen(Events.zone_point(rule[part],extent))
	var name_text:String=(rule.trigger if part=="source" else rule.effect).capitalize()
	var right:bool=(rule.source[0]<=rule.target[0])==(part=="target")
	var width:=ThemeDB.fallback_font.get_string_size(name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+14
	var x:=pos.x+15 if right else pos.x-width-15
	if x<1 or x+width>size.x: x=pos.x-width-15 if right else pos.x+15
	return Rect2(x,pos.y-12,width,24)

func hit_part(rule:Dictionary,at:Vector2)->String:
	var best:=18.0
	var key:=""
	for part in ["source","target"]:
		var distance:=screen(Events.zone_point(rule[part],extent)).distance_to(at)
		if distance<best:
			key=part
			best=distance
	if key.is_empty():
		for part in ["source","target"]:
			if tag_bounds(rule,part).has_point(at): return part
	return key

func _gui_input(event:InputEvent)->void:
	if not ready_map or selected<0 or selected>=rules.size(): return
	var rule:Dictionary=rules[selected]
	var pair:bool=rule.trigger in Events.DEVICES
	if event is InputEventMouseButton:
		var at:=local_point(event.position)
		if event.button_index==MOUSE_BUTTON_LEFT:
			dragging=false
			grab_offset=Vector2.ZERO
			if not event.pressed:
				queue_redraw()
				return
			if pair:
				var part:=hit_part(rule,event.position)
				if part.is_empty(): return
				moving=part
				grab_offset=Events.zone_point(rule[part],extent)-at
				dragging=true
				queue_redraw()
			elif on_map(at):
				dragging=true
				move_zone(at)
			else: outside.emit()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(1.3 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.3),1,32)
			origin=(origin+at-local_point(event.position)).clamp(-extent*.5,extent*.5)
			if zoom==1: origin=Vector2.ZERO
			queue_redraw()
	elif event is InputEventMouseMotion:
		var at:=local_point(event.position)
		if event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			origin=(origin-event.relative/pixels()).clamp(-extent*.5,extent*.5)
			ghost=Vector2.INF
		elif dragging and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			move_zone(at+grab_offset)
		else:
			dragging=false
			ghost=at if on_map(at) else Vector2.INF
			tooltip_text=""
			for point in markers:
				if screen(point).distance_to(event.position)<9:
					tooltip_text=markers[point]
					break
			if start.is_finite() and screen(start).distance_to(event.position)<10: tooltip_text="Player start"
			if pair:
				var key:=hit_part(rule,event.position)
				mouse_default_cursor_shape=CURSOR_ARROW if key.is_empty() else CURSOR_DRAG
				if not key.is_empty(): tooltip_text="Drag to move the "+(rule.trigger if key=="source" else rule.effect)
		queue_redraw()

func starts_inside(rule:Dictionary)->bool:
	if not start.is_finite() or not rule.has("center"): return false
	return start.distance_squared_to(Events.zone_point(rule.center,extent))<=rule.value*rule.value

func ring(point:Vector2,radius:float,color:Color,active:bool)->void:
	var pos:=screen(point)
	var r:=radius*pixels()
	draw_circle(pos,r,Color(color,.20 if active else .08),true,-1,true)
	draw_circle(pos,r,color,false,2.4 if active else 1.5,true)
	if active:
		draw_circle(pos,5,UI.FIELD,true,-1,true)
		draw_circle(pos,3,color,true,-1,true)

func frame_pair(rule:Dictionary)->void:
	if not ready_map: return
	var a:=Events.zone_point(rule.source,extent)
	var b:=Events.zone_point(rule.target,extent)
	var area:=Rect2(a,Vector2.ZERO).expand(b)
	if start.is_finite(): area=area.expand(start)
	var span:=maxf(area.size.x,area.size.y)+10.0
	zoom=clampf(minf(extent.x,extent.y)/span,1,16)
	origin=area.get_center() if zoom>1 else Vector2.ZERO
	queue_redraw()

func draw_pair(rule:Dictionary,active:bool)->void:
	var a:=screen(Events.zone_point(rule.source,extent))
	var b:=screen(Events.zone_point(rule.target,extent))
	var color:=GOLD if active else Color("#a3b6b995")
	draw_dashed_line(a,b,color,2,6)
	if rule.effect=="gate":
		var side:=Vector2.RIGHT.rotated(-deg_to_rad(rule.angle))*1.85*pixels()
		draw_line(b-side,b+side,UI.FIELD,8,true)
		draw_line(b-side,b+side,color,4,true)
	for key in ["source","target"]:
		var pos:=a if key=="source" else b
		draw_circle(pos,11 if active else 5,UI.FIELD,true,-1,true)
		if active and dragging and key==moving: draw_circle(pos,14,Color.WHITE,false,2,true)
		draw_circle(pos,10 if active else 4,color,true,-1,true)
		if active:
			# Put labels on opposite sides so nearby objects stay legible.
			var name_text:String=(rule.trigger if key=="source" else rule.effect).capitalize()
			var bounds:=tag_bounds(rule,key)
			draw_rect(bounds,UI.FIELD)
			draw_string(ThemeDB.fallback_font,bounds.position+Vector2(7,17),name_text,HORIZONTAL_ALIGNMENT_LEFT,-1,14,color)
			draw_circle(pos,4,UI.FIELD,true,-1,true)

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),UI.FIELD)
	if not ready_map or size.y<30 or size.x<30: return
	Terrain.draw(self,screen,extent,pixels(),relief,roads,buildings,bridges,UI.BORDER)
	for i in rules.size():
		if i!=selected and rules[i].trigger in Events.DEVICES: draw_pair(rules[i],false)
		if i!=selected and rules[i].has("center"):
			ring(Events.zone_point(rules[i].center,extent),rules[i].value,Color("#a8e7eeaa"),false)
	for point in markers:
		var at:=screen(point)
		draw_circle(at,5,UI.FIELD,true,-1,true)
		draw_circle(at,3,Color("#d7f0ff"),true,-1,true)
	if start.is_finite():
		var at:=screen(start)
		draw_circle(at,10,UI.FIELD,true,-1,true)
		draw_string(ThemeDB.fallback_font,at+Vector2(-4,5),"S",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
	if selected>=0 and selected<rules.size():
		var rule:Dictionary=rules[selected]
		if rule.trigger in Events.DEVICES: draw_pair(rule,true)
		elif rule.has("center"): ring(Events.zone_point(rule.center,extent),rule.value,GOLD,true)
		elif ghost.is_finite(): ring(ghost,rule.value,Color(GOLD,.65),true)
	var length:=pow(10,floorf(log(92.0/pixels())/log(10)))
	if length*pixels()<38: length*=2
	var base:=Vector2(12,size.y-10)
	draw_rect(Rect2(base-Vector2(6,23),Vector2(maxf(52,length*pixels()+12),30)),Color("#101e28dc"))
	draw_line(base,base+Vector2.RIGHT*length*pixels(),UI.TEXT,2)
	draw_string(ThemeDB.fallback_font,base-Vector2(0,5),str(length)+" m",HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.TEXT)
