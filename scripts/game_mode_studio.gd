extends PanelContainer
## Unified mode selection and transactional rule editor. Active missions can
## be switched or resumed, without editing their running rule snapshot.
signal designer_requested(mode:String)
var event_buttons:Dictionary={}
var zone_source:Callable
var event_panel:Control
var mode_page:VBoxContainer
var designer_buttons:Dictionary={}
var goal_labels:Dictionary={}
signal anchors_requested(mode:String)
var anchor_buttons:Dictionary={}
signal close_requested
signal apply_requested(rules: Dictionary,play_mode: int)
signal atmosphere_requested(mode: String)
signal mode_requested(index: int)
signal edit_requested(tab: int)
signal events_requested(tab:int)
const EventEditor=preload("res://scripts/event_editor.gd")
var edit_button:Button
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
var behavior:OptionButton
var behavior_label:Label
var behavior_note:Label
var route_label:Label
var route_hint:Label
var fuse_toggle:CheckBox
var antenna_toggle:CheckBox
var swap_goals:Button
var hold_picker:OptionButton
var return_toggle:CheckBox


var ending_picker:OptionButton
var ending_label:Label

# Keep the rule definitions and validation in GameRules. Only presentation
# belongs here. New fields stay visible unless explicitly grouped below.
const EXTRA_FIELDS:={
	"horror":["pickup_charge","enemy_speed","relay_distance"],
	"action":["enemy_speed","player_health","attack_damage","start_reserve"],
	"survival":["food_drain","water_drain"],
	"exploration":["survey_spread"],
	"ridge":["charge_cost","emp_seconds","drone_speed"]
}
const CONTROLS:={
	"horror":"E  Interact    ·    F  Flashlight    ·    R  Restart",
	"action":"Left click  Fire    ·    R  Reload    ·    T  Restart",
	"survival":"E  Interact    ·    Q  Eat    ·    F  Drink    ·    R  Restart",
	"exploration":"E  Record station    ·    M  Map    ·    R  Restart",
	"ridge":"Hold E  Mine    ·    E  Power uplink    ·    Q  EMP"
}
var more_buttons:Dictionary={}
var extra_sections:Dictionary={}
var objective_titles:Dictionary={}


func configure(saved: Dictionary,world_name: String,store:RefCounted=null,running_mode:=0,finished:=false) -> void:
	active_mode=running_mode
	mission_finished=finished
	profile_store=store
	initial=Rules.validated(saved)
	draft=initial.duplicate(true)
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(fit_viewport)
	fit_viewport()
	theme=StudioTheme.create()
	add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG))
	var margin:=MarginContainer.new()
	for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,18)
	add_child(margin)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	margin.add_child(column)
	mode_page=column
	var header:=HBoxContainer.new()
	column.add_child(header)
	var title:=Label.new()
	title.text="Game Modes"
	title.add_theme_font_size_override("font_size",20)
	header.add_child(title)
	var world:=Label.new()
	world.text="World: "+world_name+("  ·  Free Play" if active_mode==0 else "  ·  Current mission: "+Rules.TITLES[active_mode-1])
	world.tooltip_text=world.text
	world.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	StudioTheme.muted(world)
	world.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	world.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	world.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	header.add_child(world)
	tabs=TabContainer.new()
	var surface:=StudioTheme.surface(StudioTheme.FIELD,StudioTheme.BORDER,16)
	surface.content_margin_top=14
	surface.content_margin_bottom=12
	tabs.add_theme_stylebox_override("panel",surface)
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(tabs)
	for i in Rules.MODE_IDS.size():
		var mode: String=Rules.MODE_IDS[i]
		var scroll:=ScrollContainer.new()
		scroll.name=Rules.TITLES[i]
		scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		scroll.follow_focus=true
		var columns:=HBoxContainer.new()
		columns.add_theme_constant_override("separation",24)
		columns.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		scroll.add_child(columns)
		var brief:=mode_column(columns)
		var inner:=mode_column(columns)
		objective_titles[mode]=heading(brief,"Objective")
		var mode_note:=paragraph(brief,Rules.GOALS[mode])
		mode_note.add_theme_font_size_override("font_size",18)
		goal_labels[mode]=mode_note
		var keys:=paragraph(brief,CONTROLS[mode])
		StudioTheme.muted(keys)
		if active_mode==0: build_tools(brief,mode)
		else:
			var saved_events:Array=draft[mode].get("events",[])
			var events:=add_button(brief,event_title(saved_events),events_requested.emit.bind(i))
			events.tooltip_text="Edit events for this mode. You can cancel before ending the current run."
			event_buttons[mode]=events
			if not saved_events.is_empty():
				var lines:=PackedStringArray()
				for n in mini(saved_events.size(),2):
					lines.append(EventEditor.describe(saved_events[n],mode,n).replace("\n","  ·  "))
				if saved_events.size()>2: lines.append("+ %d more"%(saved_events.size()-2))
				paragraph(brief,"\n".join(lines))
			heading(brief,"Mission details")
			paragraph(brief,Rules.NOTES[mode])
		heading(inner,"Mission settings" if active_mode==0 else "Saved mission settings")
		if mode=="horror": build_route(inner,mode_note)
		if mode=="action": build_behavior(inner,mode_note)
		if mode=="ridge": build_ending(inner)
		var basic:=rule_grid(inner)
		var extra:=basic
		if active_mode==0:
			var more:=Button.new()
			more.text="More settings"
			more.custom_minimum_size.y=36
			inner.add_child(more)
			more.toggled.connect(func(_open:bool): toggle_extra(mode))
			more.toggle_mode=true
			more_buttons[mode]=more
			var section:=VBoxContainer.new()
			inner.add_child(section)
			extra_sections[mode]=section
			extra=rule_grid(section)
			var note:=paragraph(section,Rules.NOTES[mode])
			StudioTheme.muted(note)
			section.hide()
		fields[mode]={}
		field_labels[mode]={}
		for meta in Rules.FIELDS[mode]:
			var id: String=meta.id
			var grid:=extra if id in EXTRA_FIELDS[mode] else basic
			var caption:=Label.new()
			caption.text=meta.label
			caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			caption.custom_minimum_size.y=36
			grid.add_child(caption)
			field_labels[mode][id]=caption
			if active_mode!=0:
				var value:=Label.new()
				value.text=("On" if draft[mode][id] else "Off") if meta.default is bool else str(draft[mode][id])+(" "+meta.unit if not meta.unit.is_empty() else "")
				value.custom_minimum_size=Vector2(210,36)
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
				number.custom_minimum_size=Vector2(210,36)
				number.suffix=meta.unit
				number.value_changed.connect(func(value: float): change(mode,id,int(value) if meta.default is int else value))
				grid.add_child(number)
				fields[mode][id]=number
	message=Label.new()
	message.add_theme_color_override("font_color",Color("#b9d1de"))
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size.y=26
	column.add_child(message)
	var buttons:=StudioTheme.action_row(column)
	reset_button=StudioTheme.action_button(buttons,"Reset this mode",reset_mode)
	reset_button.visible=active_mode==0
	reset_button.tooltip_text="Restore automatic placement, default mission, events, rules and atmosphere for this mode only."
	free_play_button=StudioTheme.action_button(buttons,"Return to Free Play",func(): mode_requested.emit(0))
	free_play_button.visible=active_mode!=0
	if active_mode!=0:
		edit_button=StudioTheme.action_button(buttons,"Edit settings…",func(): edit_requested.emit(tabs.current_tab))
		edit_button.tooltip_text="End the current run and open settings for the selected mode."
	StudioTheme.action_spacer(buttons)
	cancel_button=StudioTheme.action_button(buttons,"Cancel" if active_mode==0 else "Back",func(): close_requested.emit())
	apply_button=StudioTheme.action_button(buttons,"Apply",func(): apply_requested.emit(draft.duplicate(true),0))
	apply_button.visible=active_mode==0
	play_button=StudioTheme.action_button(buttons,"Play",play_selected,true)
	tabs.tab_changed.connect(func(_index: int): refresh_message())
	if active_mode>0: tabs.current_tab=active_mode-1
	refresh_message()

func fit_viewport()->void:
	var size_px:=get_viewport_rect().size
	offset_left=clampf((size_px.x-992)*0.5,12,48)
	offset_top=clampf((size_px.y-552)*0.5,12,32)
	offset_right=-offset_left
	offset_bottom=-offset_top

func mode_column(parent:Control)->VBoxContainer:
	var box:=VBoxContainer.new()
	box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation",10)
	parent.add_child(box)
	return box

func heading(parent:Control,caption:String)->Label:
	var label:=Label.new()
	label.text=caption
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_color_override("font_color",StudioTheme.ACCENT)
	parent.add_child(label)
	return label

func paragraph(parent:Control,caption:String)->Label:
	var label:=Label.new()
	label.text=caption
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func rule_grid(parent:Control)->GridContainer:
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",6)
	parent.add_child(grid)
	return grid

func build_tools(parent:Control,mode:String)->void:
	parent.add_child(HSeparator.new())
	atmosphere_labels[mode]=heading(parent,"Atmosphere")
	var ambience:=HBoxContainer.new()
	parent.add_child(ambience)
	var picker:=OptionButton.new()
	picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	picker.custom_minimum_size=Vector2(120,36)
	picker.fit_to_longest_item=false
	picker.clip_text=true
	ambience.add_child(picker)
	atmosphere_pickers[mode]=picker
	picker.item_selected.connect(func(index:int): choose_atmosphere(mode,index))
	atmosphere_buttons[mode]=add_button(ambience,"Edit Atmosphere…",func(): atmosphere_requested.emit(mode))
	atmosphere_buttons[mode].tooltip_text="Preview and edit the lighting for this mode."
	refresh_atmosphere_picker(mode)
	heading(parent,"Mission tools")
	var tools:=HBoxContainer.new()
	parent.add_child(tools)
	var designer:=add_button(tools,"Mission Designer…",func(): designer_requested.emit(mode))
	designer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	designer.tooltip_text="Choose objectives and set their order."
	designer_buttons[mode]=designer
	var anchors:=add_button(tools,"Gameplay Anchors…",func(): anchors_requested.emit(mode))
	anchors.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	anchors.tooltip_text="Place the player, supplies and mission points on the map."
	anchor_buttons[mode]=anchors
	var hints:=HBoxContainer.new()
	parent.add_child(hints)
	for tip in ["Set objectives and their order","Place the player and mission items"]:
		var hint:=paragraph(hints,tip)
		hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size",14)
		StudioTheme.muted(hint)

	var events:=add_button(parent,"World Events…",open_events.bind(mode))
	events.tooltip_text="Connect a generator or switch to a gate or lamp. Add fog, lighting or messages."
	event_buttons[mode]=events

func event_title(items:Array)->String:
	return "World Events"+(" (%d)"%items.size() if not items.is_empty() else "")+"…"

func open_events(mode:String)->void:
	if active_mode!=0 or event_panel!=null: return
	mode_page.hide()
	event_panel=EventEditor.new()
	mode_page.get_parent().add_child(event_panel)
	event_panel.configure(mode,Rules.TITLES[Rules.MODE_IDS.find(mode)],draft[mode].get("events",[]),zone_source,not changed_modes().is_empty())
	event_panel.close_requested.connect(func(): close_requested.emit())
	event_panel.accepted.connect(close_events.bind(true))
	event_panel.play_requested.connect(play_events)

func play_events()->void:
	if event_panel==null or event_panel.play_button.disabled: return
	if event_panel.has_changes(): close_events(true)
	else: close_events()
	if event_panel==null: play_selected()

func close_events(accept:=false)->void:
	if event_panel==null: return
	var mode:String=event_panel.mode
	if accept:
		if event_panel.accept_button.disabled: return
		change(mode,"events",event_panel.draft.duplicate(true))
	event_panel.hide()
	event_panel.queue_free()
	event_panel=null
	mode_page.show()
	event_buttons[mode].grab_focus()

func toggle_extra(mode:String)->void:
	var button:Button=more_buttons[mode]
	var section:Control=extra_sections[mode]
	section.visible=button.button_pressed
	refresh_extra(mode)
	if section.visible: reveal_extra.call_deferred(mode)

func reveal_extra(mode:String)->void:
	if not is_inside_tree(): return
	await get_tree().process_frame
	if not is_inside_tree() or not extra_sections[mode].is_visible_in_tree(): return
	var scroll:=tabs.get_tab_control(Rules.MODE_IDS.find(mode)) as ScrollContainer
	scroll.ensure_control_visible(extra_sections[mode])

func refresh_extra(mode:String)->void:
	var button:Button=more_buttons[mode]
	var changed:=false
	for key in EXTRA_FIELDS[mode]:
		if draft[mode][key]!=initial[mode][key]: changed=true
	button.text=("Fewer settings" if button.button_pressed else "More settings")+(" *" if changed else "")
	mark_label(button,changed)

func build_ending(parent:Control)->void:
	var row:=HBoxContainer.new()
	parent.add_child(row)
	ending_label=Label.new()
	ending_label.text="Mission ending"
	ending_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(ending_label)
	ending_picker=OptionButton.new()
	ending_picker.custom_minimum_size=Vector2(210,36)
	ending_picker.disabled=active_mode!=0
	ending_picker.tooltip_text="Shuttle pickup defaults to your start. Move it in Gameplay Anchors."
	for seconds in Rules.SHUTTLE_TIMES:
		ending_picker.add_item("Finish on objective" if seconds==0 else "Shuttle pickup  ·  %d s"%seconds)
	ending_picker.item_selected.connect(func(i:int): change("ridge","rescue_seconds",Rules.SHUTTLE_TIMES[i]))
	row.add_child(ending_picker)

func refresh_ending()->void:
	var duration:int=draft.ridge.get("rescue_seconds",0)
	ending_picker.select(Rules.SHUTTLE_TIMES.find(duration))
	mark_label(ending_label,duration!=initial.ridge.get("rescue_seconds",0))
	if draft.ridge.has("sequence"):
		goal_labels.ridge.text=mission_summary("ridge")
	elif draft.ridge.drone_count==0:
		goal_labels.ridge.text="Mine gold crystals and power the uplinks. No drones patrol this mission."
	else:
		goal_labels.ridge.text=Rules.GOALS.ridge
	if duration>0:
		var place:="the pinned pickup" if draft.ridge.get("anchors",{}).has("extraction") else "your start"
		goal_labels.ridge.text+=" Then hold the cyan ring at %s for %d s."%[place,duration]

func build_behavior(parent:Control,note:Label)->void:
	behavior_note=note
	var row:=HBoxContainer.new()
	parent.add_child(row)
	behavior_label=Label.new()
	behavior_label.text="Zombie behavior"
	behavior_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(behavior_label)
	behavior=OptionButton.new()
	behavior.custom_minimum_size=Vector2(210,36)
	behavior.add_item("Classic")
	behavior.add_item("Sight & Sound")
	behavior.disabled=active_mode!=0
	behavior.item_selected.connect(func(index:int): change("action","senses",index==1))
	row.add_child(behavior)
	refresh_behavior()

func refresh_behavior()->void:
	var senses:bool=draft.action.get("senses",false)
	behavior.select(1 if senses else 0)
	mark_label(behavior_label,senses!=initial.action.get("senses",false))
	behavior_note.text="Clear the area. Zombies patrol, follow noise and lose sight of you behind cover. Dodge when they wind up." if senses else Rules.GOALS.action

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
		for checkbox in [fuse_toggle,antenna_toggle]:
			checkbox.custom_minimum_size=Vector2(148,36)
		swap_goals=add_button(row,"Swap order",func(): change("horror","antenna_first",not draft.horror.get("antenna_first",false)))
		swap_goals.tooltip_text="Swap the fuse and antenna in the route above."
		antenna_toggle.toggled.connect(func(on:bool): change("horror","link_antenna",on))
		row=HBoxContainer.new()
		parent.add_child(row)
		hold_picker=OptionButton.new()
		hold_picker.custom_minimum_size=Vector2(210,36)
		for seconds in Rules.TRANSMISSION_SECONDS:
			hold_picker.add_item("Instant relay" if seconds==0 else "Transmit for %d s"%seconds)
		row.add_child(hold_picker)
		return_toggle=CheckBox.new()
		return_toggle.text="Return to extraction"
		return_toggle.tooltip_text="Turn off to finish at the relay."
		return_toggle.custom_minimum_size=Vector2(212,36)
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
	route_label.text="  >  ".join(steps)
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
	var proposed:Dictionary=draft[mode].duplicate(true)
	proposed[id]=value
	var clean:=Rules.validated_mode(mode,proposed)
	if id!="sequence" and proposed.has("sequence") and not clean.has("sequence"):
		if fields[mode].has(id):
			syncing=true
			fields[mode][id].value=draft[mode][id]
			syncing=false
		refresh_message()
		show_error("Your mission uses this setting. Edit the affected steps or choose Use default in Mission Designer first.")
		return
	draft[mode]=clean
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
	refresh_route()
	refresh_behavior()
	refresh_ending()
	for id in Rules.MODE_IDS:
		objective_titles[id].text="Mission route" if id=="horror" else "Objective"
		if draft[id].has("sequence"):
			var count:int=draft[id].sequence.size()
			objective_titles[id].text="Mission route  ·  %d steps"%count if count>1 else "Mission route  ·  1 step"
		elif id in ["survival","exploration"]:
			goal_labels[id].text=Rules.GOALS[id]
		if id!="ridge" and draft[id].has("sequence"): goal_labels[id].text=mission_summary(id)
	if active_mode!=0:
		play_button.text=("Replay" if mission_finished else "Resume") if selected==active_mode else "Play "+Rules.TITLES[tabs.current_tab]
		edit_button.text="Edit "+Rules.TITLES[tabs.current_tab]+"…"
		message.text="Editing ends the current run. Your settings and world are kept."
		return
	for id in Rules.MODE_IDS:
		var events:Array=draft[id].get("events",[])
		event_buttons[id].text=event_title(events)
		mark_label(event_buttons[id],events!=initial[id].get("events",[]))
		designer_buttons[id].text="Mission Designer"+(" (%d)"%draft[id].sequence.size() if draft[id].has("sequence") else "")+"…"
		mark_label(designer_buttons[id],draft[id].get("sequence",[])!=initial[id].get("sequence",[]))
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

func mission_summary(mode:String)->String:
	var catalog:=Rules.Steps.catalog(mode,draft[mode])
	var names:=PackedStringArray()
	for token in draft[mode].sequence: names.append(catalog[token].name)
	return "  >  ".join(names)

func change_label(mode:String) -> String:
	if initial[mode].get("events",[])!=draft[mode].get("events",[]): return "Mode settings and events" if atmosphere_changed(mode) else "World Events"
	if initial[mode].get("sequence",[])!=draft[mode].get("sequence",[]): return "Mission settings"
	if initial[mode].get("anchors",{})!=draft[mode].get("anchors",{}):
		var a:Dictionary=initial[mode].duplicate()
		var b:Dictionary=draft[mode].duplicate()
		a.erase("anchors")
		b.erase("anchors")
		return "Gameplay anchors" if a==b and not atmosphere_changed(mode) else "Mode settings and anchors"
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
		var count:int=draft[mode].get("anchors",{}).size()
		anchor_buttons[mode].text="Gameplay Anchors"+(" (%d)"%count if count else "")+"…"
		mark_label(anchor_buttons[mode],initial[mode].get("anchors",{})!=draft[mode].get("anchors",{}))
		var atmosphere_changed_here:=atmosphere_changed(mode)
		var source:=Rules.atmosphere_source(draft,mode)
		atmosphere_labels[mode].text="Atmosphere   ·   "+source+(" *" if atmosphere_changed_here else "")
		atmosphere_labels[mode].tooltip_text="Edits to world lighting also affect this mode." if source=="World lighting" else ("Uses the built-in dark profile." if source=="Horror default" else "This mode keeps its own lighting when the world changes.")
		refresh_extra(mode)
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
