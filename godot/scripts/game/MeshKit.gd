class_name MeshKit
extends RefCounted
## Procedural mesh helpers shared by the arena, the telegraph and the fighters.
##
## Everything is built with `SurfaceTool` from explicit vertices, so there are
## still no imported models. Godot treats **clockwise** triangles as front faces
## (see the "Winding order" note in the Godot 4 docs for `ArrayMesh`), i.e.
## `(b - a) x (c - a)` must point *away* from the visible side. Two emit
## helpers enforce that once and for all:
##
##   `_tri_smooth`  — explicit per-vertex normals for surfaces of revolution
##                    (limbs, cuirass, bowls), so 12–16 segments shade smoothly
##   `_tri_facing`  — winding corrected against an outward direction, followed by
##                    `generate_normals()` for flat plates and facets
##
## Vertex colours carry a bottom-to-top gradient (`col_low` → `col_high`): the
## fighters read it as baked ambient occlusion, the telegraph as soft fill plus a
## bright rim.
##
## Shapes on offer:
##   `lathe`        — surface of revolution from a (radius, height) profile,
##                    closed with `_cap` discs at both ends by default
##   `loft`         — elliptical loft (torso, pelvis) with elliptical end caps
##   `lathe_arc`    — a curved sheet: cylinder segment (scutum, cuffs, sleeves)
##   `prism`        — a closed tube through a list of cross-sections (blades)
##   `arc_sector`   — flat fan on the ground plane (slash telegraph)
##   `spear_wedge`  — flat tapered spike on the ground plane (thrust telegraph)
##   `radius_band`  — flat annulus band (slam telegraph, sand rings)

const UP := Vector3.UP


# ------------------------------------------------------------------ emit ---

## Triangle with explicit normals; used by the smooth lathes.
static func _tri_smooth(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3,
		ca: Color, cb: Color, cc: Color) -> void:
	st.set_normal(na)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_normal(nb)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_normal(nc)
	st.set_color(cc)
	st.add_vertex(c)


## Triangle whose front face points along `outward`, whatever order the caller
## used. Normals come from `generate_normals()` at the end of the build.
static func _tri_facing(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		outward: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	var clockwise: bool = n.dot(outward) <= 0.0
	st.set_color(ca)
	st.add_vertex(a)
	if clockwise:
		st.set_color(cb)
		st.add_vertex(b)
		st.set_color(cc)
		st.add_vertex(c)
	else:
		st.set_color(cc)
		st.add_vertex(c)
		st.set_color(cb)
		st.add_vertex(b)


static func _mix(low: Color, high: Color, t: float) -> Color:
	return low.lerp(high, clampf(t, 0.0, 1.0))


# ----------------------------------------------------------------- lathe ---

## Surface of revolution around +Y. `profile` is an Array of Vector2 where
## `x` is the radius and `y` the height, ordered bottom to top.
static func lathe(profile: Array, segments: int, col_low: Color, col_high: Color,
		cap_bottom: bool = true, cap_top: bool = true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: int = profile.size()
	if rows < 2 or segments < 3:
		return st.commit()
	var segs: int = maxi(3, segments)
	var y_min: float = INF
	var y_max: float = -INF
	for p in profile:
		var v: Vector2 = p
		y_min = minf(y_min, v.y)
		y_max = maxf(y_max, v.y)
	var span: float = maxf(0.001, y_max - y_min)

	var i := 0
	while i < rows - 1:
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		var c0: Color = _mix(col_low, col_high, (p0.y - y_min) / span)
		var c1: Color = _mix(col_low, col_high, (p1.y - y_min) / span)
		# profile slope drives the vertical part of the normal
		var slope: float = (p1.x - p0.x) / maxf(0.0001, p1.y - p0.y)
		var j := 0
		while j < segs:
			var a0: float = TAU * float(j) / float(segs)
			var a1: float = TAU * float(j + 1) / float(segs)
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			var n0 := (d0 - UP * slope).normalized()
			var n1 := (d1 - UP * slope).normalized()
			var a: Vector3 = d0 * p0.x + UP * p0.y
			var b: Vector3 = d1 * p0.x + UP * p0.y
			var c: Vector3 = d1 * p1.x + UP * p1.y
			var d: Vector3 = d0 * p1.x + UP * p1.y
			# wound clockwise seen from outside: (c - a) x (b - a) points *out*
			_tri_smooth(st, a, c, b, n0, n1, n1, c0, c1, c0)
			_tri_smooth(st, a, d, c, n0, n0, n1, c0, c1, c1)
			j += 1
		i += 1

	if cap_bottom and (profile[0] as Vector2).x > 0.001:
		var pb: Vector2 = profile[0]
		_cap(st, pb.x, pb.y, segs, col_low, false)
	if cap_top and (profile[rows - 1] as Vector2).x > 0.001:
		var pt: Vector2 = profile[rows - 1]
		_cap(st, pt.x, pt.y, segs, col_high, true)
	return st.commit()


static func _cap(st: SurfaceTool, radius_v: float, y: float, segs: int,
		col: Color, faces_up: bool) -> void:
	var centre := Vector3(0.0, y, 0.0)
	var out: Vector3 = UP if faces_up else Vector3.DOWN
	var j := 0
	while j < segs:
		var a0: float = TAU * float(j) / float(segs)
		var a1: float = TAU * float(j + 1) / float(segs)
		var p0 := Vector3(cos(a0) * radius_v, y, sin(a0) * radius_v)
		var p1 := Vector3(cos(a1) * radius_v, y, sin(a1) * radius_v)
		if faces_up:
			_tri_smooth(st, centre, p0, p1, out, out, out, col, col, col)
		else:
			_tri_smooth(st, centre, p1, p0, out, out, out, col, col, col)
		j += 1


## Elliptical loft: the body of a torso or a limb. `profile` rows are
## `Vector3(radius_x, y, radius_z)` ordered bottom to top; `bulge_front` and
## `bulge_back` push the +Z / -Z halves outward, which is what carves the
## V-shaped chest and the shoulder blades of the cuirass.
##
## `cap_bottom` / `cap_top` close the tube with elliptical fans. A torso is a
## *closed* volume: without those discs the neck opening is a hole you can see
## the sand through from the 60-degree camera.
static func loft(profile: Array, segments: int, col_low: Color, col_high: Color,
		bulge_front: float = 0.0, bulge_back: float = 0.0,
		cap_bottom: bool = true, cap_top: bool = true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: int = profile.size()
	if rows < 2 or segments < 3:
		return st.commit()
	var segs: int = maxi(3, segments)
	var y_min: float = INF
	var y_max: float = -INF
	for row in profile:
		var v: Vector3 = row
		y_min = minf(y_min, v.y)
		y_max = maxf(y_max, v.y)
	var span: float = maxf(0.001, y_max - y_min)

	var i := 0
	while i < rows - 1:
		var p0: Vector3 = profile[i]
		var p1: Vector3 = profile[i + 1]
		var c0: Color = _mix(col_low, col_high, (p0.y - y_min) / span)
		var c1: Color = _mix(col_low, col_high, (p1.y - y_min) / span)
		# dR/dY of the wall, so the normals lean with the taper
		var slope: float = (maxf(p0.x, p0.z) - maxf(p1.x, p1.z)) / maxf(0.0001, p1.y - p0.y)
		var j := 0
		while j < segs:
			var a0: float = TAU * float(j) / float(segs)
			var a1: float = TAU * float(j + 1) / float(segs)
			var p00 := _ellipse_point(a0, p0, bulge_front, bulge_back)
			var p01 := _ellipse_point(a1, p0, bulge_front, bulge_back)
			var p11 := _ellipse_point(a1, p1, bulge_front, bulge_back)
			var p10 := _ellipse_point(a0, p1, bulge_front, bulge_back)
			var n00 := _ellipse_normal(a0, p0, slope, bulge_front, bulge_back)
			var n01 := _ellipse_normal(a1, p0, slope, bulge_front, bulge_back)
			var n11 := _ellipse_normal(a1, p1, slope, bulge_front, bulge_back)
			var n10 := _ellipse_normal(a0, p1, slope, bulge_front, bulge_back)
			# clockwise seen from outside, same rule as `lathe`
			_tri_smooth(st, p00, p11, p01, n00, n11, n01, c0, c1, c0)
			_tri_smooth(st, p00, p10, p11, n00, n10, n11, c0, c1, c1)
			j += 1
		i += 1

	if cap_bottom:
		_ellipse_cap(st, profile[0], bulge_front, bulge_back, segs, col_low, false)
	if cap_top:
		_ellipse_cap(st, profile[rows - 1], bulge_front, bulge_back, segs, col_high, true)
	return st.commit()


## Flat elliptical disc closing one end of a `loft`, fanned from the centre with
## a single up/down normal so the cap shades as a flat lid.
static func _ellipse_cap(st: SurfaceTool, row: Vector3, bulge_front: float,
		bulge_back: float, segs: int, col: Color, faces_up: bool) -> void:
	var centre := Vector3(0.0, row.y, 0.0)
	var out: Vector3 = UP if faces_up else Vector3.DOWN
	var j := 0
	while j < segs:
		var a0: float = TAU * float(j) / float(segs)
		var a1: float = TAU * float(j + 1) / float(segs)
		var p0 := _ellipse_point(a0, row, bulge_front, bulge_back)
		var p1 := _ellipse_point(a1, row, bulge_front, bulge_back)
		if faces_up:
			_tri_smooth(st, centre, p0, p1, out, out, out, col, col, col)
		else:
			_tri_smooth(st, centre, p1, p0, out, out, out, col, col, col)
		j += 1


static func _ellipse_point(angle: float, row: Vector3, bulge_front: float,
		bulge_back: float) -> Vector3:
	var s: float = sin(angle)
	var grow: float = 1.0
	if s > 0.0:
		grow += bulge_front * pow(s, 2.0)
	else:
		grow += bulge_back * pow(-s, 2.0)
	return Vector3(cos(angle) * row.x, row.y, s * row.z * grow)


## Wall normal of an elliptical loft. The row slope only gives the vertical
## lean; the bulge changes the surface itself, so the tangent is taken
## numerically from `_ellipse_point` and crossed with the vertical tangent. The
## old version ignored the bulge entirely (a dead `grow` variable), which left
## the chest lobes flat-shaded and lit from the wrong side.
static func _ellipse_normal(angle: float, row: Vector3, slope: float,
		bulge_front: float, bulge_back: float) -> Vector3:
	var e := 0.02
	var before := _ellipse_point(angle - e, row, bulge_front, bulge_back)
	var after := _ellipse_point(angle + e, row, bulge_front, bulge_back)
	var tangent_u := (after - before).normalized()
	var radial := Vector3(cos(angle), 0.0, sin(angle))
	# `slope` is -dR/dY, so the vertical tangent is UP + radial * -slope
	var tangent_v := (Vector3.UP - radial * slope).normalized()
	var n := tangent_u.cross(tangent_v).normalized()
	if n.dot(radial) < 0.0:
		n = -n
	return n


## A curved sheet: a cylinder segment of `arc_deg` centred on -Z (straight
## ahead), so a scutum bows away from the bearer. Single sided: use it with a
## `cull_mode = CULL_DISABLED` material.
static func lathe_arc(radius_v: float, half_height: float, arc_deg: float,
		segments: int, col_low: Color, col_high: Color, rows: int = 4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = maxi(2, segments)
	var steps: int = maxi(1, rows)
	var arc: float = deg_to_rad(arc_deg)
	var r := 0
	while r < steps:
		var y0: float = -half_height + 2.0 * half_height * float(r) / float(steps)
		var y1: float = -half_height + 2.0 * half_height * float(r + 1) / float(steps)
		var c0: Color = _mix(col_low, col_high, float(r) / float(steps))
		var c1: Color = _mix(col_low, col_high, float(r + 1) / float(steps))
		var j := 0
		while j < segs:
			var a0: float = -arc * 0.5 + arc * float(j) / float(segs)
			var a1: float = -arc * 0.5 + arc * float(j + 1) / float(segs)
			var d0 := Vector3(sin(a0), 0.0, -cos(a0))
			var d1 := Vector3(sin(a1), 0.0, -cos(a1))
			var a: Vector3 = d0 * radius_v + UP * y0
			var b: Vector3 = d1 * radius_v + UP * y0
			var c: Vector3 = d1 * radius_v + UP * y1
			var d: Vector3 = d0 * radius_v + UP * y1
			_tri_smooth(st, a, b, c, d0, d1, d1, c0, c0, c1)
			_tri_smooth(st, a, c, d, d0, d1, d0, c0, c1, c1)
			j += 1
		r += 1
	return st.commit()


# ----------------------------------------------------------------- prism ---

## Closed tube through a list of cross-sections. `rings` is an Array of Arrays
## of Vector3 (any point count, the shortest ring wins); the ends are capped.
## A ring that collapses to a point tapers the shape into a tip, so a blade can
## simply end narrow.
static func prism(rings: Array, col_low: Color, col_high: Color,
		cap: bool = true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: int = rings.size()
	if rows < 2:
		return st.commit()
	var axis := Vector3.ZERO
	var samples := 0
	for ring in rings:
		for p in ring:
			axis += (p as Vector3)
			samples += 1
	axis /= maxf(1.0, float(samples))

	var i := 0
	while i < rows - 1:
		var ring0: Array = rings[i]
		var ring1: Array = rings[i + 1]
		var n0: int = ring0.size()
		var n1: int = ring1.size()
		var count: int = maxi(n0, n1)
		var c0: Color = _mix(col_low, col_high, float(i) / float(rows - 1))
		var c1: Color = _mix(col_low, col_high, float(i + 1) / float(rows - 1))
		var k := 0
		while k < count:
			var k2: int = (k + 1) % count
			var a: Vector3 = ring0[k % n0]
			var b: Vector3 = ring0[k2 % n0]
			var c: Vector3 = ring1[k2 % n1]
			var d: Vector3 = ring1[k % n1]
			var centre: Vector3 = (a + b + c + d) * 0.25
			var out: Vector3 = centre - axis
			if out.length() < 0.000001:
				out = UP
			out = out.normalized()
			_tri_facing(st, a, b, c, out, c0, c0, c1)
			_tri_facing(st, a, c, d, out, c0, c1, c1)
			k += 1
		i += 1

	if cap:
		_cap_ring(st, rings[0], axis, col_low, false)
		_cap_ring(st, rings[rows - 1], axis, col_high, true)
	st.generate_normals()
	return st.commit()


static func _cap_ring(st: SurfaceTool, ring: Array, axis: Vector3, col: Color,
		forward: bool) -> void:
	var n: int = ring.size()
	if n < 3:
		return
	var centre := Vector3.ZERO
	for p in ring:
		centre += (p as Vector3)
	centre /= float(n)
	var out: Vector3 = centre - axis
	if out.length() < 0.000001:
		out = UP if forward else Vector3.DOWN
	out = out.normalized()
	var i := 0
	while i < n:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % n]
		_tri_facing(st, centre, a, b, out, col, col, col)
		i += 1


## A blade: a tapering hexagonal section (two cutting edges plus a fuller) that
## ends in a needle point. Authored along +Y, edge-to-edge on X, thickness on Z.
static func diamond_blade(length_v: float, half_width: float, thickness: float,
		col_low: Color, col_high: Color) -> ArrayMesh:
	var rings: Array = []
	var steps := 5
	var i := 0
	while i <= steps:
		var t: float = float(i) / float(steps)
		var y: float = length_v * t
		var w: float = half_width * (0.82 + 0.32 * sin(t * PI * 0.55))
		if t > 0.74:
			w = half_width * lerpf(0.98, 0.10, (t - 0.74) / 0.26)
		var th: float = thickness * (1.0 - 0.5 * t)
		rings.append([
			Vector3(0.0, y, th),
			Vector3(w, y, 0.0),
			Vector3(0.0, y, -th),
			Vector3(-w, y, 0.0),
		])
		i += 1
	rings.append([
		Vector3(0.0, length_v * 1.07, thickness * 0.04),
		Vector3(half_width * 0.05, length_v * 1.07, 0.0),
		Vector3(0.0, length_v * 1.07, -thickness * 0.04),
		Vector3(-half_width * 0.05, length_v * 1.07, 0.0),
	])
	return prism(rings, col_low, col_high)


# ------------------------------------------------------- ground-plane art ---

## Flat fan lying in the XZ plane, opening towards -Z (the fighter's forward).
## Two bands: a soft translucent fill and a brighter rim along the outer edge.
static func arc_sector(inner_r: float, outer_r: float, arc_deg: float,
		segments: int, fill: Color, rim: Color, rim_width: float = 0.16) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = maxi(6, segments)
	var arc: float = deg_to_rad(clampf(arc_deg, 10.0, 360.0))
	var rim_r: float = maxf(inner_r + 0.05, outer_r - rim_width)
	var j := 0
	while j < segs:
		var a0: float = -arc * 0.5 + arc * float(j) / float(segs)
		var a1: float = -arc * 0.5 + arc * float(j + 1) / float(segs)
		var d0 := Vector3(sin(a0), 0.0, -cos(a0))
		var d1 := Vector3(sin(a1), 0.0, -cos(a1))
		_quad_up(st, d0 * inner_r, d1 * inner_r, d1 * rim_r, d0 * rim_r, fill, fill)
		_quad_up(st, d0 * rim_r, d1 * rim_r, d1 * outer_r, d0 * outer_r, rim, rim)
		j += 1
	st.generate_normals()
	return st.commit()


## Flat tapered spike for a thrust: a narrow blade of ground light that rounds
## off at the point, opening towards -Z.
static func spear_wedge(length_v: float, half_width: float, tip_depth: float,
		fill: Color, rim: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 10
	var j := 0
	while j < steps:
		var t0: float = float(j) / float(steps)
		var t1: float = float(j + 1) / float(steps)
		var w0: float = _wedge_width(t0, half_width)
		var w1: float = _wedge_width(t1, half_width)
		var a := Vector3(-w0, 0.0, -length_v * t0)
		var b := Vector3(w0, 0.0, -length_v * t0)
		var c := Vector3(w1, 0.0, -length_v * t1)
		var d := Vector3(-w1, 0.0, -length_v * t1)
		_quad_up(st, a, b, c, d, fill, fill)
		j += 1
	var tip := Vector3(0.0, 0.0, -length_v - tip_depth)
	_tri_facing(st, Vector3(-half_width * 0.12, 0.0, -length_v),
		Vector3(half_width * 0.12, 0.0, -length_v), tip, UP, rim, rim, rim)
	# bright side edges
	for side in [-1.0, 1.0]:
		var k := 0
		while k < steps:
			var t0: float = float(k) / float(steps)
			var t1: float = float(k + 1) / float(steps)
			if t0 >= 0.8 or t1 >= 0.8:
				k += 1
				continue
			var s: float = float(side)
			var w0: float = _wedge_width(t0, half_width)
			var w1: float = _wedge_width(t1, half_width)
			_quad_up(st, Vector3(s * w0, 0.0, -length_v * t0),
				Vector3(s * (w0 - 0.075), 0.0, -length_v * t0),
				Vector3(s * (w1 - 0.075), 0.0, -length_v * t1),
				Vector3(s * w1, 0.0, -length_v * t1), rim, rim)
			k += 1
	st.generate_normals()
	return st.commit()


static func _wedge_width(t: float, half_width: float) -> float:
	if t < 0.78:
		return half_width * (0.32 + 0.68 * (t / 0.78))
	return half_width * cos((t - 0.78) / 0.22 * PI * 0.5)


## Flat annulus band: the slam telegraph and the sand markings.
static func radius_band(radius_v: float, width: float, segments: int,
		inner_col: Color, outer_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = maxi(8, segments)
	var r0: float = maxf(0.02, radius_v - width * 0.5)
	var r1: float = radius_v + width * 0.5
	var j := 0
	while j < segs:
		var a0: float = TAU * float(j) / float(segs)
		var a1: float = TAU * float(j + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		_quad_up(st, d0 * r0, d1 * r0, d1 * r1, d0 * r1, inner_col, outer_col)
		j += 1
	st.generate_normals()
	return st.commit()


## Quad on the ground plane that always ends up facing the sky, whatever order
## the caller passed the corners in.
static func _quad_up(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		col_a: Color, col_b: Color) -> void:
	_tri_facing(st, a, b, c, UP, col_a, col_b, col_b)
	_tri_facing(st, a, c, d, UP, col_a, col_b, col_b)
