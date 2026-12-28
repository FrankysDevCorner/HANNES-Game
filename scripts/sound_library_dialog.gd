extends AcceptDialog
## World-specific replacement editor; changes remain part of Audio's draft.
signal draft_changed(records:Dictionary)
const Library=preload("res://scripts/sound_library.gd")
const Mixer=preload("res://scripts/audio_mixer.gd")
const ThemeUI=preload("res://scripts/studio_theme.gd")
var records:Dictionary={}
var slots:Array[String]=[]
var picker:OptionButton
var source_label:Label
var status:Label
var info:Label
var import_button:Button
var restore_button:Button
var listen_button:Button
var stop_button:Button
var audition:AudioStreamPlayer
var picking:=false
var callback:JavaScriptObject
var chooser:FileDialog

func configure(saved:Dictionary) -> void:
	records=saved.duplicate()
	title="Sound Library"
	exclusive=true
	unresizable=true
	min_size=Vector2i(610,310)
	get_ok_button().text="Done"
	var body:=VBoxContainer.new()
	body.custom_minimum_size.x=580
	body.add_theme_constant_override("separation",10)
	add_child(body)
	var intro:=Label.new()
	intro.text="Replace or listen to the sounds used by this world and all game modes."
	body.add_child(intro)
	picker=OptionButton.new()
	picker.clip_text=true
	slots=Library.slots()
	for id in slots: picker.add_item(Library.title(id))
	picker.item_selected.connect(func(_value): stop_audition();status.text="";refresh())
	body.add_child(picker)
	source_label=Label.new()
	source_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(source_label)
	info=Label.new()
	ThemeUI.muted(info)
	body.add_child(info)
	var row:=HBoxContainer.new()
	body.add_child(row)
	listen_button=make_button(row,"Listen",listen)
	stop_button=make_button(row,"Stop",stop_audition)
	import_button=make_button(row,"Import WAV…",pick_file)
	restore_button=make_button(row,"Restore default",restore)
	status=Label.new()
	status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	status.custom_minimum_size.y=42
	body.add_child(status)
	var note:=Label.new()
	note.text="Changes are staged until Apply in Audio.\nUse audio you have permission to use."
	ThemeUI.muted(note)
	body.add_child(note)
	audition=AudioStreamPlayer.new()
	audition.volume_db=-10.0
	add_child(audition)
	audition.finished.connect(refresh)
	visibility_changed.connect(func():
		if not visible: stop_audition())
	close_requested.connect(func(): if not picking: hide())
	refresh()

func make_button(parent:Node,text:String,action:Callable) -> Button:
	var b:=Button.new()
	b.text=text
	b.custom_minimum_size.y=34
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func slot() -> String:
	return slots[clampi(picker.selected,0,slots.size()-1)]

func refresh() -> void:
	if not is_instance_valid(picker): return
	var id:=slot()
	var clip:=Mixer.sample_for_slot(id,records)
	source_label.text=("Custom · "+str(records[id].name)) if records.has(id) else "Built-in sound"
	info.text=("%0.2f s · %s · %.1f kHz · "%[clip.get_length(),"stereo" if clip.stereo else "mono",clip.mix_rate/1000.0] if clip!=null else "Unavailable · ")+"%d/%d custom"%[records.size(),slots.size()]
	listen_button.disabled=picking or clip==null
	stop_button.disabled=not is_instance_valid(audition) or not audition.playing
	restore_button.disabled=picking or not records.has(id)
	import_button.disabled=picking
	picker.disabled=picking
	get_ok_button().disabled=picking

func listen() -> void:
	if picking: return
	var clip:=Mixer.sample_for_slot(slot(),records)
	if clip==null: return
	stop_audition()
	# Audition once, even when the real ambience slot loops.
	var once:=clip.duplicate() as AudioStreamWAV
	once.loop_mode=AudioStreamWAV.LOOP_DISABLED
	audition.stream=once
	audition.play()
	refresh()

func stop_audition() -> void:
	if is_instance_valid(audition): audition.stop()
	if is_instance_valid(stop_button): stop_button.disabled=true

func import_bytes(id:String,filename:String,bytes:PackedByteArray) -> bool:
	var item:=Library.parse(id,filename,bytes)
	if item.has("error"):
		status.text=item.error
		return false
	var next:=records.duplicate()
	next[id]=item
	if Library.total_bytes(next)>Library.MAX_WORLD:
		status.text="Custom sounds exceed 12 MiB for this world."
		return false
	stop_audition()
	records=next
	status.text="Replacement staged."
	draft_changed.emit(records.duplicate())
	refresh()
	return true

func restore() -> void:
	if picking or not records.has(slot()): return
	stop_audition()
	records.erase(slot())
	status.text="Built-in sound restored in the draft."
	draft_changed.emit(records.duplicate())
	refresh()

func pick_file() -> void:
	if picking: return
	stop_audition()
	picking=true
	status.text=""
	refresh()
	if OS.has_feature("web"):
		callback=JavaScriptBridge.create_callback(receive_file)
		JavaScriptBridge.get_interface("window").hannesPickSound(callback)
	else:
		chooser=FileDialog.new()
		chooser.access=FileDialog.ACCESS_FILESYSTEM
		chooser.file_mode=FileDialog.FILE_MODE_OPEN_FILE
		chooser.add_filter("*.wav","PCM16 WAV")
		add_child(chooser)
		chooser.file_selected.connect(func(path:String):
			var f:=FileAccess.open(path,FileAccess.READ)
			if f==null or f.get_length()>Library.MAX_FILE: status.text="Unreadable WAV or larger than 6 MiB."
			else: import_bytes(slot(),path.get_file(),f.get_buffer(f.get_length()))
			chooser.queue_free()
			picking=false
			refresh())
		chooser.canceled.connect(func():
			chooser.queue_free()
			picking=false
			status.text="Import cancelled."
			refresh())
		chooser.popup_centered_ratio(.7)

func receive_file(args:Array) -> void:
	if not picking or not is_inside_tree() or args.size()!=3: return
	picking=false
	if args[0]==true: import_bytes(slot(),str(args[1]),JavaScriptBridge.js_buffer_to_packed_byte_array(args[2]))
	else: status.text=str(args[1])
	refresh()
