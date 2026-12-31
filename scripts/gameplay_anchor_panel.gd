extends PanelContainer
## Child draft of Game Modes. A 2D terrain view stays legible at night and
## never moves the gameplay camera or attaches editor objects to the world.
signal close_requested
signal accepted
const UI=preload("res://scripts/studio_theme.gd")
const Rules=preload("res://scripts/game_rules.gd")
const Survey=preload("res://scripts/exploration_planner.gd")
const GOLD=Color("#ffcf77")
const INK=Color("#101e28")
var world:Node3D
var builder:RefCounted
var planner:RefCounted
var ground:RefCounted
var mode:String
var rules:Dictionary
var initial:Dictionary
var draft:Dictionary
var mission:Dictionary
var slots:Dictionary
var selected:="start"
var history:Array[Dictionary]=[]
var canvas:Control
var list:ItemList
var current:Label
var status:Label
var summary:Label
var undo:Button
var clear:Button
var reset:Button
var use:Button
var relief:Texture2D
var extent:Vector2
var roads:PackedVector3Array
var paths:=PackedVector2Array()
var zoom:=1.0
var center:=Vector2.ZERO

func configure(w:Node3D,b:RefCounted,p:RefCounted,id:String,settings:Dictionary)->void:
	world=w
	builder=b
	planner=p
	mode=id
	ground=p if mode=="horror" else p.planner
	ground.cache_enabled=true
	rules=settings.duplicate(true)
	initial=rules.get("anchors",{}).duplicate(true)
	draft=initial.duplicate(true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left=24
	offset_top=20
	offset_right=-24
	offset_bottom=-20
	theme=UI.create()
	add_theme_stylebox_override("panel",UI.surface(UI.BG,UI.BORDER,16))
	var col:=VBoxContainer.new()
	add_child(col)
	var title:=HBoxContainer.new()
	col.add_child(title)
	var heading:=Label.new()
	heading.text="Gameplay Anchors   ·   "+Rules.TITLES[Rules.MODE_IDS.find(mode)]
	heading.add_theme_font_size_override("font_size",20)
	title.add_child(heading)
	UI.action_spacer(title)
	summary=Label.new()
	title.add_child(summary)
	UI.action_button(title,"Fit map",fit)
	var area:=HBoxContainer.new()
	area.size_flags_vertical=SIZE_EXPAND_FILL
	col.add_child(area)
	canvas=Control.new()
	canvas.clip_contents=true
	canvas.size_flags_horizontal=SIZE_EXPAND_FILL
	canvas.mouse_default_cursor_shape=CURSOR_CROSS
	canvas.gui_input.connect(map_input)
	canvas.draw.connect(draw_map)
	canvas.resized.connect(canvas.queue_redraw)
	var side:=VBoxContainer.new()
	side.custom_minimum_size.x=310
	area.add_child(side)
	var note:=Label.new()
	note.text="Locations"
	note.add_theme_color_override("font_color",UI.ACCENT)
	note.add_theme_font_size_override("font_size",17)
	side.add_child(note)
	list=ItemList.new()
	list.size_flags_vertical=SIZE_EXPAND_FILL
	list.add_theme_constant_override("v_separation",7)
	list.item_selected.connect(select_slot)
	side.add_child(list)
	clear=Button.new()
	clear.text="Use automatic position"
	clear.tooltip_text="Let the game place this location again."
	clear.custom_minimum_size.y=36
	clear.pressed.connect(clear_selected)
	side.add_child(clear)
	area.add_theme_constant_override("separation",18)
	var map_box:=VBoxContainer.new()
	map_box.size_flags_horizontal=SIZE_EXPAND_FILL
	area.add_child(map_box)
	current=Label.new()
	current.add_theme_color_override("font_color",UI.ACCENT)
	current.add_theme_font_size_override("font_size",17)
	current.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	map_box.add_child(current)
	canvas.size_flags_vertical=SIZE_EXPAND_FILL
	map_box.add_child(canvas)
	var legend:=Label.new()
	legend.text="Gold  Pinned    ·    Blue  Auto    ·    Wheel  Zoom    ·    Right-drag  Pan"
	legend.add_theme_font_size_override("font_size",14)
	UI.muted(legend)
	map_box.add_child(legend)
	status=Label.new()
	status.custom_minimum_size.y=40
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status)
	var row:=UI.action_row(col)
	reset=UI.action_button(row,"Reset all",func(): update_pins({}))
	undo=UI.action_button(row,"Undo",undo_last)
	UI.action_spacer(row)
	UI.action_button(row,"Cancel",func():close_requested.emit())
	use=UI.action_button(row,"Use anchors",func():accepted.emit(),true)
	use.tooltip_text="Return to Game Modes. Apply or Apply & Play saves your changes."
	rebuild(draft,true)
	extent=ground.size
	roads=builder.footstep_road_segments()
	var terrain:=Survey.build_map(builder,ground,128)
	if not terrain.is_empty():
		relief=ImageTexture.create_from_image(Image.create_from_data(128,128,false,Image.FORMAT_RGBA8,terrain.pixels))

func rebuild(pins:Dictionary,opening:=false)->bool:
	var proposed:=rules.duplicate(true)
	proposed.anchors=pins
	var layout:Dictionary=planner.plan(world,builder,proposed)
	if layout.is_empty() and not opening:
		show_error(planner.error)
		return false
	mission=layout
	slots=Rules.Anchors.slots(mode,rules,mission)
	if not slots.has(selected): selected="start"
	draft=pins.duplicate(true)
	paths.clear()
	if not mission.is_empty():
		var grid:PackedVector3Array=ground.cached_graph.positions
		for v in grid: paths.append(Vector2(v.x,v.z))
	refresh()
	if layout.is_empty(): show_error(planner.error)
	return not layout.is_empty()

func update_pins(pins:Dictionary)->bool:
	var before:=draft
	if pins==draft: return false
	if not rebuild(pins): return false
	history.append(before)
	if history.size()>40: history.pop_front()
	undo.disabled=false
	return true

func undo_last()->void:
	if history.is_empty(): return
	var previous:Dictionary=history.pop_back()
	rebuild(previous,true)

func clear_selected()->void:
	var pins:=draft.duplicate(true)
	pins.erase(selected)
	update_pins(pins)

func refresh()->void:
	list.clear()
	var i:=0
	for id in slots:
		var manual:=draft.has(id)
		list.add_item("%02d    %s    ·    %s"%[i+1,slots[id].title,"Pinned" if manual else "Auto"])
		list.set_item_custom_fg_color(i,GOLD if manual else UI.TEXT)
		i+=1
	list.select(slots.keys().find(selected))
	list.ensure_current_is_visible()
	summary.text="%d pinned   ·   %d automatic"%[draft.size(),slots.size()-draft.size()]
	reset.disabled=draft.is_empty()
	undo.disabled=history.is_empty()
	use.disabled=mission.is_empty()
	show_selection()

func show_error(message:String)->void:
	status.text=message
	status.add_theme_color_override("font_color",Color("#ffac92"))

func focus_target(id:String)->void:
	use.text="Use positions"
	use.tooltip_text="Return to Mission Designer with these positions. Use mission stages both edits in Game Modes."
	if slots.has(id): select_slot(slots.keys().find(id))

func select_slot(index:int)->void:
	if index<0 or index>=slots.size(): return
	selected=slots.keys()[index]
	list.select(index)
	list.ensure_current_is_visible()
	show_selection()

func show_selection()->void:
	clear.disabled=not draft.has(selected)
	status.add_theme_color_override("font_color",UI.TEXT)
	current.text=slots[selected].title+("   ·   Pinned" if draft.has(selected) else "   ·   Automatic")
	var hint:="Choose ground near the dots." if selected!="start" else "Moving the start recalculates automatic positions."
	if selected=="extraction" and not draft.has(selected): hint="Extraction shares the start until you place it."
	status.text="Select a marker or click open ground to place "+slots[selected].title+". "+hint
	canvas.queue_redraw()

func fit()->void:
	zoom=1
	center=Vector2.ZERO
	canvas.queue_redraw()

func pixels()->float:
	return minf((canvas.size.x-36)/extent.x,(canvas.size.y-36)/extent.y)*zoom

func screen(at:Vector2)->Vector2:
	return (at-center)*pixels()+canvas.size*.5

func local_point(at:Vector2)->Vector2:
	return (at-canvas.size*.5)/pixels()+center

func map_input(event:InputEvent)->void:
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
		center=(center-event.relative/pixels()).clamp(-extent*.5,extent*.5)
		canvas.queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var at:=local_point(event.position)
		if event.button_index==MOUSE_BUTTON_LEFT:
			var hit:=hit_marker(event.position)
			if not hit.is_empty():
				select_slot(slots.keys().find(hit))
				return
			var uv:=at/extent+Vector2(.5,.5)
			if not Rect2(0,0,1,1).has_point(uv):
				show_error("Click inside the terrain.")
				return
			var pins:=draft.duplicate(true)
			pins[selected]=[uv.x,uv.y]
			update_pins(pins)
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(1.3 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.3),1,24)
			center=(center+at-local_point(event.position)).clamp(-extent*.5,extent*.5)
			if zoom==1: center=Vector2.ZERO
			canvas.queue_redraw()

func draw_map()->void:
	if extent.x<=0 or canvas.size.y<40: return
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),UI.FIELD)
	preload("res://scripts/terrain_map.gd").draw(canvas,screen,extent,pixels(),relief,roads,builder.spec.get("buildings",[]),builder.spec.get("bridges",[]),UI.BORDER)
	for v in paths:
		canvas.draw_circle(screen(v),1.4,Color("#e4ffdc99"))
	var ids:=slots.keys()
	for id in ids:
		if id!=selected and (id!="extraction" or draft.has(id)): marker(id,ids.find(id)+1)
	marker(selected,ids.find(selected)+1)
	var length:=pow(10,floorf(log(115.0/pixels())/log(10)))
	if length*pixels()<40: length*=2
	var base:=Vector2(18,canvas.size.y-16)
	canvas.draw_rect(Rect2(base-Vector2(8,27),Vector2(maxf(52,length*pixels()+16),36)),Color("#101e28cd"))
	canvas.draw_line(base,base+Vector2.RIGHT*length*pixels(),UI.TEXT,2)
	canvas.draw_string(ThemeDB.fallback_font,base-Vector2(0,6),str(length)+" m",HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.TEXT)

func marker_position(id:String)->Vector2:
	if mission.is_empty():
		if not draft.has(id): return Vector2.INF
		return screen(Rules.Anchors.offset(draft[id],extent))
	var v:Vector3=mission.positions[slots[id].index]
	return screen(Vector2(v.x,v.z))

func hit_marker(at:Vector2)->String:
	var nearest:=""
	var best:=12.0
	for id in slots:
		if id=="extraction" and id!=selected and not draft.has(id): continue
		var distance:=marker_position(id).distance_to(at)
		if distance<best or (distance==best and id==selected):
			best=distance
			nearest=id
	return nearest

func marker(id:String,number:int)->void:
	var at:=marker_position(id)
	if not at.is_finite(): return
	var color:=GOLD if draft.has(id) else Color("#c4e5ee")
	if id==selected: canvas.draw_circle(at,16,Color.WHITE,false,2,true)
	canvas.draw_circle(at,12,INK,true,-1,true)
	canvas.draw_circle(at,10,color,draft.has(id),-1.0 if draft.has(id) else 1.5,true)
	var font:=ThemeDB.fallback_font
	var width:=font.get_string_size(str(number),HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
	canvas.draw_string(font,at+Vector2(-width*.5,4),str(number),HORIZONTAL_ALIGNMENT_LEFT,-1,12,INK if draft.has(id) else color)
