extends SceneTree
# Supplementary layout inventory: every visible interactive element in each
# asset pack tab, including real imported-model settings and mapping panel.
var errors:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func settle() -> void:
	await process_frame
	await process_frame
func check_fit(panel: Control,items: Array,caption: String) -> void:
	var seen:Array[Rect2]=[]
	var bounds:=panel.get_global_rect()
	var good:=true
	for item in items:
		if not item.is_visible_in_tree(): good=false;print("HIDDEN ",item.name);continue
		var r:Rect2=item.get_global_rect()
		if not bounds.encloses(r): good=false;print("OUTSIDE ",item.name," ",r," / ",bounds)
		for earlier in seen:
			if r.intersects(earlier): good=false;print("OVERLAP ",item.name," ",r," / ",earlier)
		seen.append(r)
	checks+=1
	if not good: errors+=1
	print(caption," ",bounds," ",good)
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty(): quit(1);return
	var fixture:=args[0]
	root.size=Vector2i(1280,720)
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await settle()
	if not await app.import_studio_world(FileAccess.get_file_as_bytes(fixture.path_join("studio-neutral-anchors.zip"))): quit(1);return
	app.open_asset_panel()
	app.asset_panel.create_pack_button.pressed.emit()
	await settle()
	var studio:Control=app.asset_panel.pack_studio
	check_fit(studio,[studio.close_button,studio.export_button,studio.install_button,studio.tabs,studio.status],"Pack Studio top/footer")
	check_fit(studio.tabs,[studio.fields.name,studio.fields.id,studio.fields.author,studio.fields.license,studio.fields.notice],"Pack details")
	studio.tabs.current_tab=1
	var archive:=ZIPReader.new()
	archive.open(fixture.path_join("studio-custom-models.zip"))
	var bytes:=PackedByteArray()
	for f in archive.get_files():
		if f.begins_with("models/"): bytes=archive.read_file(f);break
	archive.close()
	if not studio.add_glb("Layout fixture.glb",bytes): quit(1);return
	await settle()
	check_fit(studio.tabs,[studio.model_list,studio.import_button,studio.model_name,studio.model_category,studio.model_size,studio.model_axis,studio.model_collision,studio.preview_label],"Model settings and preview")
	studio.tabs.current_tab=2
	await settle()
	check_fit(studio.tabs,[studio.group_picker,studio.slot_search,studio.slot_list,studio.target_search,studio.target_list,studio.mapping_summary],"Mappings")
	# The viewport is fixed-aspect; verify another actual window size.
	root.size=Vector2i(1024,576)
	await settle()
	print("Smaller window logical viewport: ",root.get_visible_rect())
	check_fit(studio,[studio.close_button,studio.export_button,studio.install_button,studio.tabs,studio.status],"Compact Pack Studio")
	check_fit(studio.tabs,[studio.group_picker,studio.slot_search,studio.slot_list,studio.target_search,studio.target_list,studio.mapping_summary],"Compact mapping controls")
	print("R31 STUDIO LAYOUT: ",errors," errors / ",checks," checks")
	quit(errors)
