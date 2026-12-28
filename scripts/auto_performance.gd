extends RefCounted
## Local, quality-preserving A/B renderer calibration. Real frame intervals,
## not Engine's smoothed FPS or a guessed GPU utilization. No remote telemetry.
const RenderConfig=preload("res://scripts/vegetation_render_config.gd")
const MIN_IMPROVEMENT:=.10
const MAX_VIEW_REGRESSION:=.05
const MAX_BASELINE_DRIFT:=.15

static func candidates(current:Dictionary,_has_grass:bool,_has_other:bool)->Array[Dictionary]:
	var result:Array[Dictionary]=[current.duplicate(true)]
	var base:=RenderConfig.defaults()
	for category in base.divisions: base.divisions[category]=1
	var modes:=["instanced","baked"]
	for mode in modes:
		var variant:=base.duplicate(true)
		variant.mode=mode
		if not result.has(variant): result.append(variant)
	return result

static func summary(intervals:Array)->Dictionary:
	if intervals.size()<12: return {}
	var sorted:=intervals.duplicate()
	for sample in sorted:
		if not is_finite(sample) or sample<=0.0 or sample>500.0: return {}
	sorted.sort()
	return {"median":sorted[ceili(sorted.size()*.5)-1],"p90":sorted[ceili(sorted.size()*.9)-1]}

static func valid(views:Array)->bool:
	if views.size()!=2: return false
	for view in views:
		if not view is Dictionary: return false
		for field in ["median","p90"]:
			if not view.get(field) is float and not view.get(field) is int: return false
			if not is_finite(float(view[field])) or view[field]<=0.0 or view[field]>500.0: return false
		if view.p90<view.median: return false
	return true

static func stable(first:Array,last:Array)->bool:
	if not valid(first) or not valid(last): return false
	for i in 2:
		for field in ["median","p90"]:
			if absf(float(first[i][field])-float(last[i][field]))/minf(first[i][field],last[i][field])>MAX_BASELINE_DRIFT: return false
	return true

static func score(views:Array)->float:
	return (float(views[0].p90)+float(views[1].p90))*.5

# Choose only an improvement relative to BOTH baseline runs, no meaningful
# deterioration at either view. Capped/tied or interrupted tests keep the current renderer.
static func choose(results:Array,repeat:Array)->int:
	if results.is_empty() or not results[0] is Array or not stable(results[0],repeat): return 0
	var best:=0
	var best_score:=minf(score(results[0]),score(repeat))*(1.0-MIN_IMPROVEMENT)
	for index in range(1,results.size()):
		var sample:Variant=results[index]
		if not sample is Array or not valid(sample): continue
		var competitive:=true
		for i in 2:
			for field in ["median","p90"]:
				if float(sample[i][field])>minf(results[0][i][field],repeat[i][field])*(1.0+MAX_VIEW_REGRESSION): competitive=false
		var candidate_score:=score(sample)
		if competitive and candidate_score<best_score:
			best=index
			best_score=candidate_score
	return best

# Wait for warm-up and sample elapsed wall time between actual process frames.
# A stalled background tab or changed viewport makes the comparison invalid.
static func measure(tree:SceneTree,active:Callable)->Dictionary:
	var start:=Time.get_ticks_usec()
	var frames:=0
	while Time.get_ticks_usec()-start<350000 or frames<8:
		await tree.process_frame
		if not active.call() or Time.get_ticks_usec()-start>2000000: return {}
		frames+=1
	var intervals:Array[float]=[]
	start=Time.get_ticks_usec()
	var last:=start
	while Time.get_ticks_usec()-start<800000 or intervals.size()<12:
		await tree.process_frame
		var now:=Time.get_ticks_usec()
		if not active.call() or now-last>500000 or now-start>3000000: return {}
		intervals.append(float(now-last)*.001)
		last=now
	var stats:=summary(intervals)
	if not stats.is_empty():
		# Developer console only; these are Godot's counters, not GPU usage.
		stats["draw_calls"]=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		stats["primitives"]=int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		stats["physics_ms"]=float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))*1000.0
		stats["process_ms"]=float(Performance.get_monitor(Performance.TIME_PROCESS))*1000.0
		stats["samples"]=intervals.size()
	return stats
