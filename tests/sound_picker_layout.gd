extends SceneTree
# Optional native chooser and modal geometry check using a synthetic PCM fixture.
# Run with a Studio fixture path as the single user argument.
var errors:=0
func check(ok:bool,label:String) -> void:
	if not ok:
		errors+=1
		print("FAIL: ",label)
func _initialize(): call_deferred("run")
func run():
	if OS.get_cmdline_user_args().size()!=1: quit(1);return
	root.size=Vector2i(1280,720)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	await process_frame
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(OS.get_cmdline_user_args()[0])): quit(1);return
	app.open_audio_panel()
	await process_frame
	var panel=app.audio_panel
	check(panel.get_global_rect().encloses(panel.sound_button.get_global_rect()),"Sound Library button fits")
	panel.sound_button.pressed.emit()
	await process_frame
	await process_frame
	var dialog=panel.sound_dialog
	print("Dialog size ",dialog.size, " position ",dialog.position)
	check(dialog.size.x<=root.size.x and dialog.position.y>=0 and dialog.position.y+dialog.size.y<=root.size.y,"dialog fits viewport")
	var Library=load("res://scripts/sound_library.gd")
	var bytes:=PackedByteArray()
	bytes.resize(9600)
	var fixture=FileAccess.open("user://picker-test.wav",FileAccess.WRITE)
	fixture.store_buffer(Library.wave_bytes(bytes,24000,1))
	fixture.close()
	dialog.import_button.pressed.emit()
	await process_frame
	await process_frame
	check(dialog.picking and dialog.chooser.visible and dialog.get_ok_button().disabled,"native dialog open and controls locked")
	dialog.chooser.file_selected.emit("user://picker-test.wav")
	await process_frame
	await process_frame
	check(not dialog.picking and dialog.records.has("wind") and not dialog.get_ok_button().disabled,"native file selected and controls restored")
	dialog.import_button.pressed.emit()
	await process_frame
	await process_frame
	dialog.chooser.canceled.emit()
	await process_frame
	await process_frame
	check(not dialog.picking and dialog.records.has("wind"),"native cancel preserves staged replacement")
	panel.close_sound_library()
	panel.cancel_button.pressed.emit()
	if app.discard_dialog.visible: app.discard_dialog.get_ok_button().pressed.emit()
	app.queue_free()
	await process_frame
	await process_frame
	await create_timer(.2).timeout
	print("R38 NATIVE PICKER: ",errors," errors / 5 checks")
	quit(errors)
