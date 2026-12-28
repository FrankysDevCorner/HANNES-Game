extends VBoxContainer
signal changed
const WorldScale=preload("res://scripts/world_scale.gd")
const StudioTheme=preload("res://scripts/studio_theme.gd")
var original_size:=Vector2.ZERO
var original_relief:=0.0
var scale_factor:=1.0
var height_factor:=1.0
var size_input: SpinBox
var height_input: SpinBox
var side_label: Label
var height_label: Label
var original_label: Label
var result_label: Label
var relief_label: Label
var reset_button: Button
var configuring:=false
var waiting:=false

func _ready() -> void:
	add_theme_constant_override("separation",8)
	var heading:=Label.new()
	heading.text="Imported terrain"
	heading.add_theme_font_size_override("font_size",19)
	add_child(heading)
	original_label=Label.new()
	StudioTheme.muted(original_label)
	add_child(original_label)
	side_label=Label.new()
	add_child(side_label)
	size_input=SpinBox.new()
	size_input.step=0.01
	size_input.suffix="m"
	size_input.value_changed.connect(update_size)
	add_child(size_input)
	result_label=Label.new()
	result_label.add_theme_color_override("font_color",StudioTheme.ACCENT)
	add_child(result_label)
	height_label=Label.new()
	height_label.text="Height relative to import (%)"
	add_child(height_label)
	height_input=SpinBox.new()
	height_input.step=1.0
	height_input.suffix="%"
	height_input.tooltip_text="100% keeps the imported height difference. 200% doubles it."
	height_input.value_changed.connect(update_height)
	add_child(height_input)
	relief_label=Label.new()
	relief_label.add_theme_color_override("font_color",StudioTheme.ACCENT)
	relief_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(relief_label)
	reset_button=Button.new()
	reset_button.text="Reset to imported size and height"
	reset_button.pressed.connect(reset_dimensions)
	add_child(reset_button)
	var help:=Label.new()
	help.text="Size changes the ground area. Height changes the difference between the lowest and highest points. Models keep their size."
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	StudioTheme.muted(help)
	add_child(help)

func configure(size: Vector2,factor: float,relief:=0.0,elevation:=1.0) -> void:
	configuring=true
	original_size=size
	original_relief=0.0 if relief<0.00001 else relief
	original_label.text="%.2f × %.2f m · %.2f m relief"%[size.x,size.y,relief]
	original_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	size_input.min_value=maxf(size.x,size.y)
	size_input.max_value=WorldScale.MAX_SIDE
	side_label.text="Longest side (m) · %s–1000"%String.num(size_input.min_value,2).trim_suffix(".0") if size_input.min_value<size_input.max_value else "Longest side (m) · Maximum reached"
	size_input.tooltip_text="From the imported %.2f m up to %.0f m. Change the original size in Studio to go smaller."%[size_input.min_value,size_input.max_value]
	size_input.set_value_no_signal(size_input.min_value*factor)
	height_input.min_value=WorldScale.MIN_HEIGHT_FACTOR*100.0
	height_input.max_value=WorldScale.max_height_factor(relief)*100.0
	height_label.text="Height relative to import (%%) · 25–%d"%int(height_input.max_value) if original_relief>0.0 else "Height relative to import (%)"
	height_input.set_value_no_signal(elevation*100.0)
	scale_factor=factor
	height_factor=elevation
	configuring=false
	set_waiting(waiting)
	refresh_result()

func update_size(value: float) -> void:
	if configuring: return
	var longest:=maxf(original_size.x,original_size.y)
	if longest<=0: return
	scale_factor=maxf(1.0,value/longest)
	refresh_result()
	changed.emit()

func update_height(value: float) -> void:
	if configuring: return
	height_factor=WorldScale.validated_height(value/100.0)
	refresh_result()
	changed.emit()

func reset_dimensions() -> void:
	size_input.set_value_no_signal(maxf(original_size.x,original_size.y))
	height_input.set_value_no_signal(100.0)
	scale_factor=1.0
	height_factor=1.0
	refresh_result()
	changed.emit()

func refresh_result() -> void:
	result_label.text="After Apply   %.2f × %.2f m"%[original_size.x*scale_factor,original_size.y*scale_factor]
	relief_label.text="Relief   %.2f → %.2f m"%[original_relief,original_relief*height_factor] if original_relief>0.0 else "Flat terrain · No height difference to scale."

func set_waiting(value: bool) -> void:
	waiting=value
	size_input.editable=not value and size_input.min_value<size_input.max_value
	height_input.editable=not value and original_relief>0.0
	reset_button.disabled=value
