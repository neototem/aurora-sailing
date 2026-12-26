extends RefCounted
## A course trace in double-precision chart coordinates. When full, simplify
## the oldest half only. The last 33+ km keep their high-resolution detail.
const CAP:=8192
var track_x:=PackedFloat64Array()
var track_z:=PackedFloat64Array()
var _previous:=-1.
var _bearing:=0.
var started:=0.

func sample(nav)->void:
	if _previous>=0. and nav.time-_previous<.49:return
	var x:float=nav.absolute_x()
	var z:float=nav.absolute_z()
	var n:=track_x.size()
	if n>0:
		var d:=Vector2(x-track_x[-1],z-track_z[-1])
		if d.length_squared()<64. and (d.length_squared()<6.25 or absf(angle_difference(_bearing,nav.heading))<.14):return
	else:
		started=nav.time
	_previous=nav.time
	_bearing=nav.heading
	if n>=CAP:
		var x2:=PackedFloat64Array()
		var z2:=PackedFloat64Array()
		for i in range(0,CAP/2,2):
			x2.append(track_x[i])
			z2.append(track_z[i])
		x2.append_array(track_x.slice(CAP/2))
		z2.append_array(track_z.slice(CAP/2))
		track_x=x2
		track_z=z2
	track_x.append(x)
	track_z.append(z)
