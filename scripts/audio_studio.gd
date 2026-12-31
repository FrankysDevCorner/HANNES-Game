extends PanelContainer
## Shared mix and per-mode overrides. All previews stay in this draft.
signal preview_requested(mix:Dictionary)
signal apply_requested(config:Dictionary)
signal close_requested
const Profiles=preload("res://scripts/audio_profiles.gd")
const SoundLibrary=preload("res://scripts/sound_library.gd")
const SoundDialog=preload("res://scripts/sound_library_dialog.gd")
const ThemeUI=preload("res://scripts/studio_theme.gd")
const Mixer=preload("res://scripts/audio_mixer.gd")
const EnemyAudio=preload("res://scripts/event_audio.gd")
const TEST_CUES:=[
	{"id":"zombie_step","label":"Shuffling step · left","offset":Vector3(-2,0,-1)},
	{"id":"zombie_step","label":"Shuffling step · right","offset":Vector3(1.7,0,-1)},
	{"id":"zombie_alert","label":"Spotted you · ahead","offset":Vector3(0,0,-4)},
	{"id":"zombie_swing","label":"Attack wind-up · close right","offset":Vector3(1,0,-1)}
]
var test_button:Button
var test_player:Node3D
var test_timer:=Timer.new()
var test_index:=0
var test_note:Label
var store:RefCounted
var initial:Dictionary={}
var draft:Dictionary={}
var target:="world"
var targets:OptionButton
var inherit:CheckButton
var presets:OptionButton
var preset_name:LineEdit
var save_preset_button:Button
var delete_preset_button:Button
var apply_button:Button
var cancel_button:Button
var reset_button:Button
var preview_button:Button
var water_style:OptionButton
var water_range:HSlider
var water_range_value:Label
var water_status:Label
var water_point_count:=0
var fields:Dictionary={}
var values:Dictionary={}
var message:Label
var scope:Label
var range_row:HBoxContainer
var sections:Dictionary={}
var confirm_delete:ConfirmationDialog
var deletion_name:=""
var syncing:=false
var preview_on:=true
var sound_initial:Dictionary={}
var sound_draft:Dictionary={}
var sound_button:Button
var sound_dialog:AcceptDialog

func configure(saved:Dictionary,profile_store:RefCounted,point_count:int=0,sounds:Dictionary={}) -> void:
	water_point_count=point_count
	sound_initial=sounds.duplicate()
	sound_draft=sounds.duplicate()
	store=profile_store
	initial=Profiles.validated_config(saved)
	draft=initial.duplicate(true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(fit_viewport)
	fit_viewport()
	mouse_filter=Control.MOUSE_FILTER_STOP
	theme=ThemeUI.create()
	add_theme_stylebox_override("panel",ThemeUI.surface(ThemeUI.BG))
	var margin:=MarginContainer.new()
	for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,18)
	add_child(margin)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	margin.add_child(column)
	var head:=HBoxContainer.new()
	column.add_child(head)
	var title:=Label.new()
	title.text="Audio"
	title.add_theme_font_size_override("font_size",22)
	head.add_child(title)
	var stretch:=Control.new()
	stretch.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(stretch)

	test_timer.one_shot=true
	test_timer.timeout.connect(play_test_cue)
	add_child(test_timer)
	visibility_changed.connect(func():
		if not is_visible_in_tree() and is_instance_valid(test_player): stop_enemy_test())
	sound_button=button(head,"Sound Library…",open_sound_library)
	preview_button=button(head,"Stop preview",toggle_preview)
	var row:=HBoxContainer.new()
	column.add_child(row)
	label(row,"Mix for")
	targets=OptionButton.new()
	targets.custom_minimum_size=Vector2(205,34)
	for text in Profiles.TITLES: targets.add_item(text)
	targets.item_selected.connect(select_target)
	row.add_child(targets)
	scope=label(row,"")
	scope.size_flags_horizontal=SIZE_EXPAND_FILL
	scope.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	scope.add_theme_color_override("font_color",ThemeUI.ACCENT)
	inherit=CheckButton.new()
	inherit.text="Use world mix"
	inherit.toggled.connect(toggle_inherit)
	row.add_child(inherit)
	var preset_row:=HBoxContainer.new()
	column.add_child(preset_row)
	label(preset_row,"Preset")
	presets=OptionButton.new()
	presets.clip_text=true
	presets.fit_to_longest_item=false
	presets.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	presets.item_selected.connect(select_preset)
	preset_row.add_child(presets)
	preset_name=LineEdit.new()
	preset_name.placeholder_text="Local preset name"
	preset_name.max_length=40
	preset_name.custom_minimum_size.x=180
	preset_name.text_changed.connect(func(_value): update_preset_actions())
	preset_row.add_child(preset_name)
	save_preset_button=button(preset_row,"Save preset",save_preset)
	delete_preset_button=button(preset_row,"Delete",request_delete)
	confirm_delete=ConfirmationDialog.new()
	confirm_delete.title="Delete preset?"
	confirm_delete.ok_button_text="Delete"
	confirm_delete.confirmed.connect(delete_preset)
	add_child(confirm_delete)
	var divider:=HSeparator.new()
	column.add_child(divider)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	scroll.follow_focus=true
	var body:=VBoxContainer.new()
	body.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(body)
	add_fader(fader_grid(body),"master","Master volume")
	var groups:=HBoxContainer.new()
	groups.add_theme_constant_override("separation",24)
	body.add_child(groups)
	var ambient:=group(groups,"Ambience")
	for id in ["wind","woodland","rain","night","unease"]:
		add_fader(ambient,id,Profiles.LABELS[Profiles.LAYERS.find(id)])
	var gameplay:=group(groups,"Gameplay")
	add_fader(gameplay,"footsteps","Footsteps")
	add_fader(gameplay,"events","Game events")
	add_fader(gameplay,"enemies","Enemies (3D)")
	test_button=button(sections.Gameplay,"Test enemy sounds",toggle_enemy_test)
	test_note=label(sections.Gameplay,"")
	test_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	test_note.add_theme_font_size_override("font_size",14)
	ThemeUI.muted(test_note)
	body.add_child(HSeparator.new())
	var water:=group(body,"Water")
	add_fader(water,"water","Flowing water")
	var water_box:VBoxContainer=sections.Water
	var spatial_row:=HBoxContainer.new()
	water_box.add_child(spatial_row)
	label(spatial_row,"Playback").custom_minimum_size.x=122
	water_style=OptionButton.new()
	water_style.add_item("Background (2D)")
	water_style.add_item("World water (3D)")
	water_style.item_selected.connect(change_water_style)
	spatial_row.add_child(water_style)
	range_row=HBoxContainer.new()
	range_row.size_flags_horizontal=SIZE_EXPAND_FILL
	spatial_row.add_child(range_row)
	label(range_row,"Hearing range")
	water_range=HSlider.new()
	water_range.min_value=Profiles.WATER_MIN
	water_range.max_value=Profiles.WATER_MAX
	water_range.step=1
	water_range.custom_minimum_size.x=125
	water_range.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	water_range.value_changed.connect(change_water_range)
	range_row.add_child(water_range)
	water_range_value=label(range_row,"30 m")
	water_range_value.custom_minimum_size.x=48
	water_range_value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	water_status=label(water_box,"")
	ThemeUI.muted(water_status)
	message=label(column,"")
	message.size_flags_horizontal=SIZE_EXPAND_FILL
	message.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	ThemeUI.muted(message)
	var buttons:=ThemeUI.action_row(column)
	reset_button=ThemeUI.action_button(buttons,"Silence mix",reset_mix)
	ThemeUI.action_spacer(buttons)
	cancel_button=ThemeUI.action_button(buttons,"Cancel",func(): close_requested.emit())
	apply_button=ThemeUI.action_button(buttons,"Apply",func(): apply_requested.emit(draft.duplicate(true)),true)
	sync_controls()
	stop_enemy_test()

func fit_viewport()->void:
	var size_px:=get_viewport_rect().size
	offset_left=clampf((size_px.x-1080)*.5,12,148)
	offset_top=clampf((size_px.y-654)*.5,10,34)
	offset_right=-offset_left
	offset_bottom=-offset_top

func fader_grid(parent:Control)->GridContainer:
	var grid:=GridContainer.new()
	grid.columns=3
	grid.size_flags_horizontal=SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",4)
	parent.add_child(grid)
	return grid

func group(parent:Control,title:String)->GridContainer:
	var section:=VBoxContainer.new()
	section.size_flags_horizontal=SIZE_EXPAND_FILL
	section.add_theme_constant_override("separation",6)
	parent.add_child(section)
	sections[title]=section
	var heading:=label(section,title)
	heading.add_theme_color_override("font_color",ThemeUI.ACCENT)
	heading.add_theme_font_size_override("font_size",16)
	return fader_grid(section)

func label(parent:Node,caption:String) -> Label:
	var l:=Label.new()
	l.text=caption
	parent.add_child(l)
	return l

func button(parent:Node,caption:String,action:Callable) -> Button:
	var b:=Button.new()
	b.text=caption
	b.custom_minimum_size.y=34
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func add_fader(parent:Node,id:String,caption:String) -> void:
	var l:=label(parent,caption)
	l.custom_minimum_size=Vector2(122,28)
	var slider:=HSlider.new()
	slider.min_value=0
	slider.max_value=100
	slider.step=1
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size=Vector2(155,28)
	slider.value_changed.connect(func(value:float): change(id,int(value)))
	parent.add_child(slider)
	fields[id]=slider
	var amount:=label(parent,"0%")
	amount.custom_minimum_size.x=48
	amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	values[id]=amount

func selected_mix() -> Dictionary:
	return Profiles.effective(draft,target)

func is_inherited() -> bool:
	return target!="world" and not draft.modes.has(target)

func set_mix(mix:Dictionary) -> void:
	if target=="world": draft.world=mix.duplicate(true)
	else: draft.modes[target]=mix.duplicate(true)
	sync_controls()
	emit_preview()

func select_target(index:int) -> void:
	if syncing or index<0 or index>=Profiles.MODES.size(): return
	target=Profiles.MODES[index]
	preset_name.text=""
	sync_controls()
	emit_preview()

func toggle_inherit(value:bool) -> void:
	if syncing or target=="world": return
	if value: draft.modes.erase(target)
	else: draft.modes[target]=draft.world.duplicate(true)
	sync_controls()
	emit_preview()

func change(id:String,value:int) -> void:
	if syncing or is_inherited(): return
	var mix:=selected_mix()
	mix[id]=value
	if target=="world": draft.world=mix
	else: draft.modes[target]=mix
	values[id].text=str(value)+"%"
	presets.select(0)
	for index in range(1,presets.item_count):
		if presets.get_item_metadata(index)==mix: presets.select(index);break
	refresh_message()
	emit_preview()

func change_water_style(index:int) -> void:
	if syncing or is_inherited() or index<0 or index>1: return
	var mix:=selected_mix()
	mix.water_spatial=index==1
	set_mix(mix)

func change_water_range(distance:float) -> void:
	if syncing or is_inherited(): return
	var mix:=selected_mix()
	mix.water_range=int(distance)
	if target=="world": draft.world=mix
	else: draft.modes[target]=mix
	water_range_value.text=str(int(distance))+" m"
	presets.select(0)
	refresh_message()
	emit_preview()

func reset_mix() -> void:
	if target=="world": draft.world=Profiles.preset("Silence")
	else: draft.modes.erase(target)
	sync_controls()
	emit_preview()

func sync_controls() -> void:
	syncing=true
	var mix:=selected_mix()
	inherit.visible=target!="world"
	reset_button.text="Silence world mix" if target=="world" else "Restore world mix"
	reset_button.disabled=is_inherited()
	reset_button.tooltip_text="Reset all world channels to silence." if target=="world" else "Remove this mode’s separate mix."
	if target=="world":
		var linked:int=Profiles.MODES.size()-1-draft.modes.size()
		scope.text="Free Play and %d linked modes"%linked if linked>1 else ("Free Play and 1 linked mode" if linked==1 else "Free Play only")
	elif is_inherited():
		scope.text="Following the world mix. Turn off Use world mix to edit."
	else:
		scope.text="Independent mix for "+Profiles.TITLES[Profiles.MODES.find(target)]
	scope.tooltip_text=scope.text
	if target=="world":
		var linked_names:=PackedStringArray(["Free Play"])
		for i in range(1,Profiles.MODES.size()):
			if not draft.modes.has(Profiles.MODES[i]): linked_names.append(Profiles.TITLES[i])
		scope.tooltip_text="Changes affect "+", ".join(linked_names)+"."
	inherit.set_pressed_no_signal(is_inherited())
	for id in fields:
		fields[id].set_value_no_signal(mix[id])
		fields[id].editable=not is_inherited()
		values[id].text=str(mix[id])+"%"
	water_style.select(1 if mix.water_spatial else 0)
	water_style.disabled=is_inherited()
	water_range.set_value_no_signal(mix.water_range)
	water_range_value.text=str(mix.water_range)+" m"
	range_row.visible=mix.water_spatial
	water_range.editable=mix.water_spatial and not is_inherited()
	water_status.text=("3D water follows the nearest generated water surface." if water_point_count>0 else "No water found. 3D water is silent.") if mix.water_spatial else "Background water plays throughout the world."
	refresh_presets()
	presets.disabled=is_inherited()
	preset_name.editable=not is_inherited()
	update_preset_actions()
	syncing=false
	refresh_message()

func refresh_presets() -> void:
	presets.clear()
	presets.add_item("Current / custom")
	presets.set_item_metadata(0,{})
	presets.add_item("Zombie encounter")
	presets.set_item_metadata(presets.item_count-1,Profiles.encounter_mix())
	for name in Profiles.PRESETS:
		presets.add_item(name)
		presets.set_item_metadata(presets.item_count-1,Profiles.preset(name))
	var saved:Dictionary=store.read_presets()
	var names:=saved.keys()
	names.sort()
	for name in names:
		presets.add_item(str(name)+" (saved)")
		presets.set_item_metadata(presets.item_count-1,saved[name])
	presets.select(0)
	var mix:=selected_mix()
	for index in range(1,presets.item_count):
		if presets.get_item_metadata(index)==mix:
			presets.select(index)
			break

func select_preset(index:int) -> void:
	if syncing or is_inherited() or index<=0 or index>=presets.item_count: return
	var caption:=presets.get_item_text(index)
	preset_name.text=caption.trim_suffix(" (saved)") if caption.ends_with(" (saved)") else ""
	set_mix(presets.get_item_metadata(index))

# Audition the staged WAVs through the same spatial player as a real mission.
# This node lives only inside the editor. It never joins the saved world.
func toggle_enemy_test()->void:
	if is_instance_valid(test_player):
		stop_enemy_test()
		return
	if test_button.disabled or not is_visible_in_tree(): return
	var mix:=selected_mix()
	test_player=EnemyAudio.new()
	test_player.clips=Mixer.event_bank(sound_draft)
	add_child(test_player)
	test_player.configure_gains(0,float(mix.master)*float(mix.enemies)/10000.0)
	test_button.text="Stop test"
	test_index=0
	play_test_cue()

func play_test_cue()->void:
	if not is_instance_valid(test_player): return
	var camera:=get_viewport().get_camera_3d()
	if test_index>=TEST_CUES.size() or camera==null or not is_visible_in_tree():
		stop_enemy_test()
		return
	var cue:Dictionary=TEST_CUES[test_index]
	var position_world:=camera.to_global(cue.offset)
	test_player.emit_enemy(position_world,camera.global_position,cue.id)
	test_note.text=cue.label
	test_index+=1
	test_timer.start(test_player.clips[cue.id].get_length()/.91+.16)

func stop_enemy_test()->void:
	test_timer.stop()
	if is_instance_valid(test_player):
		test_player.stop_all()
		test_player.queue_free()
		test_player=null
	test_button.text="Test enemy sounds"
	var mix:=selected_mix()
	test_button.disabled=not preview_on or mix.master==0 or mix.enemies==0 or sound_dialog_visible()
	test_note.text="Use the Zombie encounter preset to preview enemy sounds." if mix.master==0 or mix.enemies==0 else "Test enemy sounds with the selected mix. Headphones help."
	if not preview_on: test_note.text="Start the preview to test enemy sounds."

func toggle_preview() -> void:
	preview_on=not preview_on
	preview_button.text="Stop preview" if preview_on else "Play preview"
	emit_preview()
	refresh_message()

func emit_preview() -> void:
	stop_enemy_test()
	preview_requested.emit(selected_mix() if preview_on and not sound_dialog_visible() else Profiles.preset("Silence"))

func refresh_message() -> void:
	var count:=0
	for i in Profiles.MODES.size():
		var id:String=Profiles.MODES[i]
		var dirty:bool=draft.world!=initial.world if id=="world" else draft.modes.get(id)!=initial.modes.get(id)
		if dirty: count+=1
		targets.set_item_text(i,Profiles.TITLES[i]+(" *" if dirty else ""))
	var changed_sounds:=SoundLibrary.manifest(sound_draft)!=SoundLibrary.manifest(sound_initial)
	var state:String="Listening to "+Profiles.TITLES[Profiles.MODES.find(target)] if preview_on else "Preview stopped"
	if count or changed_sounds: state+="   ·   Apply keeps all audio changes in this world."
	message.text=state
	message.tooltip_text=state

func update_preset_actions() -> void:
	if not is_instance_valid(save_preset_button): return
	var name:=preset_name.text.strip_edges()
	var exists:bool=store.read_presets().has(name)
	save_preset_button.text="Update preset" if exists else "Save preset"
	save_preset_button.disabled=is_inherited() or not Profiles.valid_name(name)
	delete_preset_button.disabled=is_inherited() or not exists

func save_preset() -> void:
	var name:=preset_name.text.strip_edges()
	if not store.write_preset(name,selected_mix()):
		show_error("Could not save preset. Choose a valid name; up to 16 saved presets.")
		return
	preset_name.text=name
	refresh_presets()
	update_preset_actions()
	message.text="Preset saved locally. Apply updates the world and mode mixes."

func request_delete() -> void:
	deletion_name=preset_name.text.strip_edges()
	if not store.read_presets().has(deletion_name): return
	confirm_delete.dialog_text="Delete preset '"+deletion_name+"'? Existing mixes remain unchanged."
	confirm_delete.popup_centered()

func delete_preset() -> void:
	if not store.delete_preset(deletion_name):
		show_error("Could not delete preset.")
		return
	preset_name.text=""
	refresh_presets()
	update_preset_actions()
	message.text="Preset deleted. The staged mixes remain unchanged."

func show_error(text:String) -> void:
	message.text=text

func sound_dialog_visible() -> bool:
	return is_instance_valid(sound_dialog) and sound_dialog.visible

func sound_picker_active() -> bool:
	return is_instance_valid(sound_dialog) and sound_dialog.picking

func open_sound_library() -> void:
	if sound_dialog_visible(): return
	if not is_instance_valid(sound_dialog):
		sound_dialog=SoundDialog.new()
		add_child(sound_dialog)
		sound_dialog.configure(sound_draft)
		sound_dialog.draft_changed.connect(func(records:Dictionary):
			sound_draft=records.duplicate()
			refresh_message())
		sound_dialog.visibility_changed.connect(func():
			if is_inside_tree():
				emit_preview()
				refresh_message())
	sound_dialog.popup_centered(Vector2i(650,330))

func close_sound_library() -> void:
	if sound_dialog_visible() and not sound_picker_active(): sound_dialog.hide()
