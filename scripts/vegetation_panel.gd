extends VBoxContainer
## Only the selected zone is shown. Changes stay in the draft until Apply.
signal preview_category(category:String)
signal changed
signal optimize_requested
signal zone_selected(index: int)
const StudioTheme=preload("res://scripts/studio_theme.gd")
const Config = preload("res://scripts/vegetation_config.gd")
const RenderConfig = preload("res://scripts/vegetation_render_config.gd")
var render_settings: Dictionary = RenderConfig.defaults()
var render_mode: OptionButton
var render_category: OptionButton
var render_chunks: OptionButton
var render_category_label: Label
var render_chunks_label: Label
var optimize_button: Button
var advanced_button: Button
var performance: GridContainer
var source: Dictionary
var recipes: Dictionary
var selected := 0
var syncing := false
var waiting := false
var zone_picker: OptionButton
var zone_title: Label
var zone_tabs: HBoxContainer
var zone_buttons: Array[Button]=[]
var use_mix: CheckBox
var controls: VBoxContainer
var recipe_scroll: ScrollContainer
var densities := {}
var spacings := {}
var category_checks := {}
var seed_input: SpinBox
var variation_input: SpinBox
var rotation_input: CheckBox
var mask_view: TextureRect
var mask_label: Label
var legacy_hint: Label
var coverage_label: Label
var add_category:MenuButton
var category_grid:GridContainer
var empty_mix:Label
var placement_button:Button
var placement:VBoxContainer
var mask_row:HBoxContainer
# Local to this editor session. Removing a category should be reversible.
var previous_density:Dictionary={}
var previous_mix:Dictionary={}

func label(text: String) -> Label:
	var l := Label.new()
	l.text=text
	return l

func _ready() -> void:
	add_theme_constant_override("separation",7)
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	zone_title=label("Vegetation")
	zone_title.add_theme_font_size_override("font_size",19)
	var heading:=HBoxContainer.new()
	add_child(heading)
	zone_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.add_child(zone_title)
	add_category=MenuButton.new()
	add_category.text="+ Add category"
	add_category.flat=false
	add_category.tooltip_text="Add another type to this zone."
	add_category.get_popup().id_pressed.connect(add_selected_category)
	heading.add_child(add_category)
	coverage_label=label("")
	coverage_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	coverage_label.add_theme_font_size_override("font_size",12)
	coverage_label.hide()
	add_child(coverage_label)
	# World-wide performance settings; independent from selected zone.
	optimize_button=Button.new()
	optimize_button.name="OptimizePerformance"
	optimize_button.text="Apply & optimize performance"
	optimize_button.tooltip_text="Compare rendering methods on this device. Models, density, placement and visual quality stay unchanged."
	optimize_button.pressed.connect(func(): optimize_requested.emit())
	add_child(optimize_button)
	advanced_button=Button.new()
	advanced_button.text="Performance"
	advanced_button.toggle_mode=true
	add_child(advanced_button)
	performance=GridContainer.new()
	performance.columns=2
	add_child(performance)
	performance.hide()
	advanced_button.toggled.connect(func(value:bool):
		if value: placement_button.button_pressed=false
		performance.visible=value
		optimize_button.visible=value and is_visible_in_tree())
	performance.add_child(label("Vegetation renderer"))
	render_mode=OptionButton.new()
	render_mode.tooltip_text="MultiMesh instances all vegetation; Baked combines meshes. Optimize performance can compare them."
	render_mode.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	performance.add_child(render_mode)
	render_category_label=label("Chunk category")
	performance.add_child(render_category_label)
	render_category=OptionButton.new()
	for category in Config.CATEGORIES: render_category.add_item(Config.LABELS.get(category,category))
	render_category.select(0)
	render_category.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	render_category.tooltip_text="Subdivision applies to this category in every vegetation zone. Conifers also controls the default forest."
	performance.add_child(render_category)
	render_chunks_label=label("Chunks / terrain chunk")
	performance.add_child(render_chunks_label)
	render_chunks=OptionButton.new()
	for n in RenderConfig.DIVISIONS: render_chunks.add_item("%d × %d"%[n,n],n)
	render_chunks.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	render_chunks.tooltip_text="More cells improve culling but can increase draw calls. 1 × 1 is the recommended starting point."
	performance.add_child(render_chunks)
	render_mode.item_selected.connect(func(index: int):
		if waiting or syncing: return
		var mode:String=RenderConfig.MODES[render_mode.get_item_id(index)]
		if mode=="grass_only": return
		render_settings.mode=mode
		refresh_mode_options()
		refresh_render()
		changed.emit())
	render_category.item_selected.connect(func(_index: int): refresh_render())
	render_chunks.item_selected.connect(func(index: int):
		if waiting or syncing or render_settings.mode!="instanced": return
		render_settings.divisions[Config.CATEGORIES[render_category.selected]]=render_chunks.get_item_id(index)
		changed.emit())
	zone_picker=OptionButton.new()
	zone_picker.item_selected.connect(select_zone)
	add_child(zone_picker)
	zone_tabs=HBoxContainer.new()
	zone_tabs.add_theme_constant_override("separation",4)
	add_child(zone_tabs)
	zone_tabs.hide()
	mask_row=HBoxContainer.new()
	mask_row.add_theme_constant_override("separation",10)
	add_child(mask_row)
	mask_view=TextureRect.new()
	mask_view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	mask_view.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mask_view.custom_minimum_size=Vector2(58,44)
	mask_view.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	mask_row.add_child(mask_view)
	mask_label=label("White = painted coverage")
	mask_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	mask_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	StudioTheme.muted(mask_label)
	mask_label.add_theme_font_size_override("font_size",12)
	mask_row.add_child(mask_label)
	use_mix=CheckBox.new()
	use_mix.text="Use category mix"
	use_mix.toggled.connect(toggle_mix)
	add_child(use_mix)
	legacy_hint=label("This zone uses a forest preset. Enable the mix to choose individual categories.")
	legacy_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(legacy_hint)
	recipe_scroll=ScrollContainer.new()
	recipe_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	recipe_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(recipe_scroll)
	controls=VBoxContainer.new()
	controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation",4)
	recipe_scroll.add_child(controls)
	# A compact aligned table, scrolling within the existing inspector.
	empty_mix=label("Nothing grows in this zone. Choose Add category to start planting.")
	empty_mix.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	StudioTheme.muted(empty_mix)
	controls.add_child(empty_mix)
	category_grid=GridContainer.new()
	category_grid.columns=3
	category_grid.add_theme_constant_override("h_separation",5)
	category_grid.add_theme_constant_override("v_separation",7)
	category_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	controls.add_child(category_grid)
	for caption in ["Category","Density","Spacing"]:
		var title:=label(caption)
		title.add_theme_font_size_override("font_size",12)
		if caption!="Category": title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		category_grid.add_child(title)
	for category in Config.CATEGORIES:
		var enabled:=CheckBox.new()
		enabled.text=Config.LABELS.get(category,category)
		enabled.add_theme_font_size_override("font_size",13)
		enabled.tooltip_text="Uncheck to remove. Add again to restore density."
		if Config.TREE_CATEGORIES.has(category): enabled.tooltip_text+="\nTree types share a spacing grid."
		enabled.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		enabled.toggled.connect(func(value: bool):
			if syncing or waiting: return
			set_density(category,restored_density(category) if value else 0))
		category_grid.add_child(enabled)
		category_checks[category]=enabled
		var input:=SpinBox.new()
		input.min_value=0
		input.max_value=100
		input.step=1
		input.suffix="%"
		input.custom_minimum_size=Vector2(78,0)
		input.get_line_edit().add_theme_font_size_override("font_size",13)
		input.value_changed.connect(func(value: float): set_density(category,int(value)))
		category_grid.add_child(input)
		densities[category]=input
		var spacing:=SpinBox.new()
		spacing.min_value=Config.MIN_SPACING
		spacing.max_value=Config.MAX_SPACING
		spacing.step=.1
		spacing.suffix="m"
		spacing.custom_minimum_size=Vector2(88,0)
		spacing.get_line_edit().add_theme_font_size_override("font_size",13)
		spacing.tooltip_text="Target spacing in metres at 100% density. Jitter, other types and geometry budgets can change the actual gap."
		spacing.value_changed.connect(func(value: float): set_spacing(category,value))
		category_grid.add_child(spacing)
		spacings[category]=spacing
		for field in [enabled,input.get_line_edit(),spacing.get_line_edit()]:
			field.mouse_entered.connect(preview_category.emit.bind(category))
			field.focus_entered.connect(preview_category.emit.bind(category))
	var explanation:=label("Higher density fills more spots. Smaller spacing puts models closer together.")
	explanation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	explanation.add_theme_font_size_override("font_size",13)
	StudioTheme.muted(explanation)
	controls.add_child(explanation)
	placement=VBoxContainer.new()
	controls.add_child(placement)
	placement.hide()
	placement.add_child(HSeparator.new())
	var variation_row:=HBoxContainer.new()
	var variation_label:=label("Size variation")
	variation_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	variation_row.add_child(variation_label)
	variation_input=SpinBox.new()
	variation_input.min_value=0
	variation_input.max_value=50
	variation_input.step=1
	variation_input.suffix="%"
	variation_input.custom_minimum_size=Vector2(100,0)
	variation_input.value_changed.connect(func(value: float): set_field("variation",int(value)))
	variation_row.add_child(variation_input)
	placement.add_child(variation_row)
	rotation_input=CheckBox.new()
	rotation_input.text="Random rotation"
	rotation_input.toggled.connect(func(value: bool): set_field("random_rotation",value))
	placement.add_child(rotation_input)
	var seed_row:=HBoxContainer.new()
	var seed_label:=label("Seed")
	seed_row.add_child(seed_label)
	seed_input=SpinBox.new()
	seed_input.min_value=0
	seed_input.max_value=2147483647
	seed_input.step=1
	seed_input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	seed_input.value_changed.connect(func(value: float): set_field("seed",int(value)))
	seed_row.add_child(seed_input)
	var reroll:=Button.new()
	reroll.text="Random"
	reroll.pressed.connect(func():
		if not waiting: seed_input.value=randi_range(0,2147483647))
	seed_row.add_child(reroll)
	placement.add_child(seed_row)
	var help:=label("Variation, rotation and seed affect the whole zone. Related types share a placement budget.")
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size",12)
	placement.add_child(help)
	move_child(optimize_button,get_child_count()-1)
	var sections:=HBoxContainer.new()
	add_child(sections)
	placement_button=Button.new()
	placement_button.text="Placement"
	placement_button.toggle_mode=true
	placement_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sections.add_child(placement_button)
	advanced_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	advanced_button.reparent(sections,false)
	placement_button.toggled.connect(func(value:bool):
		if value: advanced_button.button_pressed=false
		placement.visible=value
		use_mix.visible=value or not recipes.has(str(selected))
		if value: reveal_field.call_deferred(seed_input)
		else: recipe_scroll.scroll_vertical=0)
	move_child(performance,get_child_count()-1)

func reveal_field(field:Control)->void:
	if not is_inside_tree(): return
	await get_tree().process_frame
	if is_inside_tree() and field.is_visible_in_tree():
		recipe_scroll.ensure_control_visible(field)

func restored_density(category:String)->int:
	var fallback:=int(Config.DEFAULT_DENSITIES[category])
	return int(previous_density.get(selected,{}).get(category,fallback if fallback>0 else 25))

func add_selected_category(index:int)->void:
	if waiting or syncing or index<0 or index>=Config.CATEGORIES.size() or not recipes.has(str(selected)): return
	var category:String=Config.CATEGORIES[index]
	if recipes[str(selected)].densities[category]>0: return
	set_density(category,restored_density(category))
	preview_category.emit(category)
	reveal_field.call_deferred(densities[category])

func refresh_rows()->void:
	var menu:=add_category.get_popup()
	menu.clear()
	var count:=0
	for i in Config.CATEGORIES.size():
		var category:String=Config.CATEGORIES[i]
		var active:bool=category_checks[category].button_pressed
		for field in [category_checks[category],densities[category],spacings[category]]:
			field.visible=active
		if active: count+=1
		else: menu.add_item(Config.LABELS.get(category,category),i)
	empty_mix.visible=count==0
	category_grid.visible=count>0
	add_category.visible=recipes.has(str(selected)) and menu.item_count>0
	add_category.disabled=waiting

func refresh_mode_options()->void:
	render_mode.clear()
	render_mode.add_item("MultiMesh",RenderConfig.MODES.find("instanced"))
	render_mode.add_item("Baked",RenderConfig.MODES.find("baked"))
	# Old worlds must not be silently switched or lose their performance
	# choices. The retired setting is displayed only as a read-only value.
	if render_settings.mode=="grass_only":
		render_mode.add_item("Legacy (saved)",RenderConfig.MODES.find("grass_only"))
		render_mode.set_item_disabled(render_mode.item_count-1,true)
	render_mode.select(render_mode.get_item_index(RenderConfig.MODES.find(render_settings.mode)))

func refresh_render() -> void:
	var category: String=Config.CATEGORIES[render_category.selected]
	render_chunks.select(RenderConfig.DIVISIONS.find(render_settings.divisions[category]))
	var instanced:bool=render_settings.mode=="instanced"
	render_category_label.visible=instanced
	render_category.visible=instanced
	render_chunks_label.visible=instanced
	render_chunks.visible=instanced
	render_chunks.disabled=waiting or not instanced

func configure_render(settings: Dictionary) -> void:
	render_settings=RenderConfig.validated(settings)
	refresh_mode_options()
	refresh_render()

func configure_coverage(vegetation:Node) -> void:
	coverage_label.hide()
	if vegetation==null: return
	var budget:float=float(vegetation.get_meta("vegetation_budget_scale",1.0))
	if budget<=1.0: return
	var stats:Dictionary=vegetation.get_meta("scatter_grid_stats",{})
	var summary:="Current scene: vegetation budget ×%.1f"%budget
	var limited:=PackedStringArray()
	for family in stats:
		if stats[family].limited: limited.append(family)
	if not limited.is_empty(): summary+="
Budget limited: "+", ".join(limited)
	coverage_label.text=summary
	coverage_label.tooltip_text="Grid spacing is not the final gap: density, masks, shorelines and slopes also affect coverage. Counts reflect the last applied world."
	coverage_label.show()

func configure(data: Dictionary,staged: Dictionary) -> void:
	source=data
	previous_density.clear()
	previous_mix.clear()
	recipes=staged
	zone_picker.clear()
	var count:=Config.zone_count(data)
	zone_title.text="Vegetation" if count==1 else "%d zones"%count
	for button in zone_buttons:
		zone_tabs.remove_child(button)
		button.queue_free()
	zone_buttons.clear()
	var direct_tabs:=data.has("vegetation_zones") and count>=2 and count<=3
	zone_picker.visible=count>1 and not direct_tabs
	zone_tabs.visible=direct_tabs
	var group:=ButtonGroup.new()
	for i in count:
		var zone_name:="Zone %02d"%(i+1) if data.has("vegetation_zones") else "Automatic coverage"
		zone_picker.add_item(zone_name)
		if direct_tabs:
			var button:=Button.new()
			button.text=zone_name
			button.toggle_mode=true
			button.button_group=group
			button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			button.pressed.connect(select_zone.bind(i))
			zone_tabs.add_child(button)
			zone_buttons.append(button)
	if zone_picker.item_count>0:
		zone_picker.select(0)
		selected=0
		if not zone_buttons.is_empty(): zone_buttons[0].set_pressed_no_signal(true)
		refresh()

func select_zone(index: int) -> void:
	if waiting or index<0 or index>=zone_picker.item_count: return
	selected=index
	zone_picker.select(index)
	if not zone_buttons.is_empty(): zone_buttons[index].set_pressed_no_signal(true)
	refresh()
	zone_selected.emit(index)

func refresh() -> void:
	syncing=true
	var active:=recipes.has(str(selected))
	use_mix.set_pressed_no_signal(active)
	use_mix.visible=not active or placement_button.button_pressed
	placement_button.visible=active
	recipe_scroll.scroll_vertical=0
	legacy_hint.visible=not active
	controls.visible=active
	recipe_scroll.visible=active
	var recipe: Dictionary=recipes.get(str(selected),Config.starter_recipe(source,selected))
	for category in Config.CATEGORIES:
		densities[category].value=recipe.densities[category]
		spacings[category].value=recipe.spacing[category]
		category_checks[category].set_pressed_no_signal(int(recipe.densities[category])>0)
		densities[category].editable=not waiting and int(recipe.densities[category])>0
		spacings[category].editable=not waiting and int(recipe.densities[category])>0
	refresh_rows()
	seed_input.value=recipe.seed
	variation_input.value=recipe.variation
	rotation_input.button_pressed=recipe.random_rotation
	mask_row.visible=source.has("vegetation_zones")
	if source.has("vegetation_zones"):
		var zone: Dictionary=source.vegetation_zones.zones[selected]
		var image:=Image.create_from_data(int(zone.width),int(zone.height),false,Image.FORMAT_L8,Marshalls.base64_to_raw(zone.weights))
		mask_view.texture=ImageTexture.create_from_image(image)
		mask_label.text="White = painted coverage"
		mask_label.tooltip_text=""
		if Config.integer(zone.get("seed"),0,2147483647):
			mask_label.tooltip_text="Original Studio seed %d"%int(zone.seed)
		mask_view.show()
		mask_label.show()
	else:
		mask_view.hide()
		mask_label.hide()
	syncing=false

func toggle_mix(value: bool) -> void:
	if syncing or waiting: return
	if value:
		if not recipes.has(str(selected)):
			recipes[str(selected)]=previous_mix.get(selected,Config.starter_recipe(source,selected)).duplicate(true)
	else:
		if recipes.has(str(selected)): previous_mix[selected]=recipes[str(selected)].duplicate(true)
		recipes.erase(str(selected))
		placement_button.button_pressed=false
	refresh()
	changed.emit()

func set_density(category: String,value: int) -> void:
	if syncing or waiting or not recipes.has(str(selected)): return
	var before:=int(recipes[str(selected)].densities[category])
	if value==0 and before>0:
		if not previous_density.has(selected): previous_density[selected]={}
		previous_density[selected][category]=before
	recipes[str(selected)].densities[category]=value
	densities[category].set_value_no_signal(value)
	category_checks[category].set_pressed_no_signal(value>0)
	densities[category].editable=not waiting and value>0
	spacings[category].editable=not waiting and value>0
	if (before>0)!=(value>0): refresh_rows()
	changed.emit()

func set_spacing(category: String,value: float) -> void:
	if syncing or waiting or not recipes.has(str(selected)) or not Config.spacing_valid(value): return
	recipes[str(selected)].spacing[category]=value
	spacings[category].set_value_no_signal(value)
	changed.emit()

func set_field(key: String,value: Variant) -> void:
	if syncing or waiting or not recipes.has(str(selected)): return
	recipes[str(selected)][key]=value
	changed.emit()

func set_waiting(value: bool) -> void:
	waiting=value
	optimize_button.disabled=value
	advanced_button.disabled=value
	placement_button.disabled=value
	add_category.disabled=value
	render_mode.disabled=value
	render_category.disabled=value
	refresh_render()
	zone_picker.disabled=value
	for button in zone_buttons: button.disabled=value
	use_mix.disabled=value
	for category in Config.CATEGORIES:
		category_checks[category].disabled=value
		densities[category].editable=not value and densities[category].value>0
		spacings[category].editable=not value and densities[category].value>0
	seed_input.editable=not value
	variation_input.editable=not value
	rotation_input.disabled=value
