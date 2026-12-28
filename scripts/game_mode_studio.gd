extends PanelContainer
## Unified mode selection and transactional rule editor. Active missions can
## be switched or resumed, without editing their running rule snapshot.
signal close_requested
signal apply_requested(rules: Dictionary,play_mode: int)
signal atmosphere_requested(mode: String)
signal mode_requested(index: int)
const StudioTheme=preload("res://scripts/studio_theme.gd")
const Rules=preload("res://scripts/game_rules.gd")
const Profiles=preload("res://scripts/environment_profiles.gd")
var draft: Dictionary={}
var initial: Dictionary={}
var fields: Dictionary={}
var field_labels: Dictionary={}
var atmosphere_labels: Dictionary={}
var tabs: TabContainer
var message: Label
var apply_button: Button
var play_button: Button
var reset_button: Button
var cancel_button: Button
var free_play_button: Button
var active_mode:=0
var mission_finished:=false
var syncing:=false
var atmosphere_pickers:Dictionary={}
var atmosphere_buttons:Dictionary={}
var profile_store:RefCounted
var route_label:Label
var route_hint:Label
var fuse_toggle:CheckBox
var antenna_toggle:CheckBox
var swap_goals:Button
var hold_picker:OptionButton
var return_toggle:CheckBox


func configure(saved: Dictionary,world_name: String,store:RefCounted=null,running_mode:=0,finished:=false) -> void:
	active_mode=running_mode
	mission_finished=finished
	profile_store=store
	initial=Rules.validated(saved)
	draft=initial.duplicate(true)
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left=48
	offset_top=32
	offset_right=-48
	offset_bottom=-32
	theme=StudioTheme.create()
	add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG))
	var margin:=MarginContainer.new()
	for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,18)
	add_child(margin)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	margin.add_child(column)
	var title:=Label.new()
	title.text="Game Modes"
	title.add_theme_font_size_override("font_size",20)
	column.add_child(title)
	var world:=Label.new()
	world.text="World: "+world_name+("  ·  Free Play" if active_mode==0 else "  ·  Current mission: "+Rules.TITLES[active_mode-1])
	world.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	StudioTheme.muted(world)
	column.add_child(world)
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(tabs)
	for i in Rules.MODE_IDS.size():
		var mode: String=Rules.MODE_IDS[i]
		var scroll:=ScrollContainer.new()
		scroll.name=Rules.TITLES[i]
		scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		var inner:=VBoxContainer.new()
		inner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		inner.add_theme_constant_override("separation",10)
		scroll.add_child(inner)
		var mode_note:=Label.new()
		mode_note.text=Rules.GOALS[mode]
		mode_note.add_theme_font_size_override("font_size",18)
		mode_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(mode_note)
		if active_mode==0:
			var ambience_row:=HBoxContainer.new()
			inner.add_child(ambience_row)
			var atmosphere_label:=Label.new()
			atmosphere_label.text="Atmosphere"
			ambience_row.add_child(atmosphere_label)
			atmosphere_labels[mode]=atmosphere_label
			var picker:=OptionButton.new()
			picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			picker.custom_minimum_size=Vector2(220,36)
			picker.clip_text=true
			ambience_row.add_child(picker)
			atmosphere_pickers[mode]=picker
			picker.item_selected.connect(func(index:int): choose_atmosphere(mode,index))
			atmosphere_buttons[mode]=add_button(ambience_row,"Edit Atmosphere…",func(): atmosphere_requested.emit(mode))
			atmosphere_buttons[mode].tooltip_text="Open the live Environment for this mode, without starting a mission."
			refresh_atmosphere_picker(mode)
		if mode=="horror": build_route(inner,mode_note)
		var heading:=Label.new()
		heading.text="Mission settings" if active_mode==0 else "Saved mission settings"
		StudioTheme.muted(heading)
		inner.add_child(heading)
		var grid:=GridContainer.new()
		grid.columns=2
		grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation",24)
		grid.add_theme_constant_override("v_separation",8)
		inner.add_child(grid)
		fields[mode]={}
		field_labels[mode]={}
		for meta in Rules.FIELDS[mode]:
			var id: String=meta.id
			var caption:=Label.new()
			caption.text=meta.label
			caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			caption.custom_minimum_size.y=36
			grid.add_child(caption)
			field_labels[mode][id]=caption
			if active_mode!=0:
				var value:=Label.new()
				value.text=("On" if draft[mode][id] else "Off") if meta.default is bool else str(draft[mode][id])+(" "+meta.unit if not meta.unit.is_empty() else "")
				value.custom_minimum_size=Vector2(220,36)
				grid.add_child(value)
				continue
			if meta.default is bool:
				var toggle:=CheckButton.new()
				toggle.button_pressed=draft[mode][id]
				toggle.toggled.connect(func(value: bool): change(mode,id,value))
				grid.add_child(toggle)
				fields[mode][id]=toggle
			else:
				var number:=SpinBox.new()
				number.min_value=meta.min
				number.max_value=meta.max
				number.step=meta.step
				number.allow_greater=false
				number.allow_lesser=false
				number.update_on_text_changed=true
				number.value=draft[mode][id]
				number.custom_minimum_size=Vector2(220,36)
				number.suffix=meta.unit
				number.value_changed.connect(func(value: float): change(mode,id,int(value) if meta.default is int else value))
				grid.add_child(number)
				fields[mode][id]=number
		var note:=Label.new()
		note.text=Rules.NOTES[mode]
		note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		StudioTheme.muted(note)
		inner.add_child(note)
	message=Label.new()
	message.add_theme_color_override("font_color",Color("#b9d1de"))
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size.y=26
	column.add_child(message)
	var buttons:=StudioTheme.action_row(column)
	reset_button=StudioTheme.action_button(buttons,"Reset this mode",reset_mode)
	reset_button.visible=active_mode==0
	reset_button.tooltip_text="Restore the default rules and atmosphere for this mode only."
	free_play_button=StudioTheme.action_button(buttons,"Return to Free Play",func(): mode_requested.emit(0))
	free_play_button.visible=active_mode!=0
	StudioTheme.action_spacer(buttons)
	cancel_button=StudioTheme.action_button(buttons,"Cancel" if active_mode==0 else "Back",func(): close_requested.emit())
	apply_button=StudioTheme.action_button(buttons,"Apply",func(): apply_requested.emit(draft.duplicate(true),0))
	apply_button.visible=active_mode==0
	play_button=StudioTheme.action_button(buttons,"Play",play_selected,true)
	tabs.tab_changed.connect(func(_index: int): refresh_message())
	if active_mode>0: tabs.current_tab=active_mode-1
	refresh_message()

func build_route(parent:VBoxContainer,goal:Label) -> void:
	route_label=goal
	if active_mode==0:
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		parent.add_child(row)
		fuse_toggle=CheckBox.new()
		fuse_toggle.text="Find fuse"
		fuse_toggle.tooltip_text="Open the supply cabinet and take the fuse before using the relay."
		row.add_child(fuse_toggle)
		antenna_toggle=CheckBox.new()
		antenna_toggle.text="Link antenna"
		antenna_toggle.tooltip_text="Align a field antenna before activating the relay."
		row.add_child(antenna_toggle)
		swap_goals=add_button(row,"Swap order",func(): change("horror","antenna_first",not draft.horror.get("antenna_first",false)))
		swap_goals.tooltip_text="Swap the fuse and antenna in the route above."
		antenna_toggle.toggled.connect(func(on:bool): change("horror","link_antenna",on))
		hold_picker=OptionButton.new()
		hold_picker.custom_minimum_size=Vector2(185,34)
		for seconds in Rules.TRANSMISSION_SECONDS:
			hold_picker.add_item("Instant relay" if seconds==0 else "Transmit for %d s"%seconds)
		row.add_child(hold_picker)
		return_toggle=CheckBox.new()
		return_toggle.text="Return to extraction"
		return_toggle.tooltip_text="Turn off to finish at the relay."
		row.add_child(return_toggle)
		fuse_toggle.toggled.connect(func(on:bool): change("horror","require_fuse",on))
		hold_picker.item_selected.connect(func(i:int): change("horror","hold_seconds",Rules.TRANSMISSION_SECONDS[i]))
		return_toggle.toggled.connect(func(on:bool): change("horror","finish_at_relay",not on))
	route_hint=Label.new()
	route_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	StudioTheme.muted(route_hint)
	parent.add_child(route_hint)
	refresh_route()

func refresh_route() -> void:
	var rules:Dictionary=draft.horror
	var fuse:bool=rules.get("require_fuse",false)
	var seconds:int=rules.get("hold_seconds",0)
	var extract:bool=not rules.get("finish_at_relay",false)
	var antenna:bool=rules.get("link_antenna",false)
	var first:bool=rules.get("antenna_first",false)
	var steps:=PackedStringArray()
	if first: steps.append("Link antenna")
	if fuse: steps.append("Find fuse")
	if antenna and not first: steps.append("Link antenna")
	steps.append("Activate relay")
	if seconds>0: steps.append("Transmit for %d s"%seconds)
	steps.append("Return to extraction" if extract else "Finish at relay")
	route_label.text="  →  ".join(steps)
	route_hint.text="Stay within 5 m while transmitting. Aim the flashlight at the threat to stop it."
	route_hint.visible=seconds>0
	if active_mode!=0: return
	fuse_toggle.set_pressed_no_signal(fuse)
	antenna_toggle.set_pressed_no_signal(antenna)
	swap_goals.visible=fuse and antenna
	mark_label(antenna_toggle,antenna!=initial.horror.get("link_antenna",false))
	mark_label(swap_goals,first!=initial.horror.get("antenna_first",false))
	hold_picker.select(Rules.TRANSMISSION_SECONDS.find(seconds))
	return_toggle.set_pressed_no_signal(extract)
	mark_label(fuse_toggle,fuse!=initial.horror.get("require_fuse",false))
	mark_label(hold_picker,seconds!=initial.horror.get("hold_seconds",0))
	mark_label(return_toggle,extract==initial.horror.get("finish_at_relay",false))

func add_button(parent: Node,caption: String,action: Callable) -> Button:
	var button:=Button.new()
	button.text=caption
	button.custom_minimum_size=Vector2(0,36)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func play_selected() -> void:
	if active_mode!=0: mode_requested.emit(tabs.current_tab+1)
	else: apply_requested.emit(draft.duplicate(true),tabs.current_tab+1)

func change(mode: String,id: String,value: Variant) -> void:
	if syncing or active_mode!=0: return
	draft[mode][id]=value
	draft[mode]=Rules.validated_mode(mode,draft[mode])
	refresh_message()

func reset_mode() -> void:
	if active_mode!=0: return
	var mode: String=Rules.MODE_IDS[tabs.current_tab]
	draft[mode]=Rules.mode_defaults(mode)
	set_atmosphere(mode,null)
	syncing=true
	for id in fields[mode]:
		var field: Control=fields[mode][id]
		if field is CheckButton: field.button_pressed=draft[mode][id]
		else: field.value=draft[mode][id]
	syncing=false
	refresh_message()

func refresh_message() -> void:
	var mode: String=Rules.MODE_IDS[tabs.current_tab]
	var selected:=tabs.current_tab+1
	if active_mode!=0:
		play_button.text=("Replay" if mission_finished else "Resume") if selected==active_mode else "Play "+Rules.TITLES[tabs.current_tab]
		message.text="Return to Free Play to change mission rules or atmosphere."
		return
	refresh_route()
	var marked:=changed_modes()
	refresh_markers(marked)
	var title:String=Rules.TITLES[tabs.current_tab]
	play_button.text="Play "+title if marked.is_empty() else "Apply & Play"
	apply_button.disabled=marked.is_empty()
	apply_button.tooltip_text="Apply changes to all marked modes and stay in Free Play." if not marked.is_empty() else "No pending changes."
	play_button.tooltip_text="Start "+title+"." if marked.is_empty() else "Apply changes to all marked modes and start "+title+"."
	message.text=""
	if marked.size()>1:
		var summary:String=change_label(mode)+" changed. " if marked.has(mode) else ""
		message.text=summary+"Apply saves all marked modes. Apply & Play starts "+title+"."
	elif marked.size()==1:
		if not marked.has(mode):
			message.text="Apply saves changes to "+marked.values()[0]+". Apply & Play starts "+title+"."
		else:
			message.text=change_label(mode)+" changed. Apply to save for "+title+"."
	if mode=="action" and int(draft.action.enemy_limit)*int(draft.action.enemy_hits)>6+int(draft.action.start_reserve)+16:
		if not message.text.is_empty(): message.text+="\n"
		message.text+="Low ammunition even with both caches. Increase reserves or reduce enemies or hits."

func atmosphere_changed(mode:String) -> bool:
	var before:Variant=Rules.mode_atmosphere(initial,mode)
	var after:Variant=Rules.mode_atmosphere(draft,mode)
	return typeof(before)!=typeof(after) or before!=after

func change_label(mode:String) -> String:
	if not atmosphere_changed(mode): return "Rules"
	return "Rules and atmosphere" if draft[mode]!=initial[mode] else "Atmosphere"

func changed_modes() -> Dictionary:
	var marked:={}
	for i in Rules.MODE_IDS.size():
		var mode:String=Rules.MODE_IDS[i]
		var title:String=Rules.TITLES[i]
		if draft[mode]!=initial[mode] or atmosphere_changed(mode):
			marked[mode]=title
	return marked

func refresh_markers(marked:Dictionary) -> void:
	for i in Rules.MODE_IDS.size():
		var mode:String=Rules.MODE_IDS[i]
		tabs.set_tab_title(i,Rules.TITLES[i]+(" *" if marked.has(mode) else ""))
		tabs.get_tab_bar().set_tab_tooltip(i,change_label(mode)+" changed" if marked.has(mode) else "")
		mark_label(atmosphere_labels[mode],atmosphere_changed(mode))
		for id in fields[mode]:
			mark_label(field_labels[mode][id],draft[mode][id]!=initial[mode][id])

func mark_label(label:Control,changed:bool) -> void:
	if changed: label.add_theme_color_override("font_color",StudioTheme.ACCENT)
	else: label.remove_theme_color_override("font_color")

func show_error(text: String) -> void:
	message.text=text

# Preset entries are copied into the staged rules. Updating or deleting a named
# preset later does not silently change a previously authored mission.
func refresh_atmosphere_picker(mode:String) -> void:
	var picker:OptionButton=atmosphere_pickers[mode]
	var selected:Variant=Rules.mode_atmosphere(draft,mode)
	picker.clear()
	picker.add_item("Horror default (dark)" if mode=="horror" else "World atmosphere")
	picker.set_item_metadata(0,null)
	if mode=="horror":
		picker.add_item("World atmosphere (override darkness)")
		picker.set_item_metadata(picker.item_count-1,"world")
	for name in Profiles.BUILTINS:
		picker.add_item(name)
		picker.set_item_metadata(picker.item_count-1,Profiles.preset(name))
	if profile_store!=null:
		var saved:Dictionary=profile_store.read_presets()
		var names:Array=saved.keys()
		names.sort()
		for name in names:
			picker.add_item(str(name)+" (saved)")
			picker.set_item_metadata(picker.item_count-1,saved[name])
	for i in range(picker.item_count):
		var item:Variant=picker.get_item_metadata(i)
		if typeof(item)==typeof(selected) and item==selected:
			picker.select(i)
			return
	# Display an already authored custom profile; the separate Edit Atmosphere
	# button is the single route into the editor.
	if selected is Dictionary:
		picker.add_item("Custom atmosphere")
		picker.set_item_metadata(picker.item_count-1,selected)
		picker.select(picker.item_count-1)

func refresh_atmosphere_pickers() -> void:
	for mode in atmosphere_pickers: refresh_atmosphere_picker(mode)

func choose_atmosphere(mode:String,index:int) -> void:
	var picker:OptionButton=atmosphere_pickers[mode]
	if index<0 or index>=picker.item_count: return
	var choice:Variant=picker.get_item_metadata(index)
	set_atmosphere(mode,choice)

func set_atmosphere(mode:String,value:Variant) -> void:
	if active_mode!=0 or mode not in Rules.MODE_IDS: return
	var all:Dictionary=draft.get("atmospheres",{}).duplicate(true)
	if value==null: all.erase(mode)
	else:
		var clean:=Rules.validated_atmospheres({mode:value})
		if not clean.has(mode): return
		all[mode]=clean[mode]
	if all.is_empty(): draft.erase("atmospheres")
	else: draft["atmospheres"]=all
	refresh_atmosphere_picker(mode)
	if is_instance_valid(message): refresh_message()
