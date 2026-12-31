extends SceneTree
# Real 64-chunk flat Studio GLB enlarged to 400 m, actual mode ticks and
# independently exported projects. Also test a real river that spans the map.
var errors:=0
var checks:=0
var app:Node

func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)

func teleport(mode:Node,foot:Vector3)->void:
	mode.player.global_position=foot+Vector3.UP
	mode.player.velocity=Vector3.ZERO

func horizontal(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length()

func pursuit(mode:Node,horror:bool,portable:=false)->void:
	var nav:RefCounted=mode.navigation
	var initial:int=mode.graph.get_point_count()
	var mission:Dictionary=mode.mission.duplicate(true)
	check(nav.initialized and initial==mode.positions.size() and initial<=1225,"small mission graph, active lazy navigator")
	var home:Vector3=mode.positions[0]
	var target:Vector3=nav.ground(Vector2(home.x+150,home.z+60))
	check(target.is_finite() and horizontal(target,home)>150,"far dry target beyond old radius")
	if not target.is_finite():return
	teleport(mode,target)
	var enemy:Node3D=mode.enemy if horror else mode.enemies[0].node
	var start:=enemy.position
	# Disable other enemies in this controlled chase only. The full Action
	# mode regression separately verifies actual multi-enemy gameplay.
	if not horror:
		for i in range(1,mode.enemies.size()):
			var state:Dictionary=mode.enemies[i]
			state.hp=0
			state.area.collision_layer=0
			state.node.hide()
	if horror:
		mode.advance(.1,true)
		check(nav.total_extensions==0 and enemy.position==start,"flashlight freezes the zombie and frontier")
		mode.toggle_light()
	else:
		check(nav.total_extensions==0,"no speculative background expansion")
	mode.advance(.1,false)
	check(nav.total_extensions==0 and enemy.position==start,"paused chase does not extend or move")
	var farthest:=horizontal(enemy.position,home)
	var bounded:=true
	var on_dry:=true
	var goal_reached:=false
	var first_cross:=-1
	var tick:=0
	for i in 2200:
		mode.advance(.05,true)
		bounded=bounded and int(nav.last_probes)<=int(nav.EDGE_BUDGET) and int(nav.last_pops)<=int(nav.POP_BUDGET)
		farthest=maxf(farthest,horizontal(enemy.position,home))
		if first_cross<0 and absf(enemy.position.x-home.x)>51.0:first_cross=i
		if i%20==0:
			var p:Vector3=nav.ground(Vector2(enemy.position.x,enemy.position.z))
			on_dry=on_dry and p.is_finite() and absf(p.y-enemy.position.y)<.2
		if horizontal(enemy.position,target)<2.0:
			tick=i
			goal_reached=true
			break
	check(bounded,"fixed per-update frontier work budget respected")
	check(first_cross>=0 and farthest>140.0 and goal_reached,"actual zombie walks beyond 51 m and pursues across multiple chunks")
	check(on_dry,"actual walked positions stay on terrain")
	check(nav.total_extensions>0 and mode.graph.get_point_count()>initial and mode.graph.get_point_count()<initial+1500,"only requested portion of map expanded")
	check(mode.mission==mission and mode.positions==mission.positions,"mission data and objectives remain unchanged")
	var actual_id:int=nav.closest(target)
	check(not mode.graph.get_point_path(0,actual_id).is_empty() and horizontal(mode.graph.get_point_position(actual_id),target)<3.0,"far reachable point connected to original graph")
	print("R44 ",("HORROR" if horror else "ACTION"),(" EXPORT" if portable else "")," nodes ",initial," -> ",mode.graph.get_point_count()," extensions=",nav.total_extensions," probes=",nav.total_probes," crossed tick=",first_cross," arrived=",tick," distance=",farthest)
	mode.restart()
	check(mode.graph.get_point_count()==initial and mode.navigation.total_extensions==0 and mode.mission==mission,"restart clears runtime expansion but preserves mission")

func river_test(fixture:String)->void:
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(fixture)),"import real river Studio world")
	if app.current_world==null:return
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,{},app.render_settings,app.pack_id,2.0),"enlarge river world")
	check(await app.select_game_mode(2),"start river Action encounter")
	if not is_instance_valid(app.action):return
	var mode:Node=app.action
	var nav:RefCounted=mode.navigation
	var home:Vector3=mode.positions[0]
	var side:=signf(home.x)
	var target:Vector3=nav.ground(Vector2(-side*90.0,80.0))
	check(target.is_finite() and home.x*target.x<0,"dry target on opposite bank")
	if not target.is_finite():return
	for i in 450:nav.advance(target,.05)
	var valid:=true
	for id in mode.graph.get_point_ids():
		var p:Vector3=mode.graph.get_point_position(id)
		if p.x*side<=0 or not nav.dry(Vector2(p.x,p.z),p.y):valid=false
	check(valid and mode.graph.get_point_position(nav.advance(target,.1)).x*side>0,"dynamic graph cannot cross the full-width river")
	check(nav.total_extensions>0,"river search genuinely extends beyond local mission graph")
	print("R44 RIVER initial ",mode.positions.size()," expanded ",mode.graph.get_point_count()," dry bank side ",side)
	await app.select_game_mode(0)

func raster_test()->void:
	# Two-by-two real collision chunks; test navigation on raster as well.
	var n:=129
	var samples:=PackedFloat32Array()
	samples.resize(n*n)
	var spec:={"name":"R44 legacy raster","terrain":{"width":n,"height":n,"size_x":300.0,"size_z":300.0,"height_scale":1.0,"height_offset":0.0},"samples":samples,"spawn":[.5,.5],"spawn_yaw":0,"buildings":[],"bridges":[]}
	check(await app.accept_world(spec),"legacy raster world builds")
	# A solid obstacle outside the original radius. It must not be possible
	# to use a straight path through the wall; its sides remain reachable.
	var wall:=StaticBody3D.new()
	wall.position=Vector3(72,2,0)
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(5,4,36)
	collision.shape=shape
	wall.add_child(collision)
	app.current_world.add_child(wall)
	await physics_frame
	check(await app.select_game_mode(2),"legacy raster Action starts")
	if not is_instance_valid(app.action):return
	var mode:Node=app.action
	var nav:RefCounted=mode.navigation
	var target:Vector3=nav.ground(Vector2(120,0))
	var goal:=-1
	for i in 260:goal=nav.advance(target,.05)
	check(target.is_finite() and goal>=0 and horizontal(mode.graph.get_point_position(goal),target)<3.0,"raster terrain-only layer extends across chunks")
	var route:PackedVector3Array=mode.graph.get_point_path(0,goal)
	var detour:=false
	var clear:=true
	for i in range(1,route.size()):
		var a:=route[i-1]
		var b:=route[i]
		clear=clear and nav.connected(a,b)
		if a.x<75 and b.x>69 and absf(b.z)>18:detour=true
	check(not route.is_empty() and detour and clear,"new edges detour around real collision obstacle beyond old radius")
	check(not nav.ground(Vector2(72,0)).is_finite(),"blocked frontier cells are not added")
	print("R44 RASTER obstacle route ",route.size()," points at ",nav.total_probes," edge probes")
	await app.select_game_mode(0)

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="standalone":
		var world:Node=(load("res://world.scn") as PackedScene).instantiate()
		root.add_child(world)
		await physics_frame
		await physics_frame
		var horror:=args[1]=="horror"
		var mode:=world.get_node("HorrorMode" if horror else "ActionMode")
		check(world.get_node("Terrain").get_child_count()==64,"independent 64 terrain chunks")
		pursuit(mode,horror,true)
		print("R44 STANDALONE ",args[1],": ",errors," errors / ",checks," checks")
		# Let pending audio playback release its stream before engine shutdown.
		world.queue_free()
		await create_timer(0.65).timeout
		quit(errors)
		return
	if args.size()!=3:quit(1);return
	app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.asset_choices.path="user://r44-chase-"+str(Time.get_ticks_usec())+".cfg"
	check(await app.import_studio_world(FileAccess.get_file_as_bytes(args[0])),"import real flat Studio world")
	if app.current_world==null:quit(1);return
	check(await app.apply_asset_choices(app.anchor_choices,app.forest_profile,app.anchor_transforms,{},app.render_settings,app.pack_id,4.0),"enlarge flat world to 400 m")
	check(app.current_world.get_node("Terrain").get_child_count()==64 and app.glb_builder.spec.terrain.size_x==400.0,"64 original chunks, enlarged real geometry")
	for pair in [[2,"action"],[1,"horror"]]:
		check(await app.select_game_mode(pair[0]),"start "+pair[1]+" on large world")
		var mode:Node=app.action if pair[0]==2 else app.horror
		if not is_instance_valid(mode):quit(1);return
		await physics_frame
		pursuit(mode,pair[0]==1)
		check(app.save_project(args[2]+"/"+pair[1]+".zip"),"export portable "+pair[1]+" navigation")
		if pair[0]==2:
			var home:Vector3=mode.positions[0]
			var far:=Vector3(home.x+150,home.y,home.z+60)
			teleport(mode,far)
			var limited:=true
			for i in 800:
				mode.advance(.05,true)
				limited=limited and mode.navigation.last_probes<=mode.navigation.EDGE_BUDGET
			var crossed:=0
			for state in mode.enemies:
				if absf(state.node.position.x-home.x)>51:crossed+=1
			check(crossed>=2 and limited and mode.navigation.total_extensions<150,"multiple zombies share one bounded extension across chunks")
			print("R44 SHARED: ",crossed," zombies crossed old boundary with ",mode.navigation.total_extensions," shared points")
		await app.select_game_mode(0)
	await river_test(args[1])
	await raster_test()
	DirAccess.remove_absolute(app.asset_choices.path)
	print("R44 CHASE NAVIGATION: ",errors," errors / ",checks," checks")
	quit(errors)
