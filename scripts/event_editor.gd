extends VBoxContainer
## Child draft. Closing this editor never commits other Game Modes changes.
signal accepted
signal play_requested
const Placement=preload("res://scripts/object_placement.gd")
var source_data:Dictionary={}
var quick_button:Button
var generator_button:Button
var switch_button:Button
var play_button:Button
var machine:VBoxContainer
var driver:OptionButton
var output:OptionButton
var rotate:Button
var device_help:Label
var count_label:Label
var undo_button:Button
var removed:Dictionary={}
var other_edits:=false
var fit_button:Button
signal close_requested
const Events=preload("res://scripts/world_events.gd")
const UI=preload("res://scripts/studio_theme.gd")
const TRIGGERS:=["time","near","action","enter","exit"]
var map_source:Callable
var zone_map:Control
var list_page:VBoxContainer
var zone_page:VBoxContainer
var zone_hint:Label
var zone_button:Button
var exit_button:Button
var value_title:Label
var mode_title:String
var mode:String
var initial:Array
var draft:Array
var selected:=-1
var rows:VBoxContainer
var list_scroll:ScrollContainer
var detail:VBoxContainer
var blank:VBoxContainer
var add_button:Button
var example_button:Button
var remove_button:Button
var accept_button:Button
var cancel_button:Button
var trigger:OptionButton
var effect:OptionButton
var amount:SpinBox
var fog_row:HBoxContainer
var fog_preset:OptionButton
var fog_density:SpinBox
var fog_seconds:SpinBox
var note:LineEdit
var hint:Label
var status:Label
var syncing:=false

func caption(parent:Control,text:String,size:=16,color:=UI.TEXT)->Label:
	var label:=Label.new()
	label.text=text
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func paragraph(parent:Control,text:String)->Label:
	var label:=caption(parent,text,15,UI.MUTED)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return label

func button(parent:Control,text:String,callback:Callable)->Button:
	var b:=Button.new()
	b.text=text
	b.custom_minimum_size.y=36
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func picker(parent:Control,items:Array,callback:Callable)->OptionButton:
	var box:=OptionButton.new()
	box.custom_minimum_size.y=36
	box.size_flags_horizontal=SIZE_EXPAND_FILL
	box.fit_to_longest_item=false
	for text in items: box.add_item(text)
	box.item_selected.connect(callback)
	parent.add_child(box)
	return box

func configure(id:String,title:String,saved:Array,source:=Callable(),pending:=false)->void:
	other_edits=pending
	map_source=source
	mode=id
	mode_title=title
	initial=saved.duplicate(true)
	draft=initial.duplicate(true)
	add_theme_constant_override("separation",10)
	var header:=HBoxContainer.new()
	add_child(header)
	caption(header,"World Events",22).size_flags_horizontal=SIZE_EXPAND_FILL
	caption(header,title,17,UI.ACCENT)
	var columns:=HBoxContainer.new()
	columns.size_flags_vertical=SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",20)
	add_child(columns)
	var left:=VBoxContainer.new()
	left.size_flags_horizontal=SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio=.64
	left.add_theme_constant_override("separation",9)
	columns.add_child(left)
	list_page=left
	var toolbar:=HBoxContainer.new()
	left.add_child(toolbar)
	count_label=caption(toolbar,"",17,UI.ACCENT)
	count_label.size_flags_horizontal=SIZE_EXPAND_FILL
	quick_button=button(toolbar,"+ New event",quick_start)
	list_scroll=ScrollContainer.new()
	list_scroll.size_flags_vertical=SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.follow_focus=true
	left.add_child(list_scroll)
	rows=VBoxContainer.new()
	rows.size_flags_horizontal=SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",7)
	list_scroll.add_child(rows)
	paragraph(left,"Each event runs once. Restart the mission to reset it.")
	var panel:=PanelContainer.new()
	panel.size_flags_horizontal=SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel",UI.surface(UI.FIELD,UI.BORDER,16))
	columns.add_child(panel)
	var content:=VBoxContainer.new()
	content.add_theme_constant_override("separation",8)
	panel.add_child(content)
	blank=VBoxContainer.new()
	blank.alignment=BoxContainer.ALIGNMENT_CENTER
	blank.add_theme_constant_override("separation",14)
	blank.size_flags_vertical=SIZE_EXPAND_FILL
	content.add_child(blank)
	caption(blank,"What should happen?",20,UI.ACCENT)
	paragraph(blank,"Choose an example or create your own event.")
	generator_button=button(blank,"Generator opens a gate",add_device.bind("generator","gate"))
	UI.primary(generator_button)
	switch_button=button(blank,"Switch turns on a lamp",add_device.bind("switch","lamp"))
	example_button=button(blank,"Fog, then a beacon  (2 events)",example)
	zone_button=button(blank,"Fog when entering an area",add_zone)
	add_button=button(blank,"Custom event…",add_event)
	blank.add_theme_constant_override("separation",10)
	build_machine(content)
	detail=VBoxContainer.new()
	detail.add_theme_constant_override("separation",8)
	content.add_child(detail)
	var when:=HBoxContainer.new()
	detail.add_child(when)
	caption(when,"When",16,UI.ACCENT).custom_minimum_size.x=58
	trigger=picker(when,["After a delay","Near "+Events.PLACES[id],Events.ACTIONS[id],"Enter an area","Leave an area"],change_trigger)
	value_title=caption(when,"",15,UI.MUTED)
	amount=SpinBox.new()
	amount.custom_minimum_size.x=110
	amount.update_on_text_changed=true
	amount.value_changed.connect(change_value)
	when.add_child(amount)
	var then:=HBoxContainer.new()
	detail.add_child(then)
	caption(then,"Then",16,UI.ACCENT).custom_minimum_size.x=58
	effect=picker(then,Events.EFFECTS.values(),change_effect)
	fog_row=HBoxContainer.new()
	detail.add_child(fog_row)
	caption(fog_row,"Fog",16,UI.ACCENT).custom_minimum_size.x=58
	fog_preset=picker(fog_row,["Auto"]+Events.FOG_PRESETS.keys()+["Custom"],choose_fog)
	fog_preset.set_item_disabled(4,true)
	fog_preset.tooltip_text="Auto keeps the original fog. Choose a preset or edit the density."
	fog_density=fog_number("Density",100)
	fog_density.suffix="%"
	fog_seconds=fog_number("Fade in",30)
	fog_seconds.suffix="s"
	hint=paragraph(detail,"")
	note=LineEdit.new()
	note.max_length=Events.MAX_TEXT
	note.custom_minimum_size.y=36
	note.text_changed.connect(change_text)
	note.tooltip_text="Shown for four seconds. Up to 64 characters."
	detail.add_child(note)
	zone_page=VBoxContainer.new()
	zone_page.size_flags_vertical=SIZE_EXPAND_FILL
	zone_page.add_theme_constant_override("separation",6)
	content.add_child(zone_page)
	zone_map=preload("res://scripts/event_zone_map.gd").new()
	zone_map.size_flags_vertical=SIZE_EXPAND_FILL
	zone_map.placed.connect(place_zone)
	zone_map.outside.connect(func(): zone_hint.text="Click inside the terrain to place the area.")
	zone_page.add_child(zone_map)
	var hint_row:=HBoxContainer.new()
	zone_page.add_child(hint_row)
	zone_hint=paragraph(hint_row,"")
	zone_hint.size_flags_horizontal=SIZE_EXPAND_FILL
	zone_hint.tooltip_text="S marks the start. Use the wheel to zoom and drag with the right mouse button to pan."
	rotate=button(hint_row,"Rotate gate",rotate_gate)
	rotate.tooltip_text="Turn the gate by 45 degrees."
	exit_button=button(hint_row,"Add exit",copy_exit)
	exit_button.tooltip_text="Add an event to restore the scene when you leave this area."
	fit_button=button(hint_row,"Fit map",zone_map.fit)
	status=caption(self,"",15,UI.MUTED)
	status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var actions:=UI.action_row(self)
	remove_button=UI.action_button(actions,"Remove event",remove_event)
	undo_button=UI.action_button(actions,"Undo removal",undo_remove)
	UI.action_spacer(actions)
	cancel_button=UI.action_button(actions,"Cancel",func(): close_requested.emit())
	accept_button=UI.action_button(actions,"Done",func(): accepted.emit())
	accept_button.tooltip_text="Keep these events in the Game Modes draft."
	play_button=UI.action_button(actions,"Apply & Play",func(): play_requested.emit(),true)
	play_button.tooltip_text="Apply all Game Modes edits and start this mode."
	rebuild(0)

func build_machine(parent:Control)->void:
	machine=VBoxContainer.new()
	machine.add_theme_constant_override("separation",8)
	parent.add_child(machine)
	device_help=paragraph(machine,"")
	device_help.add_theme_color_override("font_color",UI.ACCENT)
	device_help.add_theme_font_size_override("font_size",17)
	var row:=HBoxContainer.new()
	machine.add_child(row)
	caption(row,"Use ",16,UI.TEXT)
	driver=picker(row,["Generator","Switch"],change_driver)
	caption(row,"  to  ",16,UI.TEXT)
	output=picker(row,["Open gate","Turn on lamp"],change_output)

func prepare_map()->void:
	if source_data.is_empty() and map_source.is_valid():
		source_data=map_source.call(mode)
		zone_map.load_terrain(source_data,mode)

func quick_start()->void:
	if draft.size()<Events.LIMIT: select_event(-1)

func add_device(kind:String,action:String)->void:
	if draft.size()>=Events.LIMIT: return
	prepare_map()
	var rule:Dictionary={}
	if not source_data.is_empty():
		rule=Placement.suggest(mode,source_data.layout,source_data.ground,draft,kind,action)
	if rule.is_empty():
		status.text="No clear space nearby. Move the player start or remove a pair."
		status.add_theme_color_override("font_color",Color("#ffb78d"))
		return
	draft.append(rule)
	rebuild(draft.size()-1)

func change_driver(index:int)->void:
	draft[selected].trigger=Events.DEVICES[index]
	refresh()

func change_output(index:int)->void:
	draft[selected].effect=Events.OUTPUTS[index]
	refresh()

func rotate_gate()->void:
	draft[selected].angle=(draft[selected].angle+45)%360
	refresh()

func refresh_machine(rule:Dictionary)->void:
	device_help.text="Press E at %s %02d to "%[rule.trigger.capitalize(),selected+1]+("open Gate" if rule.effect=="gate" else "turn on Lamp")+" %02d."%(selected+1)
	driver.select(Events.DEVICES.find(rule.trigger))
	output.select(Events.OUTPUTS.find(rule.effect))
	rotate.visible=rule.effect=="gate"
	exit_button.hide()
	zone_map.queue_redraw()
	zone_hint.text="Drag a marker to move it. S marks the start."

func has_changes()->bool:
	return draft!=initial

func example()->void:
	if draft.size()+2>Events.LIMIT: return
	draft.append_array([Events.make_rule("time","mist",3,"Visibility dropping"),Events.make_rule("action","power",0,"Beacon online")])
	rebuild(draft.size()-2)

func add_event()->void:
	if draft.size()>=Events.LIMIT: return
	draft.append(Events.make_rule())
	rebuild(draft.size()-1)

func add_zone()->void:
	if draft.size()>=Events.LIMIT: return
	draft.append(Events.make_rule("enter","mist",5))
	rebuild(draft.size()-1)

func copy_exit()->void:
	if selected<0 or draft.size()>=Events.LIMIT: return
	var rule:Dictionary=draft[selected]
	if rule.trigger!="enter" or not rule.has("center"): return
	var other:=Events.make_rule("exit","restore",rule.value)
	other.center=rule.center.duplicate()
	draft.append(other)
	rebuild(draft.size()-1)

func show_list()->void:
	zone_page.hide()
	list_page.show()
	reveal_selection.call_deferred()

func show_zone()->void:
	zone_page.show()
	prepare_map()
	zone_map.display(draft,selected)

func place_zone(uv:Array)->void:
	if selected<0 or not zone_page.visible or not Events.valid_center(uv): return
	if draft[selected].trigger in Events.DEVICES:
		draft[selected][zone_map.moving]=uv.duplicate()
	else: draft[selected].center=uv.duplicate()
	refresh()

func remove_event()->void:
	if selected<0: return
	removed={"index":selected,"rule":draft[selected]}
	draft.remove_at(selected)
	rebuild(mini(selected,draft.size()-1))

func undo_remove()->void:
	if removed.is_empty() or draft.size()>=Events.LIMIT: return
	var index:=mini(removed.index,draft.size())
	draft.insert(index,removed.rule)
	removed.clear()
	rebuild(index)

func rebuild(index:int)->void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	add_button.disabled=draft.size()>=Events.LIMIT
	zone_button.disabled=add_button.disabled
	quick_button.disabled=add_button.disabled
	generator_button.disabled=add_button.disabled
	switch_button.disabled=add_button.disabled
	example_button.disabled=draft.size()+2>Events.LIMIT
	count_label.text="%d / %d events"%[draft.size(),Events.LIMIT]
	quick_button.visible=not draft.is_empty()
	undo_button.visible=not removed.is_empty() and not add_button.disabled
	if draft.is_empty():
		caption(rows,"Try the generator",19,UI.ACCENT)
		paragraph(rows,"1. Choose Generator opens a gate. Both objects will be placed for you.")
		paragraph(rows,"2. Choose Apply & Play.")
		paragraph(rows,"3. Walk up to the generator and press E. The gate opens.")
	for i in draft.size():
		var b:=button(rows,"",select_event.bind(i))
		b.toggle_mode=true
		b.custom_minimum_size.y=62
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text=true
		b.add_theme_stylebox_override("pressed",UI.surface(UI.HOVER,UI.ACCENT,8))
		b.add_theme_color_override("font_pressed_color",UI.ACCENT)
	select_event(index)

func select_event(i:int)->void:
	selected=-1 if draft.is_empty() else i
	blank.visible=selected<0
	var device:bool=selected>=0 and draft[selected].trigger in Events.DEVICES
	detail.visible=selected>=0 and not device
	machine.visible=device
	remove_button.visible=selected>=0
	reveal_selection.call_deferred()
	if selected>=0 and not device:
		var rule:Dictionary=draft[selected]
		syncing=true
		trigger.select(TRIGGERS.find(rule.trigger))
		effect.select(Events.EFFECTS.keys().find(rule.effect))
		note.text=rule.text
		sync_amount(rule)
		syncing=false
	if device:
		show_zone()
		zone_map.frame_pair(draft[selected])
	elif selected>=0 and draft[selected].trigger in Events.ZONES:
		show_zone()
		zone_map.fit()
	else: show_list()
	refresh()

func reveal_selection()->void:
	if list_page.is_visible_in_tree() and selected>=0 and selected<rows.get_child_count():
		list_scroll.ensure_control_visible(rows.get_child(selected))

func sync_amount(rule:Dictionary)->void:
	amount.visible=rule.trigger!="action"
	amount.min_value=1
	var zone:bool=rule.trigger in Events.ZONES
	value_title.text="Radius" if zone else ""
	value_title.visible=zone
	amount.max_value=Events.MAX_RADIUS if zone else (600 if rule.trigger=="time" else 50)
	amount.suffix="s" if rule.trigger=="time" else "m"
	if amount.visible: amount.value=rule.value

func change_trigger(i:int)->void:
	if syncing: return
	var rule:Dictionary=draft[selected]
	if rule.trigger==TRIGGERS[i]: return
	var was_zone:bool=rule.trigger in Events.ZONES
	rule.trigger=TRIGGERS[i]
	if rule.trigger not in Events.ZONES:
		rule.erase("center")
		rule.value=[3,8,0][i]
		show_list()
	else:
		if not was_zone: rule.value=5
		show_zone()
	syncing=true
	sync_amount(rule)
	syncing=false
	refresh()

func change_value(value:float)->void:
	if syncing: return
	draft[selected].value=int(value)
	refresh()

func fog_number(title:String,limit:int)->SpinBox:
	caption(fog_row,title,15,UI.MUTED)
	var field:=SpinBox.new()
	field.min_value=1
	field.max_value=limit
	field.custom_minimum_size.x=95
	field.value_changed.connect(change_fog)
	fog_row.add_child(field)
	return field

func choose_fog(index:int)->void:
	if syncing or selected<0 or index<0 or index>Events.FOG_PRESETS.size(): return
	if index==0: draft[selected].erase("fog")
	else: draft[selected].fog={"density":Events.FOG_PRESETS.values()[index-1],"seconds":int(fog_seconds.value)}
	refresh()

func change_fog(_v:float)->void:
	if syncing or selected<0 or draft[selected].effect!="mist": return
	draft[selected].fog={"density":int(fog_density.value),"seconds":int(fog_seconds.value)}
	refresh()

func show_fog(rule:Dictionary)->void:
	fog_row.visible=rule.effect=="mist"
	if not fog_row.visible: return
	var fog:Dictionary=rule.get("fog",Events.FOG_DEFAULT)
	var index:=Events.FOG_PRESETS.values().find(int(fog.density))
	syncing=true
	fog_preset.select(0 if not rule.has("fog") else (4 if index<0 else index+1))
	fog_density.value=fog.density
	fog_seconds.value=fog.seconds
	syncing=false

func change_effect(i:int)->void:
	draft[selected].effect=Events.EFFECTS.keys()[i]
	if draft[selected].effect!="mist": draft[selected].erase("fog")
	refresh()

func change_text(text:String)->void:
	draft[selected].text=text
	refresh()

static func describe(rule:Dictionary,id:String,i:int)->String:
	if rule.trigger in Events.DEVICES:
		return "%s %02d"%[rule.trigger.capitalize(),i+1]+(" opens Gate" if rule.effect=="gate" else " turns on Lamp")+" %02d"%(i+1)
	var label:String=Events.ACTIONS[id]
	match rule.trigger:
		"time": label="After %d s"%rule.value
		"near": label="Within %d m of "%rule.value+Events.PLACES[id]
		"enter","exit":
			label=("Enter" if rule.trigger=="enter" else "Leave")+" area  ·  %d m"%rule.value
			if not rule.has("center"): label+="  ·  Place on map"
	if rule.has("fog"): return label+"\nFog  ·  %d%% in %d s"%[rule.fog.density,rule.fog.seconds]
	return label+"\n"+Events.EFFECTS[rule.effect]

func refresh()->void:
	var problem:=""
	for i in draft.size():
		var rule:Dictionary=draft[i]
		var b:Button=rows.get_child(i)
		var description:=describe(rule,mode,i)
		if rule.trigger in Events.DEVICES:
			b.text="  "+description+"\n  Press E at the "+rule.trigger
		else:
			b.text="  %02d    "%(i+1)+description.replace("\n","\n          ")
		b.tooltip_text=description
		b.set_pressed_no_signal(i==selected)
		if rule.trigger in Events.ZONES and not rule.has("center"):
			problem="Event %02d   ·   Click the map to place the area."%(i+1)
		if rule.effect=="notice" and rule.text.strip_edges().is_empty(): problem="Enter a message for event %02d."%(i+1)
	if selected>=0 and draft[selected].trigger in Events.DEVICES:
		refresh_machine(draft[selected])
	elif selected>=0:
		var current:Dictionary=draft[selected]
		rotate.hide()
		exit_button.visible=current.trigger=="enter"
		exit_button.disabled=not current.has("center") or draft.size()>=Events.LIMIT
		show_fog(current)
		hint.visible=not zone_page.visible
		if zone_page.visible:
			zone_map.queue_redraw()
			zone_hint.text="Click the map to place the area." if not current.has("center") else "Drag to move. S marks the start."
			if not zone_map.ready_map: zone_hint.text="Reopen the map after loading a world."
			elif zone_map.starts_inside(current):
				zone_hint.text="Starts inside. Runs immediately." if current.trigger=="enter" else "Starts inside. Runs when you leave."
		hint.text=Events.HINTS[current.effect]
		effect.tooltip_text=hint.text
		note.placeholder_text="Enter a message" if draft[selected].effect=="notice" else "Optional message for the player"
	if not source_data.is_empty():
		var resolved:=Placement.resolve(mode,source_data.layout,source_data.ground,draft)
		if resolved.has("error"): problem=resolved.error
	if problem.is_empty() and Events.validated(draft)!=draft: problem="Use single-line messages without control characters."
	var changes:=has_changes()
	var ready:="" if draft.is_empty() else "Play starts "+mode_title+" with all listed events."
	if changes: ready="Done keeps your draft in Game Modes. Apply & Play starts "+mode_title+"."
	if other_edits and (changes or not draft.is_empty()): ready="Apply & Play also applies your other Game Modes changes."
	status.text=problem if not problem.is_empty() else ready
	status.tooltip_text=status.text
	status.add_theme_color_override("font_color",Color("#ffb78d") if not problem.is_empty() else UI.MUTED)
	accept_button.disabled=not problem.is_empty() or not changes
	accept_button.visible=changes
	cancel_button.text="Cancel" if changes else "Back"
	play_button.text="Apply & Play" if changes or other_edits else "Play"
	play_button.disabled=not problem.is_empty() or (draft.is_empty() and not changes)
