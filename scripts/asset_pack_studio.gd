extends PanelContainer
## Modal, local-only authoring workspace. No scene/snapshot edits until installation
## and the enclosing world editor's existing Apply & play transaction.
signal closed
signal installed(id: String)
const StudioTheme=preload("res://scripts/studio_theme.gd")
const Draft=preload("res://scripts/asset_pack_draft.gd")
const Packs=preload("res://scripts/asset_packs.gd")
const CustomModel=preload("res://scripts/custom_model.gd")
const Vegetation=preload("res://scripts/vegetation_config.gd")
const GROUPS:=["replacements","vegetation","roles"]
const ROLE_LABELS:={"relay":"Radio relay","battery":"Flashlight battery","threat":"Threat / enemy","weapon":"Action FPS weapon","ammo":"Action FPS ammo","medkit":"Action FPS health kit","food":"Survival food","water":"Survival water","wood":"Survival wood","camp":"Survival unlit fire","campfire":"Survival lit fire","survey_marker":"Exploration survey marker"}
var baseline:Dictionary={}
var draft: RefCounted
var manager: RefCounted
var tabs: TabContainer
var fields: Dictionary={}
var status: Label
var model_list: ItemList
var model_count: Label
var model_details: HBoxContainer
var model_name: LineEdit
var model_category: OptionButton
var model_size: SpinBox
var model_axis: OptionButton
var model_collision: OptionButton
var preview_view: SubViewport
var preview_root: Node3D
var preview_camera: Camera3D
var preview_label: Label
var selected_model:=""
var group_picker: OptionButton
var slot_search: LineEdit
var slot_list: ItemList
var target_search: LineEdit
var target_list: ItemList
var mapping_summary: Label
var selected_slot:=""
var pending_targets: Array=[]
var syncing:=false
var picking:=false
var chooser: FileDialog
var callback: JavaScriptObject
var imported_count:=0
var import_errors: Array[String]=[]
var confirmation: ConfirmationDialog
var import_button: Button
var close_button: Button
var install_button: Button
var export_button: Button

func configure(pack_manager: RefCounted) -> void:
	manager=pack_manager
	draft=Draft.new(manager)
	baseline=draft.manifest.duplicate(true)

func label(parent: Node,text: String) -> Label:
	var l:=Label.new()
	l.text=text
	parent.add_child(l)
	return l

func button(parent: Node,text: String,action: Callable) -> Button:
	var b:=Button.new()
	b.text=text
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func line(parent: Node,placeholder: String,max_len: int=120) -> LineEdit:
	var field:=LineEdit.new()
	field.placeholder_text=placeholder
	field.max_length=max_len
	field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	return field

func box(parent: Node,vertical:=true) -> BoxContainer:
	var b: BoxContainer=VBoxContainer.new() if vertical else HBoxContainer.new()
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.size_flags_vertical=Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("separation",10)
	parent.add_child(b)
	return b

func heading(parent: Node,text: String) -> Label:
	var l:=label(parent,text)
	l.add_theme_font_size_override("font_size",19)
	return l

func option(parent: Node,items: Array) -> OptionButton:
	var o:=OptionButton.new()
	o.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	o.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	for item in items: o.add_item(str(item))
	parent.add_child(o)
	return o

func scroll(parent: Node) -> VBoxContainer:
	var s:=ScrollContainer.new()
	s.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	s.size_flags_vertical=Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return box(s)

func _ready() -> void:
	if draft==null: return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left=18
	offset_top=18
	offset_right=-18
	offset_bottom=-18
	mouse_filter=Control.MOUSE_FILTER_STOP
	theme=StudioTheme.create()
	add_theme_stylebox_override("panel",StudioTheme.surface(StudioTheme.BG))
	var margin:=MarginContainer.new()
	for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,16)
	add_child(margin)
	var body:=box(margin)
	var top:=box(body,false)
	top.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var title:=heading(top,"Create Asset Pack")
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	build_details()
	build_models()
	build_mappings()
	tabs.tab_changed.connect(func(_i: int):
		commit_model()
		refresh_slots())
	status=label(body,"Create a pack using local GLB models or existing catalog assets.")
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y=34
	var footer:=StudioTheme.action_row(body)
	export_button=StudioTheme.action_button(footer,"Export pack…",request_export)
	var hint:=label(footer,"Unmapped slots keep their original models.")
	hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	close_button=StudioTheme.action_button(footer,"Back",request_close)
	close_button.tooltip_text="Return to Assets & Vegetation."
	install_button=StudioTheme.action_button(footer,"Install & Select",request_install,true)
	confirmation=ConfirmationDialog.new()
	confirmation.title="Discard draft?"
	confirmation.dialog_text="Unsaved changes to this asset pack will be discarded. Installed packs and the current world are not changed."
	confirmation.ok_button_text="Discard changes"
	confirmation.cancel_button_text="Keep editing"
	confirmation.confirmed.connect(func(): closed.emit())
	add_child(confirmation)
	refresh_models()
	refresh_slots()

func build_details() -> void:
	var tab:=Control.new()
	tab.name="Pack details"
	tabs.add_child(tab)
	var container:=VBoxContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.offset_left=14
	container.offset_top=14
	container.offset_right=-14
	container.offset_bottom=-14
	tab.add_child(container)
	var form:=scroll(container)
	heading(form,"Identify your pack")
	label(form,"Pack name")
	var name:=line(form,"e.g. Frontier Outpost",60)
	fields.name=name
	name.text_changed.connect(func(value: String):
		var former: String=draft.manifest.id
		var generated: String=Draft.slugify(draft.manifest.name)
		draft.metadata("name",value)
		if former.is_empty() or former==generated:
			fields.id.text=Draft.slugify(value) if not value.strip_edges().is_empty() else ""
			draft.metadata("id",fields.id.text))
	label(form,"Pack ID (unique, lowercase letters, digits and hyphens)")
	var identifier:=line(form,"Generated from pack name",40)
	fields.id=identifier
	identifier.text_changed.connect(func(value: String): draft.metadata("id",value))
	var split:=box(form,false)
	split.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var authors:=box(split)
	label(authors,"Author / creator")
	fields.author=line(authors,"Creator or asset provider",120)
	fields.author.text_changed.connect(func(value: String): draft.metadata("author",value))
	var licenses:=box(split)
	label(licenses,"License")
	fields.license=line(licenses,"e.g. CC0-1.0, MIT, or your license",120)
	fields.license.text_changed.connect(func(value: String): draft.metadata("license",value))
	label(form,"License notice / attribution")
	var notice:=TextEdit.new()
	notice.placeholder_text="Include the required attribution and license notices for your models."
	notice.custom_minimum_size.y=125
	notice.size_flags_vertical=Control.SIZE_EXPAND_FILL
	form.add_child(notice)
	fields.notice=notice
	notice.text_changed.connect(func(): draft.metadata("notice",notice.text))
	label(form,"Only import assets you have permission to use and redistribute.")

func build_models() -> void:
	var tab:=VBoxContainer.new()
	tab.name="Models"
	tabs.add_child(tab)
	var header:=box(tab,false)
	header.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	model_count=label(header,"0 / 16 models")
	model_count.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	import_button=button(header,"Add GLB models…",pick_models)
	button(header,"Remove selected",remove_selected)
	var columns:=box(tab,false)
	var left:=box(columns)
	left.size_flags_stretch_ratio=.32
	model_list=ItemList.new()
	model_list.custom_minimum_size.x=195
	model_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	model_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	model_list.item_selected.connect(select_model_index)
	left.add_child(model_list)
	var right:=box(columns)
	right.size_flags_stretch_ratio=.68
	var form:=scroll(right)
	model_details=box(form,false)
	var settings:=box(model_details)
	settings.size_flags_stretch_ratio=.46
	label(settings,"Display name")
	model_name=line(settings,"Model name",60)
	model_name.text_submitted.connect(func(_s): commit_model())
	model_name.focus_exited.connect(commit_model)
	label(settings,"Category")
	model_category=option(settings,Draft.CATEGORIES)
	model_category.item_selected.connect(func(_i): commit_model())
	label(settings,"Size in metres")
	model_size=SpinBox.new()
	model_size.min_value=.05
	model_size.max_value=20
	model_size.step=.05
	model_size.value=1.0
	settings.add_child(model_size)
	model_size.value_changed.connect(func(_v): commit_model(true))
	label(settings,"Measure size along")
	model_axis=option(settings,["Longest dimension","Height"])
	model_axis.item_selected.connect(func(_i): commit_model(true))
	label(settings,"Collision hint")
	model_collision=option(settings,["None","Static","Trunk"])
	model_collision.item_selected.connect(func(_i): commit_model())
	var visual:=box(model_details)
	visual.size_flags_stretch_ratio=.54
	var sub:=SubViewportContainer.new()
	sub.stretch=true
	sub.custom_minimum_size=Vector2(230,260)
	sub.size_flags_vertical=Control.SIZE_EXPAND_FILL
	visual.add_child(sub)
	preview_view=SubViewport.new()
	preview_view.size=Vector2i(320,300)
	preview_view.own_world_3d=true
	preview_view.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	sub.add_child(preview_view)
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#26383f")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#b7cbd4")
	env.environment.ambient_light_energy=.65
	preview_view.add_child(env)
	var sunlight:=DirectionalLight3D.new()
	sunlight.rotation_degrees=Vector3(-42,-35,0)
	sunlight.light_energy=1.1
	preview_view.add_child(sunlight)
	preview_root=Node3D.new()
	preview_view.add_child(preview_root)
	preview_camera=Camera3D.new()
	preview_camera.current=true
	preview_view.add_child(preview_camera)
	preview_label=label(visual,"Select a model to preview.")
	preview_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	button(visual,"Rotate preview",func(): preview_root.rotation.y+=PI/4)

func build_mappings() -> void:
	var tab:=VBoxContainer.new()
	tab.name="Mappings"
	tabs.add_child(tab)
	var controls:=box(tab,false)
	controls.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	group_picker=option(controls,["Anchor replacements","Vegetation pools","Gameplay roles"])
	group_picker.item_selected.connect(func(_i):
		selected_slot=""
		slot_search.text=""
		refresh_slots())
	button(controls,"Add categorized models to pools",func():
		if not commit_model(): return
		var count: int=draft.auto_pools()
		status.text="%d imported models added to vegetation pools."%count
		refresh_slots())
	var columns:=box(tab,false)
	var slots:=box(columns)
	slots.size_flags_stretch_ratio=.43
	label(slots,"Slot to replace")
	slot_search=line(slots,"Filter slots")
	slot_search.text_changed.connect(func(_s): refresh_slots())
	slot_list=ItemList.new()
	slot_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	slot_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slot_list.item_selected.connect(func(i: int):
		selected_slot=str(slot_list.get_item_metadata(i))
		target_search.text=""
		pending_targets=draft.assignment(group(),selected_slot)
		refresh_targets())
	slots.add_child(slot_list)
	var targets:=box(columns)
	targets.size_flags_stretch_ratio=.57
	label(targets,"Compatible models")
	target_search=line(targets,"Filter models")
	target_search.text_changed.connect(func(_s): refresh_targets())
	target_list=ItemList.new()
	target_list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	target_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	target_list.item_selected.connect(func(i: int):
		if not syncing and group()!="vegetation": pending_targets=[str(target_list.get_item_metadata(i))])
	target_list.multi_selected.connect(func(i: int,selected: bool):
		if syncing or group()!="vegetation": return
		var id:=str(target_list.get_item_metadata(i))
		if selected and not id in pending_targets: pending_targets.append(id)
		elif not selected: pending_targets.erase(id))
	targets.add_child(target_list)
	var actions:=box(targets,false)
	actions.size_flags_vertical=Control.SIZE_SHRINK_END
	button(actions,"Use selected",commit_mapping)
	button(actions,"Restore Original",func():
		if selected_slot.is_empty(): return
		draft.assign(group(),selected_slot,[])
		refresh_slots()
		status.text="Original fallback restored.")
	mapping_summary=label(targets,"Select a slot.")
	mapping_summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func group() -> String:
	return GROUPS[maxi(0,group_picker.selected)]

func refresh_slots() -> void:
	if slot_list==null: return
	var current:=selected_slot
	slot_list.clear()
	var slots: Array=[]
	match group():
		"replacements":
			slots.append({"id":"crate","name":"Default crate"})
			for row in manager.catalog.entries():
				if not str(row.id).begins_with("pack."): slots.append(row)
		"vegetation":
			for cat in Vegetation.CATEGORIES: slots.append({"id":cat,"name":cat})
		"roles":
			for slot in Packs.ROLES: slots.append({"id":slot,"name":ROLE_LABELS[slot]})
	var index:=-1
	var filter:=slot_search.text.to_lower().strip_edges()
	for row in slots:
		if not filter.is_empty() and not filter in str(row.name).to_lower() and not filter in str(row.id).to_lower(): continue
		var mapped: Array=draft.assignment(group(),row.id)
		slot_list.add_item(str(row.name)+("  ·  %d mapped"%mapped.size() if not mapped.is_empty() else ""))
		var i:=slot_list.item_count-1
		slot_list.set_item_metadata(i,row.id)
		if row.id==current: index=i
	if index<0 and slot_list.item_count>0: index=0
	selected_slot=""
	if index>=0:
		slot_list.select(index)
		selected_slot=str(slot_list.get_item_metadata(index))
	pending_targets=draft.assignment(group(),selected_slot)
	refresh_targets()

func refresh_targets() -> void:
	if target_list==null: return
	syncing=true
	target_list.clear()
	target_list.select_mode=ItemList.SELECT_MULTI if group()=="vegetation" else ItemList.SELECT_SINGLE
	var filter:=target_search.text.to_lower().strip_edges()
	if not selected_slot.is_empty():
		for row in draft.rows():
			if not draft.compatible(group(),selected_slot,row.id): continue
			if not filter.is_empty() and not filter in str(row.name).to_lower() and not filter in str(row.id).to_lower() and not filter in str(row.category).to_lower(): continue
			target_list.add_item(str(row.name)+"  ·  "+str(row.category)+("  ·  Imported" if row.get("local",false) else ""))
			var i:=target_list.item_count-1
			target_list.set_item_metadata(i,row.id)
			if row.id in pending_targets: target_list.select(i,false)
	var mapped: Array=draft.assignment(group(),selected_slot)
	var names: Array[String]=[]
	for ref in mapped: names.append(str(draft.lookup_model(ref).get("name",ref)))
	mapping_summary.text="Original fallback" if mapped.is_empty() else "Mapped: "+", ".join(names)
	syncing=false

func commit_mapping() -> void:
	if selected_slot.is_empty() or pending_targets.is_empty():
		status.text="Select one or more compatible models first."
		return
	if not draft.assign(group(),selected_slot,pending_targets):
		status.text=draft.error
		return
	refresh_slots()
	status.text="Mapping saved in draft."

func refresh_models() -> void:
	model_list.clear()
	for m in draft.manifest.models:
		model_list.add_item(m.name+"  ·  "+m.category)
		var i:=model_list.item_count-1
		model_list.set_item_metadata(i,m.id)
		if m.id==selected_model: model_list.select(i)
	model_count.text="%d / %d models"%[draft.manifest.models.size(),Packs.MAX_MODELS]
	model_details.visible=not selected_model.is_empty()

func select_model_index(index: int) -> void:
	if syncing: return
	if not commit_model():
		refresh_models()
		return
	select_model(str(model_list.get_item_metadata(index)))

func select_model(id: String) -> void:
	var m: Dictionary=draft.model(id)
	selected_model=id if not m.is_empty() else ""
	refresh_models()
	if m.is_empty():
		clear_preview()
		return
	syncing=true
	model_name.text=m.name
	model_category.select(Draft.CATEGORIES.find(m.category))
	model_size.value=float(m.size_m)
	model_axis.select(1 if m.size_axis=="height" else 0)
	model_collision.select(["none","static","trunk"].find(m.collision))
	syncing=false
	render_preview()

func commit_model(update_view:=false) -> bool:
	if syncing or selected_model.is_empty(): return true
	var result: bool=draft.update_model(selected_model,model_name.text.strip_edges(),Draft.CATEGORIES[model_category.selected],model_size.value,"height" if model_axis.selected==1 else "longest",["none","static","trunk"][model_collision.selected])
	if not result:
		status.text=draft.error
		return false
	var m: Dictionary=draft.model(selected_model)
	for i in model_list.item_count:
		if model_list.get_item_metadata(i)==selected_model: model_list.set_item_text(i,m.name+"  ·  "+m.category)
	if update_view: render_preview()
	return true

func clear_preview() -> void:
	for child in preview_root.get_children():
		preview_root.remove_child(child)
		child.queue_free()

func render_preview() -> void:
	clear_preview()
	var fitted: Dictionary=draft.preview(selected_model)
	if fitted.is_empty(): return
	preview_root.rotation=Vector3.ZERO
	for r in fitted.records:
		var mesh:=MeshInstance3D.new()
		mesh.mesh=r.mesh
		mesh.material_override=r.override
		mesh.transform=r.transform
		preview_root.add_child(mesh)
	var bounds: AABB=fitted.bounds
	var center:=bounds.get_center()
	var distance:=maxf(.15,bounds.size.length()*1.7)
	preview_camera.near=maxf(.001,distance*.005)
	preview_camera.far=maxf(20,distance*6)
	preview_camera.position=center+Vector3(1,.65,1).normalized()*distance
	preview_camera.look_at(center)
	preview_label.text="%.2f × %.2f × %.2f m  ·  %d triangles"%[bounds.size.x,bounds.size.y,bounds.size.z,fitted.triangles]

func remove_selected() -> void:
	if picking or selected_model.is_empty(): return
	draft.remove_model(selected_model)
	select_model("")
	refresh_slots()
	status.text="Model removed from draft. Its mappings were cleared."

func add_glb(filename: String,bytes: PackedByteArray) -> bool:
	var id: String=draft.add_model(filename,bytes)
	if id.is_empty():
		status.text=draft.error
		return false
	select_model(id)
	refresh_slots()
	status.text="Model added. Set its category, size and collision."
	return true

func set_picking(value: bool) -> void:
	picking=value
	close_button.disabled=value
	import_button.disabled=value
	install_button.disabled=value
	export_button.disabled=value

func pick_models() -> void:
	if picking or not commit_model(): return
	set_picking(true)
	imported_count=0
	import_errors.clear()
	if OS.has_feature("web"):
		callback=JavaScriptBridge.create_callback(receive_models)
		JavaScriptBridge.get_interface("window").hannesPickPackModels(callback)
	else:
		chooser=FileDialog.new()
		chooser.access=FileDialog.ACCESS_FILESYSTEM
		chooser.file_mode=FileDialog.FILE_MODE_OPEN_FILES
		chooser.add_filter("*.glb","Static GLB models")
		add_child(chooser)
		chooser.files_selected.connect(func(paths: PackedStringArray):
			if paths.size()>Packs.MAX_MODELS:
				import_errors.append("Choose at most 16 files at once.")
			else:
				for path in paths:
					var f:=FileAccess.open(path,FileAccess.READ)
					if f==null or f.get_length()>CustomModel.MAX_BYTES: import_errors.append(path.get_file()+": unreadable or larger than 4 MiB")
					elif add_glb(path.get_file(),f.get_buffer(f.get_length())): imported_count+=1
					else: import_errors.append(path.get_file()+": "+draft.error)
			chooser.queue_free()
			finish_import())
		chooser.canceled.connect(func(): chooser.queue_free(); finish_import())
		chooser.popup_centered_ratio(.7)

func receive_models(args: Array) -> void:
	if not picking or not is_inside_tree() or args.size()!=3: return
	match str(args[0]):
		"file":
			if add_glb(str(args[1]),JavaScriptBridge.js_buffer_to_packed_byte_array(args[2])): imported_count+=1
			else: import_errors.append(str(args[1])+": "+draft.error)
		"error": import_errors.append(str(args[1]))
		"done": finish_import()

func finish_import() -> void:
	set_picking(false)
	status.text="%d models imported."%imported_count
	if not import_errors.is_empty(): status.text+=" "+str(import_errors[0]) + (" (+%d more)"%(import_errors.size()-1) if import_errors.size()>1 else "")

func build_pack(validate := true) -> PackedByteArray:
	if not commit_model(): return PackedByteArray()
	var bytes: PackedByteArray=draft.build_bytes(validate)
	if bytes.is_empty():
		status.text=draft.error
		return bytes
	return bytes

func request_install() -> void:
	if picking: return
	var bytes:=build_pack(false)
	if bytes.is_empty(): return
	var id: String=manager.import_bytes(bytes)
	if id.is_empty():
		status.text=manager.error
		return
	draft.dirty=false
	installed.emit(id)

func write_pack(path: String,bytes: PackedByteArray) -> bool:
	if bytes.is_empty(): return false
	var destination:=path if path.to_lower().ends_with(".hannespack") else path+".hannespack"
	var f:=FileAccess.open(destination,FileAccess.WRITE)
	if f==null:
		status.text="Could not write pack."
		return false
	f.store_buffer(bytes)
	if f.get_error()!=OK:
		status.text="Could not write pack."
		return false
	f.close()
	baseline=draft.manifest.duplicate(true)
	status.text="Pack exported: "+destination.get_file()
	draft.dirty=false
	return true

func request_export() -> void:
	if picking: return
	var bytes:=build_pack()
	if bytes.is_empty(): return
	var filename: String=draft.manifest.id+".hannespack"
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes,filename,"application/json")
		baseline=draft.manifest.duplicate(true)
		draft.dirty=false
		status.text="Pack download requested. You can install it or continue editing."
	else:
		set_picking(true)
		chooser=FileDialog.new()
		chooser.access=FileDialog.ACCESS_FILESYSTEM
		chooser.file_mode=FileDialog.FILE_MODE_SAVE_FILE
		chooser.add_filter("*.hannespack","HANNES asset packs")
		chooser.current_file=filename
		add_child(chooser)
		chooser.file_selected.connect(func(path: String): write_pack(path,bytes); chooser.queue_free(); set_picking(false))
		chooser.canceled.connect(func(): chooser.queue_free(); set_picking(false))
		chooser.popup_centered_ratio(.7)

func has_changes()->bool:
	if not selected_model.is_empty() and not draft.model(selected_model).is_empty():
		if model_name.text.strip_edges()!=draft.model(selected_model).name: return true
	return draft.dirty and draft.manifest!=baseline

func request_close() -> void:
	if picking: return
	if confirmation.visible: return
	if has_changes():
		confirmation.popup_centered(Vector2i(480,180))
		confirmation.get_cancel_button().grab_focus()
	else: closed.emit()
