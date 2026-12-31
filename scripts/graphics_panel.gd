extends PanelContainer
## Same panel conventions as the existing Game editors.
signal apply_requested(config:Dictionary)
signal close_requested
const Graphics=preload("res://scripts/graphics_settings.gd")
const UI=preload("res://scripts/studio_theme.gd")
var draft:Dictionary={}
var fields:Dictionary={}
var values:Dictionary={}
var upscaling:Label
var pixel_note:Label
var scope:Label
var message:Label
var apply_button:Button
var reset_button:Button
var cancel_button:Button
var syncing:=false
var native_vsync:=false

func configure(saved:Dictionary,can_vsync:bool) -> void:
	draft=saved.duplicate()
	native_vsync=can_vsync
	name="GraphicsPanel"
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left=148;offset_right=-148;offset_top=34;offset_bottom=-34
	theme=UI.create()
	add_theme_stylebox_override("panel",UI.surface(UI.BG))
	var margin:=MarginContainer.new()
	for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,18)
	add_child(margin)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	margin.add_child(column)
	var title:=Label.new()
	title.text="Graphics · "+("This browser" if OS.has_feature("web") else "This device")
	title.add_theme_font_size_override("font_size",22)
	column.add_child(title)
	scope=Label.new()
	scope.text="All worlds and modes on this device. Game World files and Godot exports exclude these settings."
	if OS.has_feature("web"): scope.text="All worlds and modes in this browser. Game World files and Godot exports exclude these settings."
	scope.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	scope.add_theme_color_override("font_color",UI.ACCENT)
	column.add_child(scope)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var inner:=VBoxContainer.new()
	inner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation",12)
	scroll.add_child(inner)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("v_separation",10)
	grid.add_theme_constant_override("h_separation",24)
	inner.add_child(grid)
	picker(grid,"Render scale","scale",Graphics.SCALES,["100% · Native","85% · Quality","75% · Balanced","67% · Performance","50% · Ultra performance"])
	caption(grid,"Upscaling")
	upscaling=Label.new()
	upscaling.name="Upscaling"
	grid.add_child(upscaling)
	picker(grid,"Anti-aliasing","msaa",Graphics.AA,["Off","MSAA 2×","MSAA 4×"])
	picker(grid,"Sun shadow quality","shadows",Graphics.SHADOWS,["Engine default","1024 · Low","2048 · Medium","4096 · High"])
	picker(grid,"FPS limit","fps",Graphics.LIMITS,["Unlimited","30 FPS","60 FPS","90 FPS","120 FPS","144 FPS","165 FPS","240 FPS"])
	if native_vsync:
		picker(grid,"VSync","vsync",Graphics.VSYNC,["Engine default","On","Off"])
	pixel_note=Label.new()
	pixel_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.muted(pixel_note)
	inner.add_child(pixel_note)
	var note:=Label.new()
	note.text="Shadow quality sets shadow resolution. The browser or display can also limit FPS."
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.muted(note)
	inner.add_child(note)
	message=Label.new()
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.hide()
	column.add_child(message)
	var buttons:=UI.action_row(column)
	reset_button=UI.action_button(buttons,"Reset to defaults",reset)
	UI.action_spacer(buttons)
	cancel_button=UI.action_button(buttons,"Cancel",func():close_requested.emit())
	apply_button=UI.action_button(buttons,"Apply locally",func():apply_requested.emit(draft.duplicate()),true)
	sync_fields()

func caption(grid:GridContainer,text:String) -> void:
	var label:=Label.new()
	label.text=text
	label.custom_minimum_size.y=36
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grid.add_child(label)

func picker(grid:GridContainer,label:String,key:String,options:Array,labels:Array) -> void:
	caption(grid,label)
	var field:=OptionButton.new()
	field.name=key
	field.custom_minimum_size=Vector2(220,36)
	field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for text in labels: field.add_item(text)
	fields[key]=field
	values[key]=options
	field.item_selected.connect(func(index:int):
		if not syncing:
			draft[key]=options[index]
			refresh_note())
	grid.add_child(field)

func sync_fields() -> void:
	syncing=true
	for key in fields: fields[key].select(values[key].find(draft[key]))
	syncing=false
	refresh_note()

func refresh_note() -> void:
	upscaling.text="Off · Native" if draft.scale==100 else "Bilinear · Compatibility"
	pixel_note.text="3D rendering uses approximately %d%% of native pixels. The interface stays at full resolution."%roundi(float(draft.scale*draft.scale)/100.0)

func reset() -> void:
	var old_vsync:Variant=draft.vsync
	draft=Graphics.defaults()
	if not native_vsync: draft.vsync=old_vsync
	sync_fields()

func show_error(text:String) -> void:
	message.text=text
	message.show()
