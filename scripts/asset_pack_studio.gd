extends PanelContainer
## Modal, local-only authoring workspace. No scene/snapshot edits until installation
## and the enclosing world editor's existing Apply & play transaction.
signal closed
signal installed(id: String)
signal revision_requested(id:String,bytes:PackedByteArray)
var editing:=""
var focus_model:=""
var replacing:=""
var review:ConfirmationDialog
var replace_button:Button
var remove_button:Button
var delete_button:Button
var incoming:=false
var direct:Dictionary={}
var pending_bytes:=PackedByteArray()
var local:=false
var active:=false
const StudioTheme=preload("res://scripts/studio_theme.gd")
const Draft=preload("res://scripts/asset_pack_draft.gd")
const Packs=preload("res://scripts/asset_packs.gd")
const CustomModel=preload("res://scripts/custom_model.gd")
const Vegetation=preload("res://scripts/vegetation_config.gd")
const GROUPS:=["replacements","vegetation","roles"]
const ROLE_LABELS:={"relay":"Radio relay","battery":"Flashlight battery","threat":"Threat / enemy","weapon":"Action FPS weapon","ammo":"Action FPS ammo","medkit":"Action FPS health kit","food":"Survival food","water":"Survival water","wood":"Survival wood","camp":"Survival unlit fire","campfire":"Survival lit fire","survey_marker":"Exploration survey marker"}
var baseline:Dictionary={}
var original_manifest:Dictionary={}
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
var role_picker:OptionButton
var coverage_label:Label
var coverage_filter:CheckButton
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

func load_pack(id:String,model_id:String,choices:Dictionary,is_active:bool,source:PackedByteArray)->bool:
	var existing:Dictionary=manager.packs[id]
	if not existing.has("source"):
		# A bundled theme is a template, never an update target.
		draft.manifest.version=1
		draft.manifest.erase("style")
		draft.manifest.erase("design")
		for group_id in GROUPS: draft.manifest[group_id]=existing[group_id].duplicate(true)
		draft.manifest.name=existing.name+" copy"
		draft.manifest.id=Draft.slugify(draft.manifest.name)
	else:
		local=existing.has("path")
		active=is_active
		editing=id
		focus_model=model_id
		incoming=not source.is_empty()
		if not draft.reopen(source if incoming else existing.source): return false
		if draft.manifest.id!=id: return false
		for anchor in choices:
			if str(choices[anchor]).begins_with("pack."+id+"."):
				direct[anchor]=str(choices[anchor]).get_slice(".",2)
	baseline=draft.manifest.duplicate(true)
	original_manifest=baseline
	return true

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
	var title:=heading(top,("Review Pack Update" if incoming else "Edit Asset Pack") if editing!="" else "Create Asset Pack")
	if editing!="":
		var summary:=label(top,("Local pack" if local else "World copy")+"   ·   %d direct anchors"%direct.size())
		summary.add_theme_color_override("font_color",StudioTheme.ACCENT)
		delete_button=button(top,"Remove pack…",request_removal)
		delete_button.visible=not incoming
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
		refresh_slots()
		if _i==1: show_usage()
		elif _i==0 and editing!="": status.text="Apply in Assets & Vegetation to save this update.")
	status=label(body,"Create a pack using local GLB models or existing catalog assets.")
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y=34
	var footer:=StudioTheme.action_row(body)
	export_button=StudioTheme.action_button(footer,"Export pack…",request_export)
	var hint:=label(footer,"Unmapped slots keep their original models.")
	hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if editing!="":
		status.text="Changes are staged until Apply. "+("This updates the local pack for other worlds too." if local else "Save Game World to keep this copy. Local packs stay untouched.")
		hint.text="The pack ID stays the same."
	elif manager.deferred: status.text="Apply in Assets & Vegetation to finish installing this pack."
	close_button=StudioTheme.action_button(footer,"Back",request_close)
	close_button.tooltip_text="Return to Assets & Vegetation."
	install_button=StudioTheme.action_button(footer,"Install & Select",request_install,true)
	if editing!="": install_button.text="Use changes"
	elif manager.deferred: install_button.text="Stage pack"
	review=ConfirmationDialog.new()
	review.cancel_button_text="Keep editing"
	review.confirmed.connect(func(): revision_requested.emit(editing,pending_bytes))
	add_child(review)
	confirmation=ConfirmationDialog.new()
	confirmation.title="Discard draft?"
	confirmation.dialog_text="Unsaved changes to this asset pack will be discarded. Installed packs and the current world are not changed."
	confirmation.ok_button_text="Discard changes"
	confirmation.cancel_button_text="Keep editing"
	confirmation.confirmed.connect(func(): closed.emit())
	add_child(confirmation)
	for key in fields: fields[key].text=draft.manifest.get(key,"")
	fields.id.editable=editing.is_empty()
	if not draft.manifest.models.is_empty():
		select_model(focus_model if focus_model!="" else draft.manifest.models[0].id)
		if focus_model!="": tabs.current_tab=1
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
		if editing.is_empty() and (former.is_empty() or former==generated):
			fields.id.text=Draft.slugify(value) if not value.strip_edges().is_empty() else ""
			draft.metadata("id",fields.id.text))
	label(form,"Pack ID (locked to keep model links)" if editing!="" else "Pack ID (unique, lowercase letters, digits and hyphens)")
	var identifier:=line(form,"Generated from pack name",40)
	fields.id=identifier
	identifier.text_changed.connect(func(value: String): draft.metadata("id",value))
	if draft.manifest.version>=2:
		label(form,"Visual style (optional)")
		fields.style=line(form,"e.g. Low-poly woodland, moss green and warm ochre",60)
		fields.style.text_changed.connect(func(value:String): draft.metadata("style",value))
	else:
		label(form,"Legacy v1 pack. Related vegetation categories can share models.")
	if draft.manifest.version==3:
		label(form,"Buildings, bridges, devices and enemies")
		var selector:=OptionButton.new()
		for key in Packs.DESIGNS: selector.add_item(key.replace("-"," ").capitalize())
		selector.select(Packs.DESIGNS.find(draft.manifest.get("design","ember-vale")))
		selector.item_selected.connect(func(i:int): draft.metadata("design",Packs.DESIGNS[i]))
		form.add_child(selector)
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
	model_count=label(header,"Models")
	model_count.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	import_button=button(header,"Add GLB models…",pick_models)
	replace_button=button(header,"Replace GLB…",func(): pick_models(true))
	replace_button.tooltip_text="Keep this model’s ID, size, category, collision and mappings."
	remove_button=button(header,"Remove selected",remove_selected)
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
	var categories:=Draft.CATEGORIES.duplicate()
	categories[categories.find("Trees")]="Broadleaf trees"
	model_category=option(settings,categories)
	model_category.item_selected.connect(category_chosen)
	role_picker=option(settings,["Assign to…"])
	role_picker.fit_to_longest_item=false
	role_picker.tooltip_text="Assign this prop to a role. Manage existing assignments in Mappings."
	role_picker.item_selected.connect(assign_prop)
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

func category_chosen(index:int)->void:
	if syncing or selected_model.is_empty(): return
	var id:=selected_model
	if not commit_model():
		model_category.select(Draft.CATEGORIES.find(draft.model(id).category))
		return
	var cat:String=Draft.CATEGORIES[index]
	if cat!="Props" and draft.manifest.version>=2:
		var refs:Array=draft.assignment("vegetation",cat)
		if not "local:"+id in refs:
			refs.append("local:"+id)
			if not draft.assign("vegetation",cat,refs):
				status.text="Category changed. The "+cat+" pool is full. Choose models in Mappings."
				return
	show_usage()

func refresh_roles()->void:
	role_picker.visible=not selected_model.is_empty() and draft.model(selected_model).category=="Props"
	if not role_picker.visible: return
	role_picker.clear()
	role_picker.add_item("Assign to…")
	for slot in ["crate"]+Packs.ROLES.keys():
		if slot=="threat": continue
		var group_id:="replacements" if slot=="crate" else "roles"
		var current:Array=draft.assignment(group_id,slot)
		var title:String="Default crate" if slot=="crate" else ROLE_LABELS[slot]
		var suffix:="" if current.is_empty() else ("  ·  Assigned" if current[0]=="local:"+selected_model else "  ·  In use")
		role_picker.add_item(title+suffix)
		var i:=role_picker.item_count-1
		role_picker.set_item_metadata(i,slot)
		role_picker.set_item_disabled(i,not current.is_empty())
	role_picker.select(0)

func assign_prop(index:int)->void:
	if index<=0 or syncing or selected_model.is_empty(): return
	var slot:String=role_picker.get_item_metadata(index)
	var section:="replacements" if slot=="crate" else "roles"
	if not commit_model() or not draft.assignment(section,slot).is_empty(): return
	if not draft.assign(section,slot,["local:"+selected_model]):
		status.text=draft.error
		return
	show_usage()

func refresh_coverage()->void:
	var report:=Packs.coverage(draft.manifest)
	coverage_label.text="From this pack    ·    Vegetation %d / %d    ·    Props %d / %d    ·    Enemies use catalog actors"%[report.vegetation,Vegetation.CATEGORIES.size(),report.props,Packs.ROLES.size()]
	coverage_label.tooltip_text="All core static slots use local models." if report.other.is_empty() else "Other sources\n"+"\n".join(report.other)

func build_mappings() -> void:
	var tab:=VBoxContainer.new()
	tab.name="Mappings"
	tabs.add_child(tab)
	coverage_label=label(tab,"")
	coverage_label.add_theme_color_override("font_color",StudioTheme.ACCENT)
	var controls:=box(tab,false)
	controls.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	group_picker=option(controls,["Anchor replacements","Vegetation pools","Gameplay roles"])
	group_picker.item_selected.connect(func(_i):
		selected_slot=""
		slot_search.text=""
		refresh_slots())
	group_picker.select(1)
	coverage_filter=CheckButton.new()
	coverage_filter.text="Show gaps"
	coverage_filter.tooltip_text="Show static slots that still use standard or catalog models."
	coverage_filter.toggled.connect(func(_on): refresh_slots())
	controls.add_child(coverage_filter)
	button(controls,"Fill vegetation",func():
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
	refresh_coverage()
	var current:=selected_slot
	slot_list.clear()
	var slots: Array=[]
	match group():
		"replacements":
			slots.append({"id":"crate","name":"Default crate"})
			for row in manager.catalog.entries():
				if not str(row.id).begins_with("pack."): slots.append(row)
		"vegetation":
			for cat in Vegetation.CATEGORIES: slots.append({"id":cat,"name":Vegetation.LABELS.get(cat,cat)})
		"roles":
			for slot in Packs.ROLES: slots.append({"id":slot,"name":ROLE_LABELS[slot]})
	var index:=-1
	var filter:=slot_search.text.to_lower().strip_edges()
	for row in slots:
		if not filter.is_empty() and not filter in str(row.name).to_lower() and not filter in str(row.id).to_lower(): continue
		var mapped: Array=draft.assignment(group(),row.id)
		var origin:=Packs.source_label(mapped)
		if coverage_filter.button_pressed and (origin=="Pack" or row.id=="threat" or (group()=="replacements" and row.id!="crate")): continue
		slot_list.add_item(str(row.name)+"  ·  "+origin)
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
		var candidates:Array=draft.rows()
		candidates.reverse()
		for row in candidates:
			if not draft.compatible(group(),selected_slot,row.id): continue
			if not filter.is_empty() and not filter in str(row.name).to_lower() and not filter in str(row.id).to_lower() and not filter in str(row.category).to_lower(): continue
			target_list.add_item(str(row.name)+"  ·  "+str(row.category)+("  ·  Imported" if row.get("local",false) else ""))
			var i:=target_list.item_count-1
			target_list.set_item_metadata(i,row.id)
			if row.id in pending_targets: target_list.select(i,false)
	var mapped: Array=draft.assignment(group(),selected_slot)
	var names: Array[String]=[]
	for ref in mapped: names.append(str(draft.lookup_model(ref).get("name",ref)))
	mapping_summary.text="Standard model in use" if mapped.is_empty() else "Using "+", ".join(names).left(90)
	mapping_summary.tooltip_text=", ".join(names)
	if selected_slot.is_empty(): mapping_summary.text="No gaps in this group." if coverage_filter.button_pressed and slot_search.text.is_empty() else "No matching slots."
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
	model_count.text="%d / %d models"%[draft.manifest.models.size(),Packs.model_limit(draft.manifest.version)]
	model_details.visible=not selected_model.is_empty()
	replace_button.disabled=picking or selected_model.is_empty()
	remove_button.disabled=replace_button.disabled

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
	model_size.step=.05 if is_equal_approx(snappedf(m.size_m,.05),m.size_m) else .000001
	model_size.value=float(m.size_m)
	model_axis.select(1 if m.size_axis=="height" else 0)
	model_collision.select(["none","static","trunk"].find(m.collision))
	syncing=false
	render_preview()
	show_usage()

func show_usage()->void:
	if selected_model.is_empty(): return
	refresh_roles()
	var slots:=PackedStringArray()
	for key in GROUPS:
		for slot in draft.manifest[key]:
			if ("local:"+selected_model) in draft.assignment(key,slot):
				slots.append(str(ROLE_LABELS.get(slot,slot)))
	var pins:=direct.values().count(selected_model)
	if pins>0: slots.append("%d direct anchor(s)"%pins)
	var text:="Used by "+", ".join(slots)
	if slots.is_empty():
		text="Choose Assign to… for a prop or select a vegetation category." if role_picker.visible else "Use Mappings to assign this model."
	status.tooltip_text=text
	status.text=text.left(118)+("…" if text.length()>118 else "")

func commit_model(update_view:=false) -> bool:
	if syncing or selected_model.is_empty(): return true
	var original_size:=float(draft.model(selected_model).size_m)
	var size_m:=original_size if is_equal_approx(original_size,model_size.value) else model_size.value
	var result: bool=draft.update_model(selected_model,model_name.text.strip_edges(),Draft.CATEGORIES[model_category.selected],size_m,"height" if model_axis.selected==1 else "longest",["none","static","trunk"][model_collision.selected])
	if not result:
		status.text=draft.error
		return false
	var m: Dictionary=draft.model(selected_model)
	for i in model_list.item_count:
		if model_list.get_item_metadata(i)==selected_model: model_list.set_item_text(i,m.name+"  ·  "+m.category)
	if update_view: render_preview()
	show_usage()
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
	var id: String=draft.add_model(filename,bytes,replacing)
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
	replace_button.disabled=value or selected_model.is_empty()
	remove_button.disabled=replace_button.disabled
	if delete_button!=null: delete_button.disabled=value

func pick_models(single:=false) -> void:
	if picking or not commit_model(): return
	replacing=selected_model if single else ""
	if single and replacing.is_empty(): return
	set_picking(true)
	imported_count=0
	import_errors.clear()
	if OS.has_feature("web"):
		callback=JavaScriptBridge.create_callback(receive_models)
		JavaScriptBridge.get_interface("window").hannesPickPackModels(callback,single)
	else:
		chooser=FileDialog.new()
		chooser.access=FileDialog.ACCESS_FILESYSTEM
		chooser.file_mode=FileDialog.FILE_MODE_OPEN_FILE if single else FileDialog.FILE_MODE_OPEN_FILES
		chooser.add_filter("*.glb","Static GLB models")
		add_child(chooser)
		if single: chooser.file_selected.connect(func(path:String): read_models(PackedStringArray([path])))
		else: chooser.files_selected.connect(read_models)
		chooser.canceled.connect(func(): chooser.queue_free(); finish_import())
		chooser.popup_centered_ratio(.7)

func read_models(paths:PackedStringArray)->void:
	if paths.size()>Packs.model_limit(draft.manifest.version) or (replacing!="" and paths.size()!=1):
		import_errors.append("Choose one replacement or add up to %d models."%Packs.model_limit(draft.manifest.version))
	else:
		for path in paths:
			var f:=FileAccess.open(path,FileAccess.READ)
			if f==null or f.get_length()>CustomModel.MAX_BYTES: import_errors.append(path.get_file()+": unreadable or larger than 4 MiB")
			elif add_glb(path.get_file(),f.get_buffer(f.get_length())): imported_count+=1
			else: import_errors.append(path.get_file()+": "+draft.error)
	chooser.queue_free()
	finish_import()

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
	if replacing!="":
		status.text="GLB replaced. Size, category and mappings kept." if imported_count>0 else "Original GLB kept."
	replacing=""
	if not import_errors.is_empty(): status.text+=" "+str(import_errors[0]) + (" (+%d more)"%(import_errors.size()-1) if import_errors.size()>1 else "")

func build_pack(validate := true) -> PackedByteArray:
	if not commit_model(): return PackedByteArray()
	var bytes: PackedByteArray=draft.build_bytes(validate)
	if bytes.is_empty():
		status.text=draft.error
		return bytes
	return bytes

func review_change(bytes:PackedByteArray,reset_count:int)->void:
	pending_bytes=bytes
	var removing:=bytes.is_empty()
	review.title="Remove pack?" if removing else "Update pack?"
	review.ok_button_text="Stage removal" if removing else "Use changes"
	var lines:=PackedStringArray()
	lines.append(("Remove " if removing else "Update ")+editing+" on Apply.")
	if local: lines.append("This changes the local installation for all worlds.")
	else: lines.append("Only the embedded copy will change.")
	if removing and active: lines.append("The current world will use Ember Vale.")
	if reset_count>0: lines.append("%d direct anchor(s) will return to the default slot."%reset_count)
	if removing and has_changes(): lines.append("Unsaved changes to this draft will be lost.")
	lines.append("Previously saved .hannesworld files stay unchanged.")
	review.dialog_text="\n".join(lines)
	review.popup_centered(Vector2i(530,215))
	review.get_cancel_button().grab_focus()

func request_removal()->void:
	if editing!="" and not picking: review_change(PackedByteArray(),direct.size())

func request_install() -> void:
	if picking: return
	var bytes:=build_pack(false)
	if bytes.is_empty(): return
	if editing!="":
		if not incoming and draft.manifest==original_manifest:
			closed.emit()
			return
		if not manager.validate_bytes(bytes):
			status.text=manager.error
			return
		var lost:=0
		for id in direct.values():
			if draft.model(id).is_empty(): lost+=1
		if lost>0 or incoming: review_change(bytes,lost)
		else: revision_requested.emit(editing,bytes)
		return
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
		status.text="Pack download requested. You can continue editing."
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
	if confirmation.visible or review.visible: return
	if has_changes():
		confirmation.popup_centered(Vector2i(480,180))
		confirmation.get_cancel_button().grab_focus()
	else: closed.emit()
