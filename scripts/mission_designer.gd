extends PanelContainer
## Child draft of Game Modes. Nothing is written until the parent applies it.
signal accepted
signal place_requested(slot:String)
signal close_requested
const UI=preload("res://scripts/studio_theme.gd")
const Rules=preload("res://scripts/game_rules.gd")
const Steps=preload("res://scripts/mission_steps.gd")
var mode:String
var rules:Dictionary
var options:Dictionary
var initial:Dictionary
var draft:Dictionary
var history:Array[Dictionary]=[]
var selected:=-1
var list:ItemList
var action:OptionButton
var target:OptionButton
var seconds:OptionButton
var hint:Label
var status:Label
var counter:Label
var add:Button
var replace:Button
var up:Button
var down:Button
var remove:Button
var reset:Button
var example:Button
var undo:Button
var use:Button
var place_button:Button
var edit_title:Label
var guidance:Label
var choices:HBoxContainer
var keep:Button
var invalid_route:=false
var preview:Control
var preview_label:Label
var relief:Texture2D
var extent:Vector2
var points:PackedVector3Array
var bridges:Array=[]
var buildings:Array=[]
var roads:PackedVector3Array
var layout_error:=""
var available:Dictionary={}

func label(parent:Node,caption:String,font:=15,wrap:=false)->Label:
	var node:=Label.new()
	node.text=caption
	node.add_theme_font_size_override("font_size",font)
	if wrap: node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(node)
	return node

func picker(parent:Node)->OptionButton:
	var field:=OptionButton.new()
	field.custom_minimum_size.y=36
	field.clip_text=true
	parent.add_child(field)
	return field

func configure(id:String,settings:Dictionary,layout:Dictionary,ground:RefCounted)->void:
	mode=id
	rules=settings.duplicate(true)
	options=Steps.catalog(mode,rules)
	available=Steps.catalog(mode,rules,layout)
	initial={"anchors":rules.get("anchors",{}).duplicate(true),"custom":rules.has("sequence"),"steps":rules.get("sequence",Steps.original(mode,rules))}
	draft=initial.duplicate(true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left=24
	offset_right=-24
	offset_top=20
	offset_bottom=-20
	theme=UI.create()
	add_theme_stylebox_override("panel",UI.surface(UI.BG,UI.BORDER,16))
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",8)
	add_child(col)
	var title:=HBoxContainer.new()
	col.add_child(title)
	label(title,"Mission Designer   ·   "+Rules.TITLES[Rules.MODE_IDS.find(mode)],20)
	UI.action_spacer(title)
	example=UI.action_button(title,"Try example",func(): set_steps(Steps.example(mode,rules),0))
	var area:=HBoxContainer.new()
	area.size_flags_vertical=SIZE_EXPAND_FILL
	area.add_theme_constant_override("separation",18)
	col.add_child(area)
	var left:=VBoxContainer.new()
	left.size_flags_horizontal=SIZE_EXPAND_FILL
	left.custom_minimum_size.x=300
	area.add_child(left)
	counter=label(left,"",17)
	counter.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	list=ItemList.new()
	list.size_flags_vertical=SIZE_EXPAND_FILL
	list.add_theme_constant_override("v_separation",10)
	left.add_child(list)
	list.item_selected.connect(select_step)
	var tools:=HBoxContainer.new()
	left.add_child(tools)
	up=UI.action_button(tools,"Move up",func(): move_step(-1))
	down=UI.action_button(tools,"Move down",func(): move_step(1))
	UI.action_spacer(tools)
	remove=UI.action_button(tools,"Remove",delete_step)
	var middle:=VBoxContainer.new()
	middle.size_flags_horizontal=SIZE_EXPAND_FILL
	middle.size_flags_stretch_ratio=.97
	area.add_child(middle)
	preview_label=label(middle,"Target preview",17)
	preview_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	preview=Control.new()
	preview.size_flags_vertical=SIZE_EXPAND_FILL
	preview.clip_contents=true
	preview.draw.connect(draw_preview)
	preview.resized.connect(preview.queue_redraw)
	middle.add_child(preview)
	var legend:=label(middle,"S  Start    ·    Gold  Target    ·    Rings  Other points",13,true)
	UI.muted(legend)
	place_button=Button.new()
	place_button.custom_minimum_size.y=36
	place_button.pressed.connect(func(): place_requested.emit(location_id(token())))
	middle.add_child(place_button)
	if not layout.is_empty(): load_map(layout,ground)
	var right:=VBoxContainer.new()
	right.custom_minimum_size.x=300
	right.size_flags_horizontal=SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio=.84
	area.add_child(right)
	edit_title=label(right,"Objective",17)
	action=picker(right)
	for kind in Steps.ACTIONS:
		for item in available.values():
			if item.kind==kind:
				action.add_item(Steps.ACTIONS[kind])
				action.set_item_metadata(action.item_count-1,kind)
				break
	target=picker(right)
	seconds=picker(right)
	for n in Steps.DURATIONS: seconds.add_item("%d seconds"%n)
	seconds.select(1)
	action.item_selected.connect(func(_i):
		var previous:String=target.get_selected_metadata() if target.item_count else ""
		refresh_picker(previous)
	)
	target.item_selected.connect(func(_i): refresh_buttons())
	seconds.item_selected.connect(func(_i): refresh_buttons())
	hint=label(right,"",15,true)
	UI.muted(hint)
	right.add_child(HSeparator.new())
	guidance=label(right,"",15,true)
	choices=HBoxContainer.new()
	right.add_child(choices)
	add=UI.action_button(choices,"Insert after",insert_step)
	replace=UI.action_button(choices,"Replace selected",replace_step)
	for button in [add,replace]: button.size_flags_horizontal=SIZE_EXPAND_FILL
	keep=Button.new()
	keep.custom_minimum_size.y=34
	keep.pressed.connect(func(): select_step(selected))
	right.add_child(keep)
	for heading in [counter,preview_label,edit_title]: heading.add_theme_color_override("font_color",UI.ACCENT)
	status=label(col,"",15,true)
	status.custom_minimum_size.y=40
	var row:=UI.action_row(col)
	reset=UI.action_button(row,"Use default",func(): set_steps(Steps.original(mode,rules),0,false))
	undo=UI.action_button(row,"Undo",undo_last)
	UI.action_spacer(row)
	UI.action_button(row,"Cancel",func(): close_requested.emit())
	use=UI.action_button(row,"Use mission",func(): accepted.emit(),true)
	refresh(0)

func load_map(layout:Dictionary,ground:RefCounted)->void:
	points=layout.positions
	if relief!=null: return
	extent=ground.size
	var terrain:=preload("res://scripts/exploration_planner.gd").build_map(ground.builder,ground,96)
	if not terrain.is_empty():
		relief=ImageTexture.create_from_image(Image.create_from_data(96,96,false,Image.FORMAT_RGBA8,terrain.pixels))
	bridges=ground.builder.spec.get("bridges",[])
	buildings=ground.builder.spec.get("buildings",[])
	roads=ground.builder.footstep_road_segments()

# Fixed interactions such as the relay have no target suffix in the token.
func location_id(key:String)->String:
	var item:Dictionary=options.get(key,{})
	return Steps.AT.get(item.get("kind",""),item.get("target",""))

func stage_positions(pins:Dictionary,layout:Dictionary,ground:RefCounted)->void:
	if pins==draft.anchors: return
	var pending:=token()
	remember(pending)
	draft=draft.duplicate(true)
	draft.anchors=pins.duplicate(true)
	available=Steps.catalog(mode,rules,layout)
	load_map(layout,ground)
	layout_error=""
	refresh(selected)
	if available.has(pending): show_choice(pending)

func refresh(index:int)->void:
	list.clear()
	var i:=0
	for key in draft.steps:
		i+=1
		var text:String=options[key].name if options.has(key) else "Unavailable step"
		if options.has(key) and draft.anchors.has(location_id(key)): text+="   ·   Pinned"
		list.add_item("%02d     %s"%[i,text])
		list.set_item_tooltip(i-1,text)
		if not available.has(key): list.set_item_custom_fg_color(i-1,Color("#ffb397"))
	counter.text=("Mission steps   ·   %d / %d"%[i,Steps.LIMIT]) if draft.custom else "Default mission"
	if mode=="exploration" and not draft.custom: counter.text="Stations   ·   Any order"
	var problem:=Steps.problem(mode,rules,draft.steps,available) if draft.custom else ""
	if not layout_error.is_empty() and draft.custom: problem=layout_error
	if mode=="ridge" and not draft.custom: counter.text="Uplinks   ·   Any order"
	var notes={"ridge":"Power every uplink once. Mining and EMP stay available throughout.","horror":"Keep the enabled Horror goals in order. Add locations before or between them.","action":"The last step wins. Defeated zombies count even if you eliminate them early.","survival":"The last step wins. Supplies, fire and elapsed rescue time count from the start.","exploration":"Record stations in the listed order. After the last step you can keep exploring."}
	status.text=problem if not problem.is_empty() else (notes[mode] if draft.custom else "Choose a step on the left or try an example. Use mission returns your changes to Game Modes.")
	if problem.is_empty() and mode=="ridge" and rules.has("rescue_seconds"):
		status.text="After these steps, hold the shuttle pickup for %d s. Move it in Gameplay Anchors."%rules.rescue_seconds
	status.add_theme_color_override("font_color",UI.MUTED if problem.is_empty() else Color("#ffb397"))
	invalid_route=not problem.is_empty()
	reset.disabled=not draft.custom
	undo.disabled=history.is_empty()
	selected=clampi(index,0,i-1) if i else -1
	if selected>=0:
		list.select(selected)
		list.ensure_current_is_visible()
	select_step(selected)

func select_step(i:int)->void:
	selected=i
	if i>=0: list.select(i)
	show_choice(draft.steps[i] if i>=0 else "")

func show_choice(token:String)->void:
	if available.has(token):
		var entry:Dictionary=available[token]
		for k in action.item_count:
			if action.get_item_metadata(k)==entry.kind: action.select(k)
		if entry.seconds: seconds.select(Steps.DURATIONS.find(entry.seconds))
		refresh_picker(entry.target)
	else: refresh_picker()

func refresh_picker(preferred:="")->void:
	var kind:String=action.get_selected_metadata()
	var seen:={}
	target.clear()
	for entry in available.values():
		if entry.kind!=kind or entry.target=="" or seen.has(entry.target): continue
		seen[entry.target]=true
		var pinned:bool=draft.anchors.has(entry.target)
		target.add_item(entry.label+("   ·   Pinned" if pinned else "   ·   Auto"))
		target.set_item_metadata(target.item_count-1,entry.target)
		if entry.target==preferred: target.select(target.item_count-1)
	target.visible=target.item_count>0
	seconds.visible=kind=="hold"
	match kind:
		"hold": hint.text="Stay within 3 m of the gold ring. Leaving the area pauses the timer."
		"reach": hint.text="Walk into the gold ring. It stays at the location even after a pickup is gone."
		"kill": hint.text="Track this zombie as it moves. An earlier elimination also counts."
		"clear": hint.text="Eliminate every zombie. Add a return trip to require extraction afterwards."
		"power": hint.text="Hold E at a gold crystal to mine a cell. Press E at this uplink to bring it online."
		"record": hint.text="Press E at this survey station. Other stations stay locked until their turn."
		"collect": hint.text="Press E to collect this supply. An earlier pickup also counts."
		"fire": hint.text="Collect the required wood and light the signal fire at camp with E."
		"rescue": hint.text="Survive %d seconds of active play, counted from the start."%rules.duration
		_: hint.text="Use E at this location. Choose the active Horror goals and their order in Game Modes."
	refresh_buttons()

func token()->String:
	var value:String=action.get_selected_metadata()
	if target.visible: value+=":"+str(target.get_selected_metadata())
	if seconds.visible: value+=":"+str(Steps.DURATIONS[seconds.selected])
	return value

func refresh_buttons()->void:
	var n:int=draft.steps.size()
	up.disabled=selected<=0
	down.disabled=selected<0 or selected>=n-1
	remove.disabled=selected<0
	add.text="Add step" if selected<0 or selected==n-1 else "After step %d"%(selected+1)
	if final_horror(): add.text="Before step %d"%(selected+1)
	var candidate:=token()
	var new_kind:String=action.get_selected_metadata()
	var used:bool=new_kind not in ["reach","hold"] and draft.steps.has(candidate)
	var repeated:bool=(selected>=0 and draft.steps[selected]==candidate) or used
	add.disabled=n>=Steps.LIMIT or repeated
	add.tooltip_text="Choose a different objective or location first." if repeated else "Insert the objective into the mission."
	var at:int=available[candidate].index
	preview_label.text=("Target   ·   "+available[candidate].label) if at>=0 else "Mission overview"
	var id:=location_id(candidate)
	place_button.visible=not id.is_empty()
	place_button.text="Move target…" if draft.anchors.has(id) else "Place target…"
	place_button.tooltip_text="Open Gameplay Anchors with this location selected."
	preview.queue_redraw()
	replace.disabled=selected<0 or draft.steps[selected]==candidate or used
	if mode=="horror" and selected>=0 and draft.steps[selected] in Steps.original(mode,rules):
		remove.disabled=true
		replace.disabled=true

	var previewing:bool=selected<0 or draft.steps[selected]!=candidate
	edit_title.text="Step %d   ·   Objective"%(selected+1) if not previewing else "Preview   ·   Objective"
	choices.visible=previewing and not (add.disabled and replace.disabled)
	replace.visible=not replace.disabled
	add.visible=not add.disabled
	if selected>=0: replace.text="Replace step %d"%(selected+1)
	keep.visible=previewing and selected>=0 and available.has(draft.steps[selected])
	keep.text="Keep step %d"%(selected+1)
	use.disabled=invalid_route or keep.visible
	use.tooltip_text="Add the preview, replace the step or keep the current step first." if keep.visible else "Return this route and its positions to Game Modes."
	if not previewing:
		guidance.text="Change a field above to add or replace a step."
		if remove.disabled: guidance.text="This goal belongs to the Horror route. Choose a location to insert a step."
	elif add.disabled and replace.disabled:
		guidance.text="This action is already in your mission." if repeated else "Remove a step to make room. The limit is 12."
	else:
		guidance.text="Preview only. Add it or replace the selected step."
		if add.disabled: guidance.text="Preview only. Replace the selected step to use this objective."
		if replace.disabled: guidance.text="Preview only. Add this objective to the list to use it."
	guidance.add_theme_color_override("font_color",UI.ACCENT if previewing else UI.MUTED)

func remember(pending:="")->void:
	history.append({"state":draft,"index":selected,"points":points,"available":available,"error":layout_error,"pending":pending})
	if history.size()>40: history.pop_front()

func set_steps(steps:Array,index:int,custom:=true)->void:
	var next:={"custom":custom,"steps":steps,"anchors":draft.anchors}
	if next==draft:
		refresh(index)
		return
	remember()
	draft=next
	refresh(index)

func final_horror()->bool:
	return mode=="horror" and selected>=0 and draft.steps[selected]==Steps.original(mode,rules).back()

func insert_step()->void:
	var items:Array=draft.steps.duplicate()
	var at:=selected if final_horror() else selected+1
	items.insert(at,token())
	set_steps(items,at)

func replace_step()->void:
	var items:Array=draft.steps.duplicate()
	items[selected]=token()
	set_steps(items,selected)

func delete_step()->void:
	var items:Array=draft.steps.duplicate()
	items.remove_at(selected)
	set_steps(items,selected)

func move_step(delta:int)->void:
	var items:Array=draft.steps.duplicate()
	var item:String=items.pop_at(selected)
	items.insert(selected+delta,item)
	set_steps(items,selected+delta)

func undo_last()->void:
	if history.is_empty(): return
	var old:Dictionary=history.pop_back()
	draft=old.state
	points=old.points
	available=old.available
	layout_error=old.error
	refresh(old.index)
	if available.has(old.pending): show_choice(old.pending)

func show_layout_error(message:String)->void:
	layout_error="Check Game Modes or Gameplay Anchors first. "+message
	refresh(selected)
	if not draft.custom: status.text=layout_error

func screen(at:Vector2,scale_factor:float)->Vector2:
	return preview.size*.5+at*scale_factor

func draw_preview()->void:
	var bounds:=preview.size
	if bounds.x<42 or bounds.y<42: return
	preview.draw_rect(Rect2(Vector2.ZERO,bounds),UI.FIELD)
	if points.is_empty() or extent.x<=0: return
	var factor:=minf((bounds.x-24)/extent.x,(bounds.y-24)/extent.y)
	preload("res://scripts/terrain_map.gd").draw(preview,screen.bind(factor),extent,factor,relief,roads,buildings,bridges)
	var chosen:Dictionary=available[token()]
	var marks:Dictionary={}
	for i in draft.steps.size():
		var item:Dictionary=available.get(draft.steps[i],{})
		if not item.is_empty() and item.index>=0: marks[item.index]=true
	if chosen.kind=="clear":
		for item in available.values():
			if item.kind=="kill": marks[item.index]=true
	marks[0]=true
	for index in marks:
		if index==chosen.index: continue
		var p:=points[index]
		var at:=screen(Vector2(p.x,p.z),factor)
		preview.draw_circle(at,10,UI.FIELD,true,-1,true)
		if index==0: preview.draw_string(ThemeDB.fallback_font,at+Vector2(-4,5),"S",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
		else: preview.draw_circle(at,6,Color("#d3e8ee"),false,2,true)
	if chosen.index<0: return
	var v:=points[chosen.index]
	var at:=screen(Vector2(v.x,v.z),factor)
	preview.draw_circle(at,11,UI.FIELD,true,-1,true)
	preview.draw_circle(at,8,Color("#ffcf77"),true,-1,true)
	preview.draw_circle(at,13,Color.WHITE,false,1.5,true)
	if chosen.index==0: preview.draw_string(ThemeDB.fallback_font,at+Vector2(-4,5),"S",HORIZONTAL_ALIGNMENT_LEFT,-1,13,UI.FIELD)
