extends RefCounted
## Editor-only UI theme, using the existing HANNES Studio R16 design tokens.
const BG:=Color("#192631")
const PANEL:=Color("#191f27")
const FIELD:=Color("#111d27")
const RAISED:=Color("#243340")
const HOVER:=Color("#314453")
const BORDER:=Color("#465c6e")
const TEXT:=Color("#e8edf2")
const MUTED:=Color("#9aa8b7")
const ACCENT:=Color("#8dc7a3")
const ON_ACCENT:=Color("#11261b")

static func surface(color: Color,edge:=BORDER,padding:=0,radius:=5) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=color
	style.border_color=edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left=padding
	style.content_margin_right=padding
	style.content_margin_top=5 if padding>0 else 0
	style.content_margin_bottom=5 if padding>0 else 0
	return style

static func create() -> Theme:
	var t:=Theme.new()
	t.default_font_size=15
	for type in ["Button","OptionButton","CheckButton","CheckBox","LineEdit","ItemList","Label","TabContainer","PopupMenu","Tree"]:
		t.set_color("font_color",type,TEXT)
		t.set_color("font_hover_color",type,TEXT)
		t.set_color("font_pressed_color",type,Color("#d5f4e3"))
		t.set_color("font_disabled_color",type,MUTED)
		t.set_color("font_focus_color",type,TEXT)
	for type in ["Button","OptionButton"]:
		t.set_stylebox("normal",type,surface(RAISED,BORDER,9))
		t.set_stylebox("hover",type,surface(HOVER,Color("#6b879e"),9))
		t.set_stylebox("pressed",type,surface(Color("#29453c"),Color("#74aa90"),9))
		t.set_stylebox("disabled",type,surface(PANEL,Color("#34404d"),9))
		var focus:=surface(Color.TRANSPARENT,ACCENT,9)
		focus.set_border_width_all(2)
		t.set_stylebox("focus",type,focus)
	t.set_stylebox("panel","PanelContainer",surface(BG))
	t.set_stylebox("panel","ItemList",surface(FIELD,BORDER,5))
	t.set_stylebox("selected","ItemList",surface(Color("#2d4b43"),Color("#74aa90"),3))
	t.set_stylebox("selected_focus","ItemList",surface(Color("#2d4b43"),ACCENT,3))
	t.set_stylebox("normal","LineEdit",surface(FIELD,BORDER,6))
	t.set_stylebox("read_only","LineEdit",surface(PANEL,BORDER,6))
	t.set_stylebox("focus","LineEdit",surface(Color.TRANSPARENT,ACCENT,6))
	t.set_color("font_placeholder_color","LineEdit",MUTED)
	t.set_color("caret_color","LineEdit",ACCENT)
	t.set_stylebox("panel","PopupMenu",surface(BG,BORDER,6))
	t.set_stylebox("hover","PopupMenu",surface(HOVER,BORDER,4))
	t.set_stylebox("panel","TabContainer",surface(FIELD,BORDER,10))
	t.set_stylebox("tab_selected","TabContainer",surface(Color("#29453c"),Color("#74aa90"),10))
	t.set_stylebox("tab_unselected","TabContainer",surface(RAISED,BORDER,10))
	t.set_stylebox("tab_hovered","TabContainer",surface(HOVER,BORDER,10))
	t.set_color("font_selected_color","TabContainer",Color("#d5f4e3"))
	t.set_color("font_unselected_color","TabContainer",MUTED)
	t.set_constant("separation","HBoxContainer",8)
	t.set_constant("separation","VBoxContainer",8)
	return t

static func primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal",surface(ACCENT,ACCENT,12))
	button.add_theme_stylebox_override("hover",surface(Color("#b6dfc3"),ACCENT,12))
	button.add_theme_stylebox_override("pressed",surface(Color("#74aa90"),ACCENT,12))
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(key,ON_ACCENT)

static func muted(label: Label) -> void:
	label.add_theme_color_override("font_color",MUTED)


## Editor action contract: a fixed footer outside the scrollable body.
## Context/reset actions on the left, dismiss and commit on the right.
static func action_row(parent:Node) -> HBoxContainer:
	var row:=HBoxContainer.new()
	row.name="EditorActions"
	row.size_flags_vertical=Control.SIZE_SHRINK_END
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	return row

static func action_spacer(row:HBoxContainer) -> void:
	var spacer:=Control.new()
	spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

static func action_button(row:HBoxContainer,caption:String,callback:Callable,is_primary:=false) -> Button:
	var b:=Button.new()
	b.text=caption
	b.custom_minimum_size.y=36
	b.pressed.connect(callback)
	row.add_child(b)
	if is_primary: primary(b)
	return b

## Full-width footer for the two 3D preview editors.
const FOOTER_TOP:=-62
const DOCK_BOTTOM:=-70
static func preview_footer(parent:Control) -> PanelContainer:
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",surface(BG))
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left=12
	panel.offset_right=-12
	panel.offset_top=FOOTER_TOP
	panel.offset_bottom=-8
	parent.add_child(panel)
	return panel
