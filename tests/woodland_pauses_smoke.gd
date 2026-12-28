extends SceneTree
## R35.1: verify the actual embedded PCM, not simply duration or volume.
var errors:=0
var checks:=0
func _initialize() -> void: call_deferred("run")
func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		print("FAIL: ",label)
func sample_peak(data:PackedByteArray,start:float,end:float) -> int:
	var peak:=0
	for offset in range(roundi(start*24000)*4,roundi(end*24000)*4,64):
		peak=maxi(peak,absi(data.decode_s16(offset)))
		peak=maxi(peak,absi(data.decode_s16(offset+2)))
	return peak
func verify(stream:AudioStreamWAV) -> void:
	check(stream!=null,"woodland stream exists")
	if stream==null: return
	check(stream.stereo and stream.mix_rate==24000 and stream.format==AudioStreamWAV.FORMAT_16_BITS,"unchanged stereo PCM16 24 kHz")
	check(is_equal_approx(stream.get_length(),24.0) and stream.data.size()==2304000,"24 second loop")
	check(stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and stream.loop_begin==0 and stream.loop_end==576000,"full loop bounds")
	if stream.data.size()!=2304000: return
	var pcm:=stream.data
	for pause in [Vector2(1.8,6.6),Vector2(8.0,14.1),Vector2(15.65,24.0)]:
		var bytes:=pcm.slice(roundi(pause.x*24000)*4,roundi(pause.y*24000)*4)
		check(bytes.count(0)==bytes.size(),"true silence from %.2f to %.2f seconds"%[pause.x,pause.y])
	for burst in [Vector2(0,1.8),Vector2(6.6,8.0),Vector2(14.1,15.65)]:
		var peak:=sample_peak(pcm,burst.x,burst.y)
		check(peak>1000 and peak<16000,"audible, bounded burst from %.2f to %.2f seconds"%[burst.x,burst.y])
		var start:=roundi(burst.x*24000)*4
		var end:=roundi(burst.y*24000)*4-4
		check(pcm.decode_u32(start)==0 and pcm.decode_u32(end)==0,"zero-valued fade endpoints")
	check(pcm.decode_u32(0)==0 and pcm.decode_u32(pcm.size()-4)==0,"silent loop seam")
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==1 and args[0]=="standalone":
		var scene:=load("res://world.scn") as PackedScene
		var world:=scene.instantiate()
		var player:=world.get_node_or_null("Ambience/woodland") as AudioStreamPlayer
		verify(player.stream as AudioStreamWAV if player!=null else null)
		world.free()
		print("R35.1 WOODLAND EXPORT: ",errors," errors / ",checks," checks")
	else:
		var mixer=load("res://scripts/audio_mixer.gd")
		var stream:AudioStreamWAV=mixer.stream_for("woodland")
		verify(stream)
		check(stream==mixer.stream_for("woodland"),"same cached stream, no new playback logic")
		print("R35.1 WOODLAND: ",errors," errors / ",checks," checks")
	quit(errors)
