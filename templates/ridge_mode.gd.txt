extends Node3D
## Runtime for Signal Ridge. The packed scene holds only the initial layout.
const Kit=preload("res://scripts/ridge_visuals.gd")
const RANGE:=2.35
const MINE_TIME:=1.15
const CAPACITY:=4
const REGEN:=12.0
const PULSE_RANGE:=12.0
const LOCK_TIME:=1.65
const PICKUP_RADIUS:=3.5
const HOVER:=Vector3.UP*2.35
@export var mission:Dictionary={}
@export var marker_mesh:ArrayMesh
var kit:=Kit.new()
var player:CharacterBody3D
var original_home:Transform3D
var ready_ok:=false
var outcome:="playing"
var positions:PackedVector3Array
var adjacency:Array=[]
var route:PackedInt32Array
var nearest_point:=-1
var uplinks:Array[Dictionary]=[]
var veins:Array[Dictionary]=[]
var drones:Array[Dictionary]=[]
var world_events:RefCounted
var sequence:RefCounted
var cells:=0
var health:=100
var linked:=0
var elapsed:=0.0
var mining:=-1
var progress:=0.0
var pending_use:=false
var pending_emp:=false
var radar:=0.0
var invulnerable:=0.0
var pulse_time:=0.0
var pulse:MeshInstance3D
var paused:=false
var alert:=""
var message:=""
var message_time:=0.0
var extracting:=false
var pickup:Dictionary={}
var remaining:=0.0
var hud:CanvasLayer
var heading:Label
var status:Label
var guide:Label
var prompt:Label
var danger:Label
var result:Label
var meter:ProgressBar
var meter_fill:StyleBoxFlat
var flash:ColorRect

func _ready()->void:
	if mission.is_empty(): return
	player=get_parent().get_node("Player")
	original_home=player.home
	positions=mission.positions
	adjacency.resize(positions.size())
	for i in adjacency.size(): adjacency[i]=[]
	for i in range(0,mission.edges.size(),2):
		var a:int=mission.edges[i]
		var b:int=mission.edges[i+1]
		adjacency[a].append(b)
		adjacency[b].append(a)
	for i in mission.uplinks: uplinks.append(kit.station(self,positions[i],marker_mesh))
	for i in mission.veins: veins.append(kit.vein(self,positions[i]))
	for i in mission.drones: drones.append(kit.drone(self,positions[i]+HOVER))
	pulse=kit.ring(self,1.0,Kit.CYAN)
	if mission.has("objectives"):
		sequence=load("res://scripts/mission_sequence.gd").new()
		sequence.setup(self,mission)
	make_hud()
	if mission.get("rules",{}).has("events"):
		world_events=load("res://scripts/world_events.gd").new()
		world_events.setup(self,"ridge")
	ready_ok=true
	restart()

func restart()->void:
	if not ready_ok: return
	if world_events!=null: world_events.restart()
	if sequence!=null: sequence.restart()
	outcome="playing"
	extracting=false
	remaining=float(mission.rules.get("rescue_seconds",0))
	if not pickup.is_empty(): pickup.node.hide()
	cells=0
	linked=0
	health=100
	elapsed=0.0
	progress=0.0
	mining=-1
	invulnerable=0.0
	pulse_time=0.0
	pulse.hide()
	pending_use=false
	pending_emp=false
	message_time=0.0
	flash.color.a=0
	alert=""
	result.hide()
	radar=0.0
	nearest_point=-1
	var home:=original_home
	home.origin=positions[0]+Vector3.UP*1.1
	var first:Vector3=veins[0].node.position-positions[0]
	first.y=0
	if first.length()>.1: home.basis=Basis.looking_at(first.normalized(),Vector3.UP)
	player.home=home
	player.enabled=true
	player.reset_player()
	for i in uplinks.size(): set_power(i,false)
	for v in veins:
		v.regen=0.0
		v.ore.show()
		v.rim.show()
		v.label.text="GOLD"
	for i in drones.size():
		var d:=drones[i]
		var start:int=mission.drones[i]
		d.merge({"at":start,"next":start,"prior":-1,"stun":0.0,"delay":1.0,"lock":0.0,"chase":false,"visible":false,"beam":0.0},true)
		d.node.position=positions[start]+HOVER
		d.body.position.y=0
		d.body.rotation.z=0
		d.lens.material_override=kit.material(Kit.RED,true)
		d.label.text=""
		d.ray.hide()
	update_hud()

func stop()->void:
	if world_events!=null: world_events.restore()
	ready_ok=false
	player.enabled=true
	player.home=original_home
	player.reset_player()

func set_power(i:int,on:bool)->void:
	var u:=uplinks[i]
	u.online=on
	u.halo.visible=on
	u.lamp.material_override=kit.material(Kit.CYAN if on else Kit.AMBER,true)
	u.label.text=("ONLINE" if on else "UPLINK")+"  %02d"%(i+1)

func _input(event:InputEvent)->void:
	if ready_ok and world_events!=null and outcome=="playing" and world_events.try_device(event):
		get_viewport().set_input_as_handled()
		return
	if not ready_ok or not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode==KEY_R:
		restart()
	elif outcome=="playing" and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		if event.keycode==KEY_E: pending_use=true
		elif event.keycode==KEY_Q: pending_emp=true
		else: return
	else: return
	get_viewport().set_input_as_handled()

func _physics_process(delta:float)->void:
	if ready_ok: advance(delta,Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,Input.is_physical_key_pressed(KEY_E))

func foot()->Vector3:
	return player.global_position-Vector3.UP

func notify(text:String)->void:
	message=text
	message_time=1.6

func nearest(items:Array,kind:String,limit:=INF)->int:
	var index:=-1
	for i in items.size():
		var item:Dictionary=items[i]
		if kind=="ore" and item.regen>0: continue
		if kind=="station" and (item.online or (sequence!=null and (sequence.kind!="power" or i!=sequence.current.slot))): continue
		var distance:=foot().distance_to(item.node.global_position)
		if distance<limit:
			limit=distance
			index=i
	return index

func cell_count(n:int)->String:
	return str(n)+(" cell" if n==1 else " cells")

func power(i:int)->void:
	if i<0 or uplinks[i].online: return
	if cells<mission.rules.charge_cost:
		notify("Mine "+cell_count(mission.rules.charge_cost-cells))
		return
	cells-=mission.rules.charge_cost
	linked+=1
	if world_events!=null: world_events.milestone(positions[mission.uplinks[i]])
	set_power(i,true)
	health=mini(100,health+25)
	notify("Uplink %02d online   ·   Suit repaired"%(i+1))
	if sequence!=null: sequence.advance()
	if (sequence==null and linked==uplinks.size()) or (sequence!=null and sequence.done()):
		complete_goals()
	else: player.play_game_event("objective")

func complete_goals()->void:
	if remaining<=0:
		finish("victory")
		return
	extracting=true
	var at:=positions[mission.extraction]
	if pickup.is_empty():
		pickup=kit.shuttle(self,at,player,PICKUP_RADIUS)
	pickup.node.show()
	pickup.tag.show()
	var approach:=foot()-at
	approach.y=0
	if approach.length_squared()<.1: approach=Vector3.FORWARD
	pickup.ship.rotation.y=atan2(-approach.x,-approach.z)
	message_time=0.0
	radar=0.0
	player.play_game_event("objective")
	update_shuttle()
	update_hud()

func at_pickup()->bool:
	var offset:=foot()-positions[mission.extraction]
	return absf(offset.y)<2.6 and Vector2(offset.x,offset.z).length()<=PICKUP_RADIUS

func update_shuttle()->void:
	var t:=clampf(1.0-remaining/float(mission.rules.rescue_seconds),0,1)
	var glide:=smoothstep(0.0,1.0,t)
	var height:=lerpf(9.0,4.4,glide)+sin(elapsed*2.2)*.1
	var craft:Node3D=pickup.ship
	craft.position=Vector3.UP*height+Vector3.BACK.rotated(Vector3.UP,craft.rotation.y)*5.0*(1.0-glide)
	craft.rotation.x=-.07*sin(PI*t)
	for jet in pickup.jets: jet.scale.y=1.0+.12*sin(elapsed*17.0)
	pickup.wave.position.y=.4+fmod(elapsed,.95)
	pickup.wave.scale=Vector3.ONE*(.64+.35*pickup.wave.position.y)
	pickup.tag.visible=not at_pickup()
	pickup.tag.text="PICKUP  ·  %d s"%ceili(remaining)

func mine(index:int,delta:float)->void:
	if index!=mining:
		progress=0.0
		mining=index
	if index<0 or cells>=CAPACITY: return
	progress+=delta
	if progress<MINE_TIME: return
	progress=0.0
	mining=-1
	cells+=1
	var v:=veins[index]
	v.regen=REGEN
	v.ore.hide()
	v.rim.hide()
	player.play_game_event("pickup")
	notify("+1 energy cell")

func emp()->void:
	if cells==0:
		notify("Mine a cell to use EMP")
		return
	var targets:=0
	for d in drones:
		if d.stun>0 or player.global_position.distance_to(d.node.global_position)>PULSE_RANGE: continue
		d.stun=float(mission.rules.emp_seconds)
		d.lock=0.0
		d.chase=false
		d.visible=false
		d.beam=0.0
		d.ray.hide()
		targets+=1
	if targets==0:
		notify("No active drone within 12 m")
		return
	cells-=1
	pulse_time=.5
	pulse.position=foot()+Vector3.UP*.43
	pulse.show()
	player.play_game_event("objective")
	notify("EMP   ·   %d disabled for %d s"%[targets,mission.rules.emp_seconds])

func advance(dt:float,running:bool,held:bool)->void:
	if outcome!="playing": return
	if not running:
		if world_events!=null: world_events.pause_devices()
		pending_use=false
		pending_emp=false
		if not paused: update_hud()
		paused=true
		return
	if world_events!=null:
		world_events.tick(dt)
		if world_events.devices!=null and world_events.devices.consumed: held=false
	paused=false
	elapsed+=dt
	message_time-=dt
	invulnerable=maxf(0,invulnerable-dt)
	flash.color.a=maxf(0,flash.color.a-dt*.72)
	for v in veins:
		if v.regen>0:
			v.regen=maxf(0,v.regen-dt)
			v.ore.visible=v.regen<=0
			v.rim.visible=v.ore.visible
			v.label.text="GOLD" if v.ore.visible else "%d s"%ceili(v.regen)
	for u in uplinks:
		if u.online: u.halo.position.y=2.75+sin(elapsed*3.0)*.13
	if pending_emp: emp()
	pending_emp=false
	if pulse_time>0:
		pulse_time=maxf(0,pulse_time-dt)
		var radius:=maxf(.1,(1.0-pulse_time*2.0)*PULSE_RANGE)
		pulse.scale=Vector3(radius,1,radius)
		pulse.visible=pulse_time>0
	var was_extracting:=extracting
	var station:=-1 if extracting else nearest(uplinks,"station",RANGE)
	var deposit:=nearest(veins,"ore",RANGE)
	if station>=0 and deposit>=0:
		if foot().distance_to(uplinks[station].node.position)<foot().distance_to(veins[deposit].node.position): deposit=-1
		else: station=-1
	if pending_use and station>=0: power(station)
	pending_use=false
	if outcome!="playing": return
	mine(deposit if held else -1,dt)
	if not extracting and sequence!=null and sequence.tick(foot(),dt):
		sequence.advance()
		if sequence.done():
			complete_goals()
			if outcome!="playing": return
		else: player.play_game_event("objective")
	if was_extracting:
		if at_pickup(): remaining=maxf(0,remaining-dt)
		update_shuttle()
		if remaining<=.00001:
			remaining=0.0
			pickup.tag.hide()
			finish("victory")
			return
	move_drones(dt)
	update_hud()

# One reverse breadth-first search shared by the squad when the player
# changes grid cells. Lock-on also requires a clear ray to the player.
func scan()->void:
	var best:=INF
	var idx:=0
	# The active beacon draws patrols to the pickup, even if the player
	# steps out of the ring. A firing lock still requires line of sight.
	var here:=positions[mission.extraction] if extracting else foot()
	for i in positions.size():
		var distance:=positions[i].distance_squared_to(here)
		if distance<best:
			idx=i
			best=distance
	if idx!=nearest_point:
		nearest_point=idx
		route.resize(positions.size())
		route.fill(-1)
		route[idx]=idx
		var queue:=[idx]
		var head:=0
		while head<queue.size():
			var current:int=queue[head]
			head+=1
			for other in adjacency[current]:
				if route[other]!=-1: continue
				route[other]=current
				queue.append(other)
	for d in drones:
		d.visible=d.stun<=0 and d.node.position.distance_to(player.position)<16.0 and clear_shot(d)
		if extracting: d.chase=d.stun<=0
		elif d.visible: d.chase=true
		elif d.node.position.distance_to(player.position)>21.0 or d.at==idx: d.chase=false

func clear_shot(d:Dictionary)->bool:
	var query:=PhysicsRayQueryParameters3D.create(d.node.global_position,player.global_position)
	query.exclude=[player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func move_drones(dt:float)->void:
	alert=""
	if drones.is_empty(): return
	radar-=dt
	if radar<=0:
		scan()
		radar=.22
	for i in drones.size():
		var d:=drones[i]
		d.stun=maxf(0,d.stun-dt)
		d.delay=maxf(0,d.delay-dt)
		d.beam=maxf(0,d.beam-dt)
		d.ray.visible=d.beam>0
		d.body.position.y=sin(elapsed*3.0+i)*.09-(.8 if d.stun>0 else 0.0)
		d.body.rotation.z=.42 if d.stun>0 else .06*sin(elapsed*2.0+i)
		d.lens.material_override=kit.material(Kit.CYAN if d.stun>0 else Kit.RED,true)
		if d.stun>0:
			d.label.text="EMP  %ds"%ceili(d.stun)
			continue
		var dist:=player.position.distance_to(d.node.position)
		var charging:bool=d.visible and dist<7.5 and d.delay<=0
		if not charging:
			d.lock=0.0
			if d.at==d.next:
				if d.chase: d.next=route[d.at]
				else:
					var links:Array=adjacency[d.at]
					var pick:int=(i+d.at+int(elapsed*.6))%links.size()
					if links[pick]==d.prior: pick=(pick+1)%links.size()
					d.next=links[pick]
			var target:Vector3=positions[d.next]+HOVER
			d.node.position=d.node.position.move_toward(target,dt*mission.rules.drone_speed*(1.0 if d.chase else .55))
			if d.node.position.is_equal_approx(target):
				d.prior=d.at
				d.at=d.next
		var face:Vector3=player.position if d.chase else positions[d.next]
		face.y=d.node.position.y
		if face.distance_to(d.node.position)>.02: d.node.look_at(face)
		d.label.text="!" if d.chase else ""
		if not charging: continue
		d.lock+=dt
		d.label.text="LOCK  %d%%"%mini(100,int(100*d.lock/LOCK_TIME))
		alert="DRONE LOCK   ·   "+("Q  EMP  or  take cover" if cells>0 else "Sprint away or take cover")
		if d.lock<LOCK_TIME: continue
		d.lock=0.0
		d.delay=2.8
		if dist<.02 or not clear_shot(d): continue
		d.beam=.13
		d.ray.visible=true
		d.ray.position=(player.position+d.node.position)*.5
		d.ray.scale=Vector3(.034,.034,dist)
		d.ray.look_at(player.position,Vector3.FORWARD if absf(player.position.y-d.node.position.y)>dist*.99 else Vector3.UP)
		if invulnerable>0: continue
		invulnerable=1.1
		health=maxi(0,health-20)
		flash.color.a=.23
		notify("Drone hit   ·   -20 suit")
		if health<=0:
			finish("defeat")
			return

func finish(state:String)->void:
	outcome=state
	player.enabled=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	player.play_game_event("objective" if state=="victory" else "failure")
	for d in drones: d.ray.hide()
	var success:="CREW EXTRACTED" if extracting else "NETWORK ONLINE"
	result.text=(success if state=="victory" else "SIGNAL LOST")+"\nR   ·   Start again"
	result.show()
	update_hud()

func text_line(pos:Vector2,extent:Vector2,font:int,tint:Color,center:=false)->Label:
	var label:=Label.new()
	label.position=pos
	label.size=extent
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if center:
		label.anchor_left=.5
		label.anchor_right=.5
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",font)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_outline_color",Color("#111d2a"))
	label.add_theme_constant_override("outline_size",5)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(label)
	return label

func make_hud()->void:
	hud=CanvasLayer.new()
	hud.layer=2
	add_child(hud)
	flash=ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color=Color(1,.15,.07,0)
	flash.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(flash)
	var panel:=Panel.new()
	panel.position=Vector2(18,70)
	panel.size=Vector2(374,106)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#0c192be6")
	style.set_corner_radius_all(9)
	style.border_color=Kit.CYAN
	style.border_width_left=4
	panel.add_theme_stylebox_override("panel",style)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	heading=text_line(Vector2(36,78),Vector2(340,24),15,Kit.CYAN)
	status=text_line(Vector2(36,105),Vector2(340,25),18,Color.WHITE)
	guide=text_line(Vector2(36,134),Vector2(340,30),16,Kit.AMBER)
	danger=text_line(Vector2(-330,26),Vector2(660,35),19,Color("#ff9682"),true)
	prompt=text_line(Vector2(-440,-72),Vector2(880,42),19,Color.WHITE,true)
	prompt.anchor_top=1
	prompt.anchor_bottom=1
	meter=ProgressBar.new()
	meter.anchor_left=.5
	meter.anchor_right=.5
	meter.anchor_top=1
	meter.anchor_bottom=1
	meter.position=Vector2(-120,-92)
	meter.size=Vector2(240,10)
	meter.show_percentage=false
	meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var track:=StyleBoxFlat.new()
	track.bg_color=Color("#101b32df")
	track.set_corner_radius_all(5)
	meter.add_theme_stylebox_override("background",track)
	meter_fill=StyleBoxFlat.new()
	meter_fill.set_corner_radius_all(5)
	meter_fill.bg_color=Kit.AMBER
	meter.add_theme_stylebox_override("fill",meter_fill)
	hud.add_child(meter)
	result=text_line(Vector2(-300,-60),Vector2(600,120),34,Kit.CYAN,true)
	result.anchor_top=.5
	result.anchor_bottom=.5

func direction(target:Vector3)->String:
	var offset:=target-foot()
	var local:=player.global_basis.inverse()*Vector3(offset.x,0,offset.z).normalized()
	var arrow:="Ahead" if local.z<-.84 else ("Behind" if local.z>.84 else ("Right" if local.x>0 else "Left"))
	return "%s  ·  %d m"%[arrow,roundi(offset.length())]

func update_hud()->void:
	heading.text="SIGNAL RIDGE     /     %d OF %d ONLINE"%[linked,uplinks.size()]
	status.text="Suit   %d%%      ·      Cells   %d / %d"%[health,cells,CAPACITY]
	meter_fill.bg_color=Kit.CYAN if extracting and progress<=0 else Kit.AMBER
	meter.visible=progress>0 and outcome=="playing" and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED
	meter.value=100*progress/MINE_TIME
	danger.text=alert if outcome=="playing" and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else ""
	if outcome!="playing":
		if extracting: heading.text="SIGNAL RIDGE     /     "+("RESCUED" if outcome=="victory" else "CONTACT LOST")
		prompt.text=""
		guide.text="Run time   %02d:%02d"%[int(elapsed)/60,int(elapsed)%60]
		return
	if extracting:
		var inside:=at_pickup()
		heading.text="SIGNAL RIDGE     /     SHUTTLE INBOUND"
		guide.text=("Hold position  ·  %d s"%ceili(remaining)) if inside else "Pickup   "+direction(positions[mission.extraction])
		if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
			prompt.text="Click to resume   ·   Hold the cyan ring for %d s"%ceili(remaining)
			return
		if progress<=0:
			meter.visible=inside or remaining<float(mission.rules.rescue_seconds)
			meter.value=100.0*(1.0-remaining/float(mission.rules.rescue_seconds))
		if message_time>0: prompt.text=message
		elif inside: prompt.text="Stay in the ring   ·   %d s until pickup"%ceili(remaining)+("   ·   Q   EMP" if cells>0 and not drones.is_empty() else "")
		else:
			var nearby:=nearest(veins,"ore",RANGE)
			prompt.text="Hold E   ·   Mine an extra cell" if nearby>=0 and cells<CAPACITY else "Enter the cyan ring   ·   %d s remaining"%ceili(remaining)
		return
	var ore:=nearest(veins,"ore")
	var station:=nearest(uplinks,"station")
	if sequence!=null and sequence.kind!="power":
		guide.text=sequence.heading()
	elif cells<mission.rules.charge_cost:
		if ore>=0: guide.text="Gold crystal   "+direction(veins[ore].node.position)
		else:
			var first:=REGEN
			for v in veins: first=minf(first,v.regen)
			guide.text="Next crystal in %d s"%ceili(first)
	elif station>=0: guide.text="Uplink %02d   "%(station+1)+direction(uplinks[station].node.position)
	if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
		prompt.text="Click to play    ·    Hold E to mine    ·    E to power    ·    Q for EMP"
		if mission.rules.has("rescue_seconds"): heading.text="SIGNAL RIDGE   /   %d OF %d   /   SHUTTLE  %d s"%[linked,uplinks.size(),mission.rules.rescue_seconds]
		return
	var a:=foot().distance_to(veins[ore].node.position) if ore>=0 else INF
	var b:=foot().distance_to(uplinks[station].node.position) if station>=0 else INF
	if a<RANGE and a<=b:
		prompt.text="Hold E    ·    Mine energy cell" if cells<CAPACITY else "Cells full    ·    Power an uplink"
	elif b<RANGE:
		prompt.text="E    ·    Power uplink    /    "+cell_count(mission.rules.charge_cost) if cells>=mission.rules.charge_cost else "Need "+cell_count(mission.rules.charge_cost-cells)
	elif message_time>0: prompt.text=message
	elif sequence!=null and sequence.kind!="power": prompt.text=sequence.hint(player)
	else: prompt.text="Hold E   Mine     ·     E   Power     ·     Q   EMP  /  1 cell     ·     R   Restart"
