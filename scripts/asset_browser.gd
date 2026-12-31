extends PanelContainer
## Transient F2 catalog. Only a stable anchor ID leaves this view.
signal closed
signal edit_requested(id:String)
var edit_button:=Button.new()
var pack_actions:=HBoxContainer.new()
signal chosen(anchor:int,id:String)
const StudioTheme=preload("res://scripts/studio_theme.gd")
const Catalog=preload("res://hannes_assets/catalog.gd")
const PAGE_SIZE:=12
const SOURCES:={"nature":"Nature","survival":"Survival","characters":"Characters","default":"HANNES"}
var items:Array[Dictionary]=[]
var matches:Array[Dictionary]=[]
var selected:Dictionary={}
var page:=0
var search:=LineEdit.new()
var category:=OptionButton.new()
var source:=OptionButton.new()
var destination:=OptionButton.new()
var grid:=GridContainer.new()
var count_label:=Label.new()
var previous:=Button.new()
var next:=Button.new()
var page_label:=Label.new()
var title:=Label.new()
var details:=Label.new()
var dimensions:=Label.new()
var hint:=Label.new()
var stage:=TextureRect.new()
var reset_button:=Button.new()
var use_button:Button
var back_button:Button
var empty:=VBoxContainer.new()
var pending:Array[Dictionary]=[]
var model_factory:Callable
var live:SubViewport
var camera:Camera3D
var center:=Vector3.ZERO
var radius:=1.0
var zoom:=1.0
var yaw:=.62
var pitch:=.32
var dragging:=false

func configure(rows:Array[Dictionary],factory:Callable,pack_name:String,targets:Dictionary,anchor:int,initial:String)->void:
	items=rows
	model_factory=factory
	name="AssetLibrary"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG,StudioTheme.BG,18))
	var layout:=VBoxContainer.new()
	layout.add_theme_constant_override("separation",12)
	add_child(layout)
	var header:=HBoxContainer.new()
	layout.add_child(header)
	var heading:=Label.new()
	heading.text="Asset Library"
	heading.add_theme_font_size_override("font_size",23)
	header.add_child(heading)
	header.add_child(VSeparator.new())
	var active_pack:=Label.new()
	active_pack.text=pack_name
	active_pack.add_theme_color_override("font_color",StudioTheme.ACCENT)
	clipped(active_pack)
	header.add_child(active_pack)
	StudioTheme.muted(count_label)
	header.add_child(count_label)
	edit_button.text="Edit model…"
	edit_button.tooltip_text="Open the source pack to change or replace this model."
	edit_button.pressed.connect(func():
		if not selected.is_empty(): edit_requested.emit(selected.resolved))
	header.add_child(pack_actions)
	header.add_child(edit_button)
	var body:=HBoxContainer.new()
	body.add_theme_constant_override("separation",16)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	layout.add_child(body)
	var gallery:=VBoxContainer.new()
	gallery.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	gallery.size_flags_stretch_ratio=2.1
	body.add_child(gallery)
	var filters:=HBoxContainer.new()
	gallery.add_child(filters)
	search.placeholder_text="Search models…"
	search.clear_button_enabled=true
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.size_flags_stretch_ratio=1.5
	filters.add_child(search)
	var cats:Dictionary={}
	var origins:Dictionary={}
	for row in items:
		cats[row.category]=row.category
		origins[row.source]=row.origin
	add_filter(filters,category,"All categories",cats)
	add_filter(filters,source,"All sources",origins)
	search.text_changed.connect(func(_value): filter_items())
	grid.columns=4
	grid.size_flags_vertical=Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",9)
	gallery.add_child(grid)
	empty.size_flags_vertical=Control.SIZE_EXPAND_FILL
	empty.alignment=BoxContainer.ALIGNMENT_CENTER
	gallery.add_child(empty)
	var miss:=Label.new()
	miss.text="No models match these filters."
	miss.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	empty.add_child(miss)
	var clear:=Button.new()
	clear.text="Clear filters"
	clear.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	clear.pressed.connect(func():
		search.text=""
		category.select(0)
		source.select(0)
		filter_items()
		search.grab_focus())
	empty.add_child(clear)
	var pager:=HBoxContainer.new()
	pager.alignment=BoxContainer.ALIGNMENT_CENTER
	gallery.add_child(pager)
	previous.text="Previous"
	next.text="Next"
	previous.pressed.connect(change_page.bind(-1))
	next.pressed.connect(change_page.bind(1))
	pager.add_child(previous)
	page_label.custom_minimum_size.x=96
	page_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	pager.add_child(page_label)
	pager.add_child(next)
	var inspector:=PanelContainer.new()
	inspector.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	inspector.add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.FIELD,StudioTheme.BORDER,12))
	body.add_child(inspector)
	var right:=VBoxContainer.new()
	inspector.add_child(right)
	title.add_theme_font_size_override("font_size",20)
	clipped(title)
	right.add_child(title)
	clipped(details)
	details.add_theme_color_override("font_color",StudioTheme.ACCENT)
	right.add_child(details)
	stage.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stage.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage.size_flags_vertical=Control.SIZE_EXPAND_FILL
	stage.mouse_filter=Control.MOUSE_FILTER_STOP
	stage.mouse_default_cursor_shape=Control.CURSOR_DRAG
	stage.gui_input.connect(stage_input)
	right.add_child(stage)
	StudioTheme.muted(dimensions)
	clipped(dimensions)
	right.add_child(dimensions)
	var controls:=HBoxContainer.new()
	right.add_child(controls)
	var help:=Label.new()
	help.text="Drag to rotate · Scroll to zoom"
	help.add_theme_font_size_override("font_size",13)
	clipped(help)
	controls.add_child(help)
	reset_button.text="Reset view"
	reset_button.pressed.connect(reset_view)
	controls.add_child(reset_button)
	layout.add_child(HSeparator.new())
	var actions:=StudioTheme.action_row(layout)
	clipped(hint)
	StudioTheme.muted(hint)
	actions.add_child(hint)
	destination.fit_to_longest_item=false
	destination.clip_text=true
	destination.custom_minimum_size.x=235
	for i in targets:
		destination.add_item(targets[i],i)
		destination.set_item_tooltip(destination.item_count-1,targets[i])
	if targets.has(anchor): destination.select(destination.get_item_index(anchor))
	actions.add_child(destination)
	back_button=StudioTheme.action_button(actions,"Back",request_close)
	use_button=StudioTheme.action_button(actions,"Use model",choose,true)
	destination.visible=not targets.is_empty()
	use_button.visible=destination.visible
	hint.text="Preview at the selected anchor. Apply in Assets & Vegetation to keep changes." if destination.visible else "Browse only · Add Asset Anchors in Studio to place individual models."
	hint.tooltip_text=hint.text
	filter_items(initial)

func clipped(label:Label)->void:
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text=label.text

func add_filter(parent:Control,picker:OptionButton,caption:String,values:Dictionary)->void:
	picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	picker.fit_to_longest_item=false
	picker.clip_text=true
	picker.add_item(caption)
	var keys:=values.keys()
	keys.sort_custom(func(a,b): return values[a].naturalnocasecmp_to(values[b])<0)
	for key in keys:
		picker.add_item(values[key])
		picker.set_item_metadata(picker.item_count-1,key)
		picker.set_item_tooltip(picker.item_count-1,values[key])
	picker.item_selected.connect(func(_index): filter_items())
	parent.add_child(picker)

func filter_items(prefer:="")->void:
	matches.clear()
	var tokens:=Array(search.text.to_lower().split(" ",false))
	var index:=0
	for row in items:
		if category.selected>0 and category.get_selected_metadata()!=row.category: continue
		if source.selected>0 and source.get_selected_metadata()!=row.source: continue
		if not tokens.all(func(t): return t in row.keywords): continue
		if row.id==prefer: index=matches.size()
		matches.append(row)
	page=floori(float(index)/PAGE_SIZE)
	rebuild(index)

func change_page(step:int)->void:
	var start:=(page+step)*PAGE_SIZE
	if start<0 or start>=matches.size(): return
	page+=step
	rebuild(start)

func rebuild(index:int)->void:
	pending.clear()
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var total:=matches.size()
	count_label.text="%d of %d models"%[total,items.size()]
	previous.disabled=page==0
	next.disabled=(page+1)*PAGE_SIZE>=total
	page_label.text="Page %d / %d"%[page+1,ceili(float(total)/PAGE_SIZE)] if total else "0 results"
	grid.visible=total>0
	empty.visible=total==0
	if total==0:
		clear_live()
		title.text="No selection"
		details.text=""
		dimensions.text=""
		for label in [title,details,dimensions]: label.tooltip_text=""
		return
	for slot in PAGE_SIZE:
		var n:=page*PAGE_SIZE+slot
		if n>=total:
			var spacer:=Control.new()
			spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL
			grid.add_child(spacer)
			continue
		var row:=matches[n]
		var card:=Button.new()
		card.toggle_mode=true
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.size_flags_vertical=Control.SIZE_EXPAND_FILL
		card.tooltip_text=row.caption+" · "+row.category+" · "+row.origin
		card.accessibility_name=row.caption
		card.add_theme_stylebox_override("normal",StudioTheme.surface(StudioTheme.PANEL,StudioTheme.BORDER,0,7))
		card.add_theme_stylebox_override("pressed",StudioTheme.surface(Color("#29453c"),StudioTheme.ACCENT,0,7))
		card.add_theme_stylebox_override("hover_pressed",card.get_theme_stylebox("pressed"))
		card.pressed.connect(inspect_item.bind(n))
		grid.add_child(card)
		var art:=TextureRect.new()
		art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card.add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.offset_top=3
		art.offset_bottom=-27
		var caption:=Label.new()
		caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
		caption.text=row.caption
		caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size",14)
		card.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.offset_left=5
		caption.offset_right=-5
		caption.offset_top=-26
		caption.offset_bottom=-4
		pending.append({"art":art,"id":row.resolved})
	inspect_item(index)

func _process(_delta:float)->void:
	# Spread decoding across frames and render just the current page once.
	if pending.is_empty(): return
	var job:Dictionary=pending.pop_front()
	var model:Node3D=model_factory.call(job.id)
	if model==null: return
	var view:=make_view(job.art,model,192)
	var bounds:=Catalog.mesh_bounds(model)
	position_camera(view.get_camera_3d(),bounds.get_center(),maxf(.001,bounds.size.length()*.5),.62,.32,1.0)
	view.render_target_update_mode=SubViewport.UPDATE_ONCE
	model.process_mode=Node.PROCESS_MODE_DISABLED

static func make_view(parent:TextureRect,model:Node3D,pixels:int)->SubViewport:
	var view:=SubViewport.new()
	view.size=Vector2i(pixels,pixels)
	view.own_world_3d=true
	view.transparent_bg=true
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	view.msaa_3d=Viewport.MSAA_2X
	parent.add_child(view)
	parent.texture=view.get_texture()
	var cam:=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	var env:=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#e4edff")
	env.ambient_light_energy=.82
	cam.environment=env
	view.add_child(cam)
	cam.make_current()
	for side in [1,-1]:
		var light:=DirectionalLight3D.new()
		light.rotation_degrees=Vector3(-42,32,0) if side==1 else Vector3(-15,-145,0)
		light.light_energy=1.05 if side==1 else .58
		light.light_color=Color("#fff1da") if side==1 else Color("#c0dfff")
		view.add_child(light)
	view.add_child(model)
	return view

func clear_live()->void:
	dragging=false
	selected={}
	edit_button.hide()
	use_button.disabled=true
	reset_button.disabled=true
	stage.texture=null
	if is_instance_valid(live):
		stage.remove_child(live)
		live.queue_free()
	live=null
	camera=null

func inspect_item(index:int)->void:
	if index<page*PAGE_SIZE or index>=mini(matches.size(),(page+1)*PAGE_SIZE): return
	clear_live()
	for card in grid.get_children():
		if card is Button: card.set_pressed_no_signal(card.get_index()==index%PAGE_SIZE)
	var row:=matches[index]
	title.text=row.caption
	title.tooltip_text=row.caption
	details.text=row.category+"  ·  "+row.origin
	details.tooltip_text=details.text
	var model:Node3D=model_factory.call(row.resolved)
	if model==null:
		dimensions.text="Preview unavailable"
		dimensions.tooltip_text=""
		return
	selected=row
	edit_button.visible=str(row.resolved).begins_with("pack.")
	var bounds:=Catalog.mesh_bounds(model)
	center=bounds.get_center()
	radius=maxf(.001,bounds.size.length()*.5)
	var s:=bounds.size
	dimensions.text="%.2f × %.2f × %.2f m"%[s.x,s.y,s.z]
	dimensions.tooltip_text="Width × height × depth at scale 1"
	live=make_view(stage,model,512)
	camera=live.get_camera_3d()
	reset_button.disabled=false
	use_button.disabled=destination.item_count==0
	reset_view()
	if Catalog.animation_player(model)!=null:
		live.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE

static func position_camera(cam:Camera3D,origin:Vector3,r:float,h:float,v:float,magnification:float)->void:
	cam.near=r*.01
	cam.far=r*8
	cam.size=r*2.08/magnification
	cam.position=origin+Vector3(sin(h)*cos(v),sin(v),cos(h)*cos(v))*r*3
	cam.look_at(origin)

func update_view()->void:
	if camera==null: return
	position_camera(camera,center,radius,yaw,pitch,zoom)
	if live.render_target_update_mode!=SubViewport.UPDATE_WHEN_VISIBLE:
		live.render_target_update_mode=SubViewport.UPDATE_ONCE

func reset_view()->void:
	zoom=1.0
	yaw=.62
	pitch=.32
	update_view()

func stage_input(event:InputEvent)->void:
	if camera==null: return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT: dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.15),.5,4.0)
			update_view()
	elif event is InputEventMouseMotion and dragging:
		yaw-=event.relative.x*.012
		pitch=clampf(pitch+event.relative.y*.012,-1.45,1.45)
		update_view()

func choose()->void:
	if use_button.disabled or selected.is_empty() or destination.selected<0: return
	chosen.emit(destination.get_selected_id(),selected.id)

func request_close()->void:
	closed.emit()
