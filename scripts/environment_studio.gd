extends Control
## Live preview on the current terrain, no duplicate render viewport.
signal preview_requested(profile: Dictionary)
signal apply_requested(profile: Dictionary)
signal close_requested
const Profiles=preload("res://scripts/environment_profiles.gd")
const ThemeUI=preload("res://scripts/studio_theme.gd")
var store:RefCounted
var initial:Dictionary={}
var restore_profile:Dictionary={}
var mode_title:=""
const Rules=preload("res://scripts/game_rules.gd")
var scope:Label
var mode_id:=""
var original_source:=""
var world_summary:=""
var restore_link:=false
var had_override:=false
var draft:Dictionary={}
var fields:Dictionary={}
var presets:OptionButton
var preset_name:LineEdit
var save_preset_button:Button
var delete_preset_button:Button
var time_picker:OptionButton
var apply_button:Button
var cancel_button:Button
var reset_button:Button
var message:Label
var tabs:TabContainer
var toolbar:PanelContainer
var dock:PanelContainer
var footer:PanelContainer
var camera:Camera3D
var world:Node3D
var bounds:AABB
var target:=Vector3.ZERO
var yaw:=.35
var pitch:=.25
var distance:=20.0
var orbiting:=false
var panning:=false
var syncing:=false
var confirm_delete:ConfirmationDialog
var deletion_name:=""

func configure(saved:Dictionary,profile_store:RefCounted,placed_world:Node3D,world_bounds:AABB,context_title:String="",reset_profile:Dictionary={},mode_rules:Dictionary={},id:String="") -> void:
	mode_title=context_title
	mode_id=id
	if not mode_id.is_empty():
		original_source=Rules.atmosphere_source(mode_rules,mode_id)
		had_override=Rules.mode_atmosphere(mode_rules,mode_id)!=null
	restore_profile=Profiles.defaults() if reset_profile.is_empty() else Profiles.validated(reset_profile)
	store=profile_store
	initial=Profiles.validated(saved)
	draft=initial.duplicate(true)
	world=placed_world
	bounds=world_bounds
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	theme=ThemeUI.create()
	camera=Camera3D.new()
	camera.name="AtmospherePreviewCamera"
	camera.fov=65
	camera.near=.04
	camera.far=3500
	add_child(camera)
	toolbar=PanelContainer.new()
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toolbar.offset_left=12;toolbar.offset_right=-12;toolbar.offset_top=10;toolbar.offset_bottom=64
	add_child(toolbar)
	var header:=HBoxContainer.new()
	inset(toolbar,8).add_child(header)
	var title:=Label.new()
	title.text="Environment · World" if mode_title.is_empty() else "Environment · "+mode_title
	title.add_theme_font_size_override("font_size",19)
	header.add_child(title)
	scope=Label.new()
	scope.add_theme_color_override("font_color",ThemeUI.ACCENT)
	scope.size_flags_horizontal=SIZE_EXPAND_FILL
	scope.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	scope.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	scope.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	header.add_child(scope)
	if mode_id.is_empty():
		var linked:=PackedStringArray()
		for i in Rules.MODE_IDS.size():
			if Rules.atmosphere_source(mode_rules,Rules.MODE_IDS[i])=="World lighting": linked.append(Rules.TITLES[i])
		world_summary="Free Play"
		if not linked.is_empty(): world_summary+=" + %d mode%s"%[linked.size(),"" if linked.size()==1 else "s"]
		match Rules.atmosphere_source(mode_rules,"horror"):
			"World lighting": world_summary+="   ·   Includes Survival Horror"
			"Horror default": world_summary+="   ·   Horror uses its dark default"
			_: world_summary+="   ·   Horror uses its own lighting"
		scope.tooltip_text="Changes affect Free Play"+(" and "+", ".join(linked) if not linked.is_empty() else "")+"."
	button(header,"Player View",player_view)
	button(header,"Reset Camera",overview)
	dock=PanelContainer.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	dock.offset_left=-414;dock.offset_right=-12;dock.offset_top=76;dock.offset_bottom=ThemeUI.DOCK_BOTTOM
	add_child(dock)
	var body:=VBoxContainer.new()
	inset(dock,12).add_child(body)
	label(body,"Atmosphere preset")
	presets=OptionButton.new()
	presets.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	presets.fit_to_longest_item=false
	presets.clip_text=true
	presets.item_selected.connect(select_preset)
	body.add_child(presets)
	var name_row:=HBoxContainer.new()
	body.add_child(name_row)
	preset_name=LineEdit.new()
	preset_name.placeholder_text="Name your preset"
	preset_name.max_length=40
	preset_name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preset_name.text_changed.connect(func(_value): update_preset_actions())
	name_row.add_child(preset_name)
	save_preset_button=button(name_row,"Save preset",save_preset)
	delete_preset_button=button(name_row,"Delete",request_delete)
	confirm_delete=ConfirmationDialog.new()
	confirm_delete.title="Delete preset?"
	confirm_delete.ok_button_text="Delete"
	confirm_delete.confirmed.connect(delete_preset)
	add_child(confirm_delete)
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	var sky:=page("Sky")
	var sky_grid:=grid(sky)
	label(sky_grid,"Skybox")
	var sky_picker:=OptionButton.new()
	for choice in Profiles.SKY_LABELS: sky_picker.add_item(choice)
	sky_picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sky_picker.item_selected.connect(func(i): change("sky",Profiles.SKIES[i]))
	sky_grid.add_child(sky_picker)
	fields.sky=sky_picker
	number(sky_grid,"Sky brightness","sky_energy","×")
	number(sky_grid,"Sky rotation","sky_rotation","°")
	color(sky_grid,"Clear sky top","sky_top")
	color(sky_grid,"Clear horizon","sky_horizon")
	var sky_note:=label(sky,"Top and horizon colors apply to the editable Clear sky. The other skyboxes have their own painted color palettes.")
	sky_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ThemeUI.muted(sky_note)
	var lighting:=page("Lighting")
	label(lighting,"Set time of day")
	time_picker=OptionButton.new()
	for name in ["Choose time…","Dawn · 06:00","Midday · 12:00","Sunset · 18:00","Midnight · 00:00"]: time_picker.add_item(name)
	time_picker.tooltip_text="Sets sky and lighting; fog remains as configured."
	time_picker.item_selected.connect(set_time)
	lighting.add_child(time_picker)
	var light_grid:=grid(lighting)
	number(light_grid,"Sun elevation","sun_elevation","°")
	number(light_grid,"Sun direction","sun_azimuth","°")
	color(light_grid,"Sun color","sun_color")
	number(light_grid,"Sun intensity","sun_energy","×")
	toggle(light_grid,"Sun shadows","shadows")
	color(light_grid,"Ambient color","ambient_color")
	number(light_grid,"Ambient intensity","ambient_energy","×")
	var fog:=page("Fog")
	var fog_grid:=grid(fog)
	toggle(fog_grid,"Distance fog","fog_enabled")
	color(fog_grid,"Fog color","fog_color")
	number(fog_grid,"Fog density","fog_density","")
	number(fog_grid,"Sky fog influence","fog_sky_affect","")
	var fog_note:=label(fog,"Distance fog softens the horizon. Increase density to reduce visibility.")
	fog_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	ThemeUI.muted(fog_note)
	footer=ThemeUI.preview_footer(self)
	var actions:=ThemeUI.action_row(inset(footer,8))
	reset_button=ThemeUI.action_button(actions,"Restore defaults",restore_defaults)
	if not mode_id.is_empty():
		reset_button.text="Use Horror default" if mode_id=="horror" else "Use world lighting"
	message=Label.new()
	message.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	message.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ThemeUI.muted(message)
	actions.add_child(message)
	cancel_button=ThemeUI.action_button(actions,"Cancel",func(): close_requested.emit())
	apply_button=ThemeUI.action_button(actions,"Apply" if mode_title.is_empty() else "Use for mode",func(): apply_requested.emit(draft.duplicate(true)),true)
	reload_presets()
	sync_fields()
	refresh_message()
	player_view()

func inset(parent: Control,n: int) -> MarginContainer:
	var margin:=MarginContainer.new()
	for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,n)
	parent.add_child(margin)
	return margin

func button(parent:Node,text:String,callback:Callable) -> Button:
	var b:=Button.new()
	b.text=text;b.custom_minimum_size.y=34
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func label(parent:Node,text:String) -> Label:
	var l:=Label.new()
	l.text=text
	parent.add_child(l)
	return l

func page(name:String) -> VBoxContainer:
	var scroll:=ScrollContainer.new()
	scroll.name=name
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var layout:=VBoxContainer.new()
	layout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(layout)
	return layout

func grid(parent:Node) -> GridContainer:
	var result:=GridContainer.new()
	result.columns=2
	result.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	result.add_theme_constant_override("h_separation",10)
	result.add_theme_constant_override("v_separation",8)
	parent.add_child(result)
	return result

func number(parent:GridContainer,title:String,id:String,unit:String) -> void:
	var l:=label(parent,title)
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var input:=SpinBox.new()
	input.min_value=Profiles.RANGE[id][0]
	input.max_value=Profiles.RANGE[id][1]
	input.step=Profiles.RANGE[id][2]
	input.suffix=unit
	input.custom_minimum_size=Vector2(124,32)
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.value_changed.connect(func(v): change(id,v))
	parent.add_child(input)
	fields[id]=input

func color(parent:GridContainer,title:String,id:String) -> void:
	var l:=label(parent,title)
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var input:=ColorPickerButton.new()
	input.edit_alpha=false
	input.custom_minimum_size=Vector2(124,32)
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.color_changed.connect(func(v): change(id,Color(v.r,v.g,v.b,1)))
	parent.add_child(input)
	fields[id]=input

func toggle(parent:GridContainer,title:String,id:String) -> void:
	label(parent,title)
	var input:=CheckButton.new()
	input.toggled.connect(func(v): change(id,v))
	parent.add_child(input)
	fields[id]=input

func sync_fields() -> void:
	syncing=true
	for id in fields:
		var control:Control=fields[id]
		if id=="sky": control.select(Profiles.SKIES.find(draft.sky))
		elif control is ColorPickerButton: control.color=draft[id]
		elif control is CheckButton: control.set_pressed_no_signal(draft[id])
		else: control.set_value_no_signal(draft[id])
	fields.sky_top.disabled=draft.sky!="clear"
	fields.sky_horizon.disabled=draft.sky!="clear"
	fields.fog_color.disabled=not draft.fog_enabled
	fields.fog_density.editable=draft.fog_enabled
	fields.fog_sky_affect.editable=draft.fog_enabled
	syncing=false

func restore_defaults()->void:
	load_profile(restore_profile,true)

func has_changes()->bool:
	return draft!=initial or (restore_link and had_override)

func refresh_message() -> void:
	if mode_id.is_empty():
		scope.text=world_summary
		message.text="Apply updates this world." if has_changes() else "Drag to orbit   ·   Right-drag to pan   ·   Wheel to zoom"
	else:
		var source:=original_source
		if restore_link: source="Horror default" if mode_id=="horror" else "World lighting"
		elif draft!=initial: source="Mode only"
		match source:
			"World lighting": scope.text="Follows world lighting"
			"Horror default": scope.text="Horror default   ·   Dark lighting"
			_: scope.text="Mode only   ·   Independent lighting"
		scope.tooltip_text=scope.text
		message.text="Use for mode returns to Game Modes. Apply there to keep changes." if has_changes() else "Preview only. Edits here affect this mode."
	message.tooltip_text=message.text

func change(id:String,value:Variant) -> void:
	if syncing: return
	restore_link=false
	draft[id]=value
	draft=Profiles.validated(draft)
	if id in ["sky","fog_enabled"]: sync_fields()
	presets.select(0)
	refresh_message()
	preview_requested.emit(draft.duplicate(true))

func load_profile(profile:Dictionary,as_default:=false) -> void:
	restore_link=as_default and not mode_id.is_empty()
	draft=Profiles.validated(profile)
	sync_fields()
	match_preset()
	refresh_message()
	preview_requested.emit(draft.duplicate(true))

func reload_presets() -> void:
	presets.clear()
	presets.add_item("Current / custom")
	presets.set_item_metadata(0,"")
	for name in Profiles.BUILTINS:
		presets.add_item(name)
		presets.set_item_metadata(presets.item_count-1,"builtin:"+name)
	var custom:Dictionary=store.read_presets()
	var names:=custom.keys()
	names.sort()
	for name in names:
		presets.add_item(name+" (saved)")
		presets.set_item_metadata(presets.item_count-1,"user:"+name)
	match_preset()
	update_preset_actions()

func match_preset() -> void:
	presets.select(0)
	for i in range(1,presets.item_count):
		var id:String=presets.get_item_metadata(i)
		var data:Dictionary=Profiles.preset(id.trim_prefix("builtin:")) if id.begins_with("builtin:") else store.read_presets().get(id.trim_prefix("user:"),{})
		if data==draft: presets.select(i);break

func select_preset(index:int) -> void:
	if index<=0: return
	var id:String=presets.get_item_metadata(index)
	if id.begins_with("builtin:"):
		preset_name.text=""
		load_profile(Profiles.preset(id.trim_prefix("builtin:")))
	else:
		var name:=id.trim_prefix("user:")
		preset_name.text=name
		load_profile(store.read_presets().get(name,Profiles.defaults()))
	update_preset_actions()

func update_preset_actions() -> void:
	if not is_instance_valid(save_preset_button): return
	var name:=preset_name.text.strip_edges()
	var exists:bool=store.read_presets().has(name)
	save_preset_button.text="Update preset" if exists else "Save preset"
	save_preset_button.disabled=not Profiles.valid_name(name)
	delete_preset_button.disabled=not exists

func save_preset() -> void:
	var name:=preset_name.text.strip_edges()
	if not store.write_preset(name,draft):
		show_error("Could not save preset. Use a unique valid name; up to 16 saved presets.")
		return
	preset_name.text=name
	reload_presets()
	message.text="Preset saved locally. Apply to keep this atmosphere for the world." if mode_title.is_empty() else "Preset saved locally. Use for mode, then Apply in Game Modes."

func request_delete() -> void:
	deletion_name=preset_name.text.strip_edges()
	if not store.read_presets().has(deletion_name): return
	confirm_delete.dialog_text="Delete saved preset '"+deletion_name+"'? The world's current draft is not changed."
	confirm_delete.popup_centered()

func delete_preset() -> void:
	if store.delete_preset(deletion_name):
		preset_name.text=""
		reload_presets()
		message.text="Preset deleted. The world draft is unchanged."
	else: show_error("Could not delete the saved preset.")

func set_time(index:int) -> void:
	if index==0: return
	var source:=Profiles.preset(["","Golden Hour","Cloudy Day","Golden Hour","Horror Night"][index])
	if index==1:
		source.sun_elevation=8.0
		source.sun_azimuth=75.0
	elif index==2: source.sun_elevation=65.0;source.sun_azimuth=0.0
	elif index==3: source.sun_elevation=8.0
	for id in source:
		if not id.begins_with("fog_"): draft[id]=source[id]
	time_picker.select(0)
	load_profile(draft)

func show_error(text:String) -> void:
	message.text=text

func player_view() -> void:
	if not is_instance_valid(world): return
	var eyes:=world.get_node("Player/Eyes") as Camera3D
	camera.global_transform=eyes.global_transform
	camera.h_offset=0
	distance=maxf(8,bounds.size.length()*.1)
	target=camera.global_position-camera.global_basis.z*distance
	var offset:=camera.global_position-target
	pitch=asin(clampf(offset.y/distance,-1,1))
	yaw=atan2(offset.x,offset.z)
	camera.make_current()

func overview() -> void:
	target=bounds.get_center()
	pitch=.42;yaw=.35
	distance=maxf(8,bounds.size.length()*.85)
	update_camera()

func update_camera() -> void:
	camera.h_offset=distance*.13
	camera.position=target+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(target,Vector3.UP)
	camera.make_current()

func finish() -> void:
	if is_instance_valid(world):
		var eyes:=world.get_node_or_null("Player/Eyes") as Camera3D
		if eyes!=null and eyes.is_inside_tree(): eyes.make_current()

func _input(event:InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT: orbiting=false
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]: panning=false

func _unhandled_input(event:InputEvent) -> void:
	if is_instance_valid(confirm_delete) and confirm_delete.visible: return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT: orbiting=event.pressed
		if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]: panning=event.pressed
		if event.pressed and event.button_index==MOUSE_BUTTON_WHEEL_UP: distance=maxf(.5,distance*.84);update_camera()
		if event.pressed and event.button_index==MOUSE_BUTTON_WHEEL_DOWN: distance=minf(2000,distance*1.19);update_camera()
	elif event is InputEventMouseMotion:
		if orbiting:
			yaw-=event.relative.x*.008
			pitch=clampf(pitch+event.relative.y*.008,-.25,1.52)
			update_camera()
		elif panning:
			var right:=camera.global_basis.x
			var forward:=Vector3(camera.global_basis.z.x,0,camera.global_basis.z.z).normalized()
			target+=(-right*event.relative.x+forward*event.relative.y)*distance*.0018
			update_camera()
