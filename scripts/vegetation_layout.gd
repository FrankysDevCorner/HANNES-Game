extends RefCounted
## Expanded-world layout. The R42 grid remains unchanged at original size.
## Candidate work, accepted instances and triangle budgets are separate.
const MAX_BUDGET_SCALE:=4.0
const MAX_CANDIDATE_MULTIPLIER:=4.0

static func budget_scale(expansion:float)->float:
	return clampf(expansion*expansion,1.0,MAX_BUDGET_SCALE) if is_finite(expansion) else 1.0

static func limits(base:Array,expansion:float)->Array:
	var factor:=budget_scale(expansion)
	return [base[0],floori(float(base[1])*factor),floori(float(base[2])*factor)]

static func candidate_budget(cap:int,density:float)->int:
	return ceili(float(cap)/clampf(density,1.0/MAX_CANDIDATE_MULTIPLIER,1.0))

## Conservative nearest-neighbour support bounds for each active mask.
## Cell jitter never leaves its lattice cell. Empty mask extents need no rays.
static func painted_rect(zone:Dictionary)->Rect2:
	var w:int=zone.width
	var h:int=zone.height
	var lo:=Vector2i(w,h)
	var hi:=Vector2i(-1,-1)
	var data:PackedByteArray=zone.data
	for y in h:
		for x in w:
			if data[y*w+x]==0: continue
			lo=Vector2i(mini(lo.x,x),mini(lo.y,y))
			hi=Vector2i(maxi(hi.x,x),maxi(hi.y,y))
	if hi.x<0: return Rect2()
	var denom:=Vector2(w-1,h-1)
	var left:=(Vector2(lo)-Vector2.ONE*.5).clamp(Vector2.ZERO,denom)/denom
	var right:=(Vector2(hi)+Vector2.ONE*.5).clamp(Vector2.ZERO,denom)/denom
	var r:Rect2=zone.rect
	return Rect2(r.position+left*r.size,(right-left)*r.size)

## Count the union of cells touched by the conservative rectangles, not
## the sum of overlapping masks and not the entire map. Store row intervals
## rather than allocating a world-sized grid (up to 25 million cells).
static func spans(nx:int,nz:int,rects:Array[Rect2])->Dictionary:
	var ranges:Array[Vector4i]=[]
	for rect in rects:
		if not rect.has_area(): continue
		var start:=Vector2i(clampi(floori(rect.position.x*nx),0,nx-1),clampi(floori(rect.position.y*nz),0,nz-1))
		var end:=Vector2i(clampi(ceili(rect.end.x*nx),start.x+1,nx),clampi(ceili(rect.end.y*nz),start.y+1,nz))
		ranges.append(Vector4i(start.x,end.x,start.y,end.y))
	var rows:Array=[]
	var count:=0
	for z in nz:
		var intervals:Array[Vector2i]=[]
		for r in ranges:
			if z>=r.z and z<r.w: intervals.append(Vector2i(r.x,r.y))
		if intervals.is_empty():
			rows.append([])
			continue
		intervals.sort_custom(func(a,b): return a.x<b.x or (a.x==b.x and a.y<b.y))
		var merged:Array[Vector2i]=[]
		var current:Vector2i=intervals[0]
		for i in range(1,intervals.size()):
			var r:Vector2i=intervals[i]
			if r.x<=current.y:
				current.y=maxi(current.y,r.y)
			else:
				merged.append(current)
				count+=current.y-current.x
				current=r
		merged.append(current)
		count+=current.y-current.x
		rows.append(merged)
	return {"rows":rows,"count":count}

static func plan(size:Vector2,target:float,cap:int,rects:Array[Rect2])->Dictionary:
	var spacing:=target
	var nx:=1
	var nz:=1
	var found:Dictionary={}
	for attempt in 16:
		nx=maxi(1,floori(size.x/spacing))
		nz=maxi(1,floori(size.y/spacing))
		found=spans(nx,nz,rects)
		if int(found.count)<=cap: break
		# Coarsen uniformly. A few isolated tiny rectangles can have an
		# integer cell cost larger than their physical area estimate.
		spacing*=maxf(1.05,sqrt(float(found.count)/maxi(1,cap))*1.01)
		if attempt==14: spacing=maxf(size.x,size.y)*2.0
	var cells:=PackedInt32Array()
	assert(int(found.count)<=cap)
	cells.resize(found.count)
	var i:=0
	for z in nz:
		for r in found.rows[z]:
			for x in range(r.x,r.y):
				cells[i]=z*nx+x
				i+=1
	return {"nx":nx,"nz":nz,"cells":cells,"spacing":spacing}
