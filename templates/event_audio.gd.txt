extends Node3D
## World-local one-shot dispatcher. Runtime players are never packed with the scene.
## The exported dictionary holds pathless clips, so standalone projects need no Game app.
const LOCAL_EVENTS:=["landing","shot","reload","pickup","objective","failure"]
const EVENTS:=["landing","shot","reload","pickup","objective","failure","zombie"]
const ENEMY_RANGE:=24.0
const ENEMY_VOICES:=3
@export var clips:Dictionary={}
@export_range(0.0,1.0) var events_gain:=0.0
@export_range(0.0,1.0) var enemies_gain:=0.0
var channels:Dictionary={}
var spatial:Array[AudioStreamPlayer3D]=[]
var enemy_cooldowns:Dictionary={}
var counts:Dictionary={}
var enemy_emissions:=0
var last_enemy_position:=Vector3.ZERO

func configure_gains(events:float,enemies:float) -> void:
	events_gain=clampf(events,0.0,1.0)
	enemies_gain=clampf(enemies,0.0,1.0)
	for p in channels.values():
		if events_gain<=0.0: p.stop()
		else: p.volume_db=linear_to_db(events_gain)
	if enemies_gain<=0.0: stop_enemies()
	else:
		for p in spatial: p.volume_db=linear_to_db(enemies_gain*.65)

func play_event(id:String) -> bool:
	if id not in LOCAL_EVENTS or events_gain<=0.0 or not is_inside_tree() or not clips.get(id) is AudioStreamWAV: return false
	var channel:="movement" if id=="landing" else ("weapon" if id in ["shot","reload"] else "feedback")
	var p:AudioStreamPlayer=channels.get(channel)
	if p==null:
		p=AudioStreamPlayer.new()
		p.name=channel.capitalize()
		add_child(p)
		channels[channel]=p
	p.stop()
	p.stream=clips[id]
	p.volume_db=linear_to_db(events_gain)
	p.pitch_scale=1.0
	p.play()
	counts[id]=int(counts.get(id,0))+1
	return true

func emit_enemy(position_world:Vector3,listener_position:Vector3) -> bool:
	if enemies_gain<=0.0 or not is_inside_tree() or not clips.get("zombie") is AudioStreamWAV: return false
	if not position_world.is_finite() or not listener_position.is_finite() or position_world.distance_squared_to(listener_position)>ENEMY_RANGE*ENEMY_RANGE: return false
	var p:AudioStreamPlayer3D=null
	for voice in spatial:
		if not voice.playing:
			p=voice
			break
	if p==null:
		if spatial.size()>=ENEMY_VOICES: return false
		p=AudioStreamPlayer3D.new()
		p.name="EnemyVoice%d"%(spatial.size()+1)
		p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size=4.0
		p.max_distance=ENEMY_RANGE
		p.max_db=0.0
		add_child(p)
		spatial.append(p)
	p.global_position=position_world
	p.volume_db=linear_to_db(enemies_gain*.65)
	# Variation is deterministic and independent of gameplay RNG.
	p.pitch_scale=.94+float(enemy_emissions%5)*.03
	p.stream=clips.zombie
	p.play()
	enemy_emissions+=1
	last_enemy_position=position_world
	return true

# Called by actual active mission AI, not a free-running timer.
# A bounded per-actor cooldown prevents chatter or catch-up bursts.
func tick_enemy(source:Node3D,listener:Node3D,delta:float) -> bool:
	if enemies_gain<=0.0 or not is_instance_valid(source) or not is_instance_valid(listener) or not source.is_inside_tree() or not listener.is_inside_tree() or not is_finite(delta) or delta<=0.0: return false
	var id:=source.get_instance_id()
	if not enemy_cooldowns.has(id) and enemy_cooldowns.size()>=64: return false
	var wait:=float(enemy_cooldowns.get(id,1.2+float(id%5)*.37))-minf(delta,1.0)
	enemy_cooldowns[id]=maxf(0.0,wait)
	if wait>0.0: return false
	enemy_cooldowns[id]=4.5+float(id%7)*.35
	return emit_enemy(source.global_position+Vector3.UP,listener.global_position)

func stop_enemies() -> void:
	for p in spatial: p.stop()
	enemy_cooldowns.clear()

func stop_all() -> void:
	for p in channels.values(): p.stop()
	stop_enemies()
