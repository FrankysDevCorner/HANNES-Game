extends PanelContainer
## One isolated, on-demand model view for F2. It never writes to the draft.
const Browser=preload("res://scripts/asset_browser.gd")
const Catalog=preload("res://hannes_assets/catalog.gd")
const Style=preload("res://scripts/studio_theme.gd")
var stage:=TextureRect.new()
var heading:=Label.new()
var caption:=Label.new()
var detail:=Label.new()
var previous:=Button.new()
var next:=Button.new()
var toggle:=Button.new()
var live:SubViewport
var ids:Array=[]
var position_in_set:=0
var current_id:=""
var group:=""
var factory:Callable
var describe:Callable
var center:=Vector3.ZERO
var radius:=1.0
var yaw:=.62
var pitch:=.32
var zoom:=1.0
var dragging:=false
var delay:=Timer.new()

func _ready()->void:
	name="ModelPreview"
	add_theme_stylebox_override("panel",Style.surface(Style.BG,Style.BORDER,9,7))
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left=12
	offset_right=250
	offset_bottom=Style.DOCK_BOTTOM
	grow_vertical=Control.GROW_DIRECTION_BEGIN
	var body:=VBoxContainer.new()
	add_child(body)
	var bar:=HBoxContainer.new()
	body.add_child(bar)
	bar.add_child(heading)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_theme_color_override("font_color",Style.ACCENT)
	heading.add_theme_font_size_override("font_size",14)
	toggle.flat=true
	toggle.text="−"
	toggle.toggle_mode=true
	toggle.tooltip_text="Collapse or expand model preview"
	toggle.toggled.connect(func(closed:bool):
		toggle.text="+" if closed else "−"
		for item in [stage.get_parent(),stage,caption,detail]: item.visible=not closed
		if closed: release_model()
		else: render()
		fit_card())
	bar.add_child(toggle)
	# A softly lit backing keeps both black bark and pale snow legible.
	var frame:=PanelContainer.new()
	frame.add_theme_stylebox_override("panel",Style.surface(Color("#425666"),Style.BORDER,0,5))
	body.add_child(frame)
	stage.custom_minimum_size.y=154
	stage.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stage.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage.mouse_filter=Control.MOUSE_FILTER_STOP
	stage.mouse_default_cursor_shape=Control.CURSOR_DRAG
	stage.mouse_force_pass_scroll_events=false
	stage.gui_input.connect(orbit)
	stage.tooltip_text="Drag to rotate · Wheel to zoom · Double-click to reset"
	frame.add_child(stage)
	for button in [previous,next]:
		button.text="‹" if button==previous else "›"
		button.add_theme_font_size_override("font_size",20)
		button.tooltip_text="Previous variant" if button==previous else "Next variant"
		button.pressed.connect(step.bind(-1 if button==previous else 1))
		stage.add_child(button)
		button.set_anchors_preset(Control.PRESET_CENTER_LEFT if button==previous else Control.PRESET_CENTER_RIGHT)
		button.offset_top=-19
		button.offset_bottom=19
		button.offset_left=4 if button==previous else -35
		button.offset_right=35 if button==previous else -4
	for label in [caption,detail]:
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		body.add_child(label)
	detail.add_theme_font_size_override("font_size",13)
	Style.muted(detail)
	delay.one_shot=true
	delay.timeout.connect(render)
	add_child(delay)
	fit_card()

func fit_card()->void:
	offset_top=offset_bottom-(40 if toggle.button_pressed else 256)

func display(label:String,models:Array,hover:=false)->void:
	if ids==models and group==label: return
	group=label
	ids=models
	position_in_set=0
	delay.stop()
	if hover: delay.start(.105)
	else: render()

func step(delta:int)->void:
	if ids.is_empty(): return
	delay.stop()
	position_in_set=posmod(position_in_set+delta,ids.size())
	render()

func release_model()->void:
	dragging=false
	stage.texture=null
	if is_instance_valid(live): live.free()
	live=null
	current_id=""

func render()->void:
	release_model()
	for button in [previous,next]: button.visible=ids.size()>1
	heading.text=group+("   %d / %d"%[position_in_set+1,ids.size()] if ids.size()>1 else "")
	heading.tooltip_text=heading.text
	if toggle.button_pressed: return
	caption.text="Preview unavailable"
	caption.tooltip_text=""
	detail.text=""
	if ids.is_empty(): return
	var id:String=ids[position_in_set]
	var model:Node3D=factory.call(id)
	if model==null: return
	current_id=id
	caption.text=describe.call(id)
	caption.tooltip_text=caption.text
	var b:=Catalog.mesh_bounds(model)
	detail.text="%.2f × %.2f × %.2f m"%[b.size.x,b.size.y,b.size.z]
	detail.tooltip_text="Width × height × depth at scale 1"
	center=b.get_center()
	radius=maxf(.001,b.size.length()*.5)
	live=Browser.make_view(stage,model,384)
	live.get_camera_3d().environment.ambient_light_energy=1.18
	if Catalog.animation_player(model)!=null:
		live.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	reset()

func reset()->void:
	yaw=.62
	pitch=.32
	zoom=1.0
	update_view()

func update_view()->void:
	Browser.position_camera(live.get_camera_3d(),center,radius,yaw,pitch,zoom)
	if live.render_target_update_mode!=SubViewport.UPDATE_WHEN_VISIBLE:
		live.render_target_update_mode=SubViewport.UPDATE_ONCE

func orbit(event:InputEvent)->void:
	if live==null: return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			dragging=event.pressed
			if event.double_click: reset()
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom=clampf(zoom*(1.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.15),.5,4.0)
			update_view()
	elif event is InputEventMouseMotion and dragging:
		yaw-=event.relative.x*.012
		pitch=clampf(pitch+event.relative.y*.012,-1.45,1.45)
		update_view()
