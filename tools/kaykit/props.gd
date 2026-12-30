extends RefCounted
## Han-dynasty accessories built from low-poly primitives so they match the KayKit models.
##
## Head props are authored relative to the KayKit "head" bone (origin at the neck): the head spans
## roughly x -0.55..0.55, y 0.0..1.08, z -0.5..0.5 with the face towards +Z.
## Hand props are authored in "handslot" space: the grip sits at the origin, the weapon runs along +Y.

const WOOD := "#9a6438"
const STEEL := "#c9d3dc"
const GOLD := "#f2b83d"

static var _mats: Dictionary = {}


static func mat(hex: String, glow: float = 0.0) -> StandardMaterial3D:
	var key := "%s/%s" % [hex, glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = Color(hex)
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


static func _add(parent: Node3D, mesh: Mesh, hex: String, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, glow: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(hex, glow)
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, hex: String, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(parent, m, hex, pos, rot)


static func cyl(parent: Node3D, top: float, bottom: float, height: float, hex: String, pos: Vector3, rot: Vector3 = Vector3.ZERO, sides: int = 8, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return _add(parent, m, hex, pos, rot, scl)


static func ball(parent: Node3D, radius: float, hex: String, pos: Vector3, scl: Vector3 = Vector3.ONE, glow: float = 0.0) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 10
	m.rings = 5
	return _add(parent, m, hex, pos, Vector3.ZERO, scl, glow)


# --------------------------------------------------------------------- head

static func headband(head: Node3D, hex: String) -> void:
	var band := cyl(head, 0.56, 0.59, 0.15, hex, Vector3(0, 0.8, -0.02), Vector3(-5, 0, 0), 14)
	(band.mesh as CylinderMesh).cap_top = false
	(band.mesh as CylinderMesh).cap_bottom = false
	box(head, Vector3(0.14, 0.44, 0.07), hex, Vector3(-0.2, 0.66, -0.62), Vector3(25, 0, -18))
	box(head, Vector3(0.14, 0.38, 0.07), hex, Vector3(0.1, 0.64, -0.62), Vector3(30, 0, 14))


## 黄巾 — a cloth kerchief wrapped over the crown of the head, knotted at the back.
static func kerchief(head: Node3D, hex: String, band: String) -> void:
	ball(head, 0.58, hex, Vector3(0, 0.88, -0.04), Vector3(1.04, 0.56, 1.02))
	cyl(head, 0.595, 0.605, 0.12, band, Vector3(0, 0.86, -0.03), Vector3(-7, 0, 0), 14)
	ball(head, 0.16, hex, Vector3(0, 1.0, -0.6))
	box(head, Vector3(0.15, 0.5, 0.07), hex, Vector3(-0.18, 0.72, -0.68), Vector3(28, 0, -20))
	box(head, Vector3(0.15, 0.42, 0.07), hex, Vector3(0.14, 0.74, -0.68), Vector3(32, 0, 16))


static func turban(head: Node3D, hex: String) -> void:
	ball(head, 0.6, hex, Vector3(0, 0.98, -0.08), Vector3(1.02, 0.64, 1.0))
	cyl(head, 0.6, 0.61, 0.13, hex, Vector3(0, 0.9, -0.06), Vector3(-9, 0, 0), 14)
	ball(head, 0.17, hex, Vector3(0, 1.3, -0.1))


static func crown(head: Node3D, hex: String = GOLD) -> void:
	box(head, Vector3(0.52, 0.3, 0.46), "#3a2b33", Vector3(0, 1.08, -0.08))
	box(head, Vector3(0.62, 0.1, 0.56), hex, Vector3(0, 0.98, -0.08))
	box(head, Vector3(0.1, 0.34, 0.5), hex, Vector3(0, 1.12, -0.06))
	cyl(head, 0.035, 0.035, 1.1, hex, Vector3(0, 1.10, -0.08), Vector3(0, 0, 90), 6)
	ball(head, 0.09, "#e0484a", Vector3(0, 1.00, 0.24))


static func lord_hat(head: Node3D, hex: String) -> void:
	cyl(head, 0.3, 0.44, 0.36, hex, Vector3(0, 1.07, -0.08), Vector3.ZERO, 8)
	box(head, Vector3(0.16, 0.12, 0.72), GOLD, Vector3(0, 1.28, -0.08))
	ball(head, 0.09, "#e0484a", Vector3(0, 1.04, 0.34))


static func scholar_hat(head: Node3D, hex: String) -> void:
	box(head, Vector3(0.74, 0.36, 0.56), hex, Vector3(0, 0.94, -0.1))
	box(head, Vector3(0.62, 0.2, 0.24), hex, Vector3(0, 1.18, -0.2), Vector3(-10, 0, 0))
	box(head, Vector3(0.78, 0.09, 0.6), "#e9e4d4", Vector3(0, 0.78, -0.1))
	box(head, Vector3(0.12, 0.55, 0.06), hex, Vector3(-0.22, 0.68, -0.62), Vector3(20, 0, -12))
	box(head, Vector3(0.12, 0.55, 0.06), hex, Vector3(0.22, 0.68, -0.62), Vector3(20, 0, 12))


static func taoist_hat(head: Node3D, hex: String, trim: String) -> void:
	cyl(head, 0.24, 0.4, 0.66, hex, Vector3(0, 1.20, -0.08), Vector3.ZERO, 6)
	cyl(head, 0.43, 0.43, 0.1, trim, Vector3(0, 0.92, -0.08), Vector3.ZERO, 6)
	ball(head, 0.11, trim, Vector3(0, 1.58, -0.08))


static func bun(head: Node3D, hex: String, ribbon: String) -> void:
	ball(head, 0.3, hex, Vector3(0, 1.26, -0.12))
	cyl(head, 0.19, 0.19, 0.11, ribbon, Vector3(0, 1.08, -0.1))
	cyl(head, 0.03, 0.03, 0.92, GOLD, Vector3(0, 1.3, -0.12), Vector3(0, 0, 76), 6)
	ball(head, 0.08, ribbon, Vector3(0.45, 1.41, -0.12))


static func twin_buns(head: Node3D, hex: String, ribbon: String) -> void:
	for side in [-1.0, 1.0]:
		ball(head, 0.27, hex, Vector3(0.4 * side, 1.12, -0.08))
		cyl(head, 0.17, 0.17, 0.09, ribbon, Vector3(0.34 * side, 0.98, -0.06), Vector3(0, 0, -30 * side))
		box(head, Vector3(0.09, 0.42, 0.05), ribbon, Vector3(0.6 * side, 0.82, -0.08), Vector3(0, 0, 14 * side))


static func plume(head: Node3D, hex: String) -> void:
	cyl(head, 0.07, 0.1, 0.22, GOLD, Vector3(0, 1.26, -0.05))
	ball(head, 0.2, hex, Vector3(0, 1.48, -0.08), Vector3(1, 1.2, 1.1))
	ball(head, 0.15, hex, Vector3(0, 1.4, -0.3))


## 吕布 — two long pheasant feathers sweeping back from the helmet.
static func pheasant(head: Node3D) -> void:
	for side in [-1.0, 1.0]:
		var p := Vector3(0.22 * side, 1.14, 0.05)
		var dir := Vector3(0.14 * side, 0.34, -0.03)
		for i in 7:
			var next: Vector3 = p + dir
			var seg := cyl(head, 0.075 - 0.006 * i, 0.082 - 0.006 * i, dir.length() * 1.15,
				"#d94a35" if i % 2 == 0 else "#f6d9a0", (p + next) * 0.5)
			seg.quaternion = Quaternion(Vector3.UP, dir.normalized())
			p = next
			dir = dir.rotated(Vector3.RIGHT, -0.24)


static func beard(head: Node3D, hex: String, length: String) -> void:
	# moustache
	box(head, Vector3(0.3, 0.09, 0.09), hex, Vector3(-0.14, 0.3, 0.53), Vector3(0, 0, 12))
	box(head, Vector3(0.3, 0.09, 0.09), hex, Vector3(0.14, 0.3, 0.53), Vector3(0, 0, -12))
	match length:
		"long":
			cyl(head, 0.3, 0.04, 0.86, hex, Vector3(0, -0.27, 0.53), Vector3(-7, 0, 0), 6, Vector3(1, 1, 0.45))
			box(head, Vector3(0.62, 0.2, 0.16), hex, Vector3(0, 0.12, 0.45))
		"short":
			cyl(head, 0.34, 0.12, 0.36, hex, Vector3(0, -0.02, 0.45), Vector3.ZERO, 6, Vector3(1, 1, 0.55))
		"wild":
			box(head, Vector3(0.82, 0.26, 0.24), hex, Vector3(0, 0.1, 0.42))
			for i in 7:
				var x := -0.42 + 0.14 * i
				cyl(head, 0.11, 0.0, 0.36, hex, Vector3(x, -0.12 + absf(x) * 0.3, 0.45), Vector3(0, 0, x * 60.0), 5)


static func eyepatch(head: Node3D) -> void:
	box(head, Vector3(0.24, 0.2, 0.05), "#1d1a1f", Vector3(0.22, 0.54, 0.535))
	box(head, Vector3(1.14, 0.06, 0.05), "#1d1a1f", Vector3(0, 0.66, 0.525), Vector3(0, 0, 14))


static func flower(head: Node3D, hex: String) -> void:
	for i in 5:
		var a := TAU * i / 5.0
		ball(head, 0.1, hex, Vector3(-0.5 + cos(a) * 0.11, 0.9 + sin(a) * 0.11, 0.3))
	ball(head, 0.07, GOLD, Vector3(-0.53, 0.9, 0.36))


static func feathers(head: Node3D, hex: String) -> void:
	for i in 3:
		box(head, Vector3(0.12, 0.62, 0.05), hex, Vector3(-0.3 + 0.16 * i, 1.14 + 0.07 * i, -0.45), Vector3(-30, 0, 22 - 16 * i))


# --------------------------------------------------------------------- hands

static func _blade(parent: Node3D, hex: String, points: PackedVector2Array, thickness: float = 0.07) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(points)
	for z in [thickness * 0.5, -thickness * 0.5]:
		for i in tris:
			st.add_vertex(Vector3(points[i].x, points[i].y, z))
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var h := thickness * 0.5
		for v in [Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(b.x, b.y, -h),
				Vector3(a.x, a.y, h), Vector3(b.x, b.y, -h), Vector3(a.x, a.y, -h)]:
			st.add_vertex(v)
	st.generate_normals()
	_add(parent, st.commit(), hex, Vector3.ZERO)


static func _shaft(hand: Node3D, from: float, to: float, hex: String = WOOD) -> void:
	cyl(hand, 0.055, 0.055, to - from, hex, Vector3(0, (from + to) * 0.5, 0), Vector3.ZERO, 6)


static func spear(hand: Node3D, tassel: String = "#d94a35") -> void:
	_shaft(hand, -0.75, 1.45)
	_blade(hand, STEEL, PackedVector2Array([Vector2(-0.13, 1.56), Vector2(0, 1.42), Vector2(0.13, 1.56), Vector2(0, 2.0)]))
	cyl(hand, 0.06, 0.17, 0.22, tassel, Vector3(0, 1.36, 0))


## 张飞 — 丈八蛇矛.
static func serpent_spear(hand: Node3D) -> void:
	_shaft(hand, -0.7, 1.35, "#4a3440")
	_blade(hand, STEEL, PackedVector2Array([
		Vector2(-0.07, 1.34), Vector2(0.07, 1.34), Vector2(0.22, 1.56), Vector2(-0.02, 1.8), Vector2(0.16, 2.0),
		Vector2(0.0, 2.3), Vector2(0.01, 2.0), Vector2(-0.18, 1.8), Vector2(0.06, 1.56)]), 0.09)
	cyl(hand, 0.08, 0.17, 0.2, "#d94a35", Vector3(0, 1.3, 0))


## 关羽 — 青龙偃月刀.
static func guandao(hand: Node3D) -> void:
	_shaft(hand, -0.7, 1.3, "#7c3b2c")
	cyl(hand, 0.14, 0.11, 0.2, GOLD, Vector3(0, 1.3, 0))
	_blade(hand, STEEL, PackedVector2Array([
		Vector2(-0.06, 1.38), Vector2(0.14, 1.4), Vector2(0.42, 1.68), Vector2(0.46, 2.02), Vector2(0.26, 2.34),
		Vector2(0.14, 2.05), Vector2(-0.02, 1.98), Vector2(-0.2, 2.12), Vector2(-0.14, 1.8), Vector2(-0.1, 1.56)]), 0.1)
	ball(hand, 0.09, "#2fa56a", Vector3(0.02, 1.5, 0.07))


## 吕布 — 方天画戟.
static func halberd(hand: Node3D) -> void:
	_shaft(hand, -0.75, 1.7, "#b4332f")
	_blade(hand, STEEL, PackedVector2Array([Vector2(-0.11, 1.72), Vector2(0.11, 1.72), Vector2(0, 2.28)]))
	for side in [-1.0, 1.0]:
		_blade(hand, STEEL, PackedVector2Array([
			Vector2(0.16 * side, 1.28), Vector2(0.46 * side, 1.4), Vector2(0.55 * side, 1.66),
			Vector2(0.46 * side, 1.95), Vector2(0.2 * side, 2.02), Vector2(0.32 * side, 1.66)]))
		box(hand, Vector3(0.3, 0.06, 0.06), GOLD, Vector3(0.18 * side, 1.66, 0))
	cyl(hand, 0.08, 0.18, 0.22, "#f2b83d", Vector3(0, 1.62, 0))


static func broadsword(hand: Node3D) -> void:
	_shaft(hand, -0.2, 0.2, "#4a3440")
	box(hand, Vector3(0.38, 0.09, 0.14), GOLD, Vector3(0, 0.22, 0))
	_blade(hand, STEEL, PackedVector2Array([
		Vector2(-0.1, 0.26), Vector2(0.12, 0.26), Vector2(0.26, 1.2), Vector2(0.2, 1.52), Vector2(-0.14, 1.28)]), 0.09)


static func bow(hand: Node3D, hex: String = WOOD) -> void:
	var pts: Array[Vector3] = []
	for i in 9:
		var a := lerpf(-1.25, 1.25, i / 8.0)
		pts.append(Vector3(0, sin(a) * 0.95, cos(a) * 0.55 - 0.45))
	for i in 8:
		var seg := cyl(hand, 0.06, 0.06, pts[i].distance_to(pts[i + 1]) * 1.12, hex, (pts[i] + pts[i + 1]) * 0.5, Vector3.ZERO, 6)
		seg.quaternion = Quaternion(Vector3.UP, (pts[i + 1] - pts[i]).normalized())
	cyl(hand, 0.012, 0.012, pts[0].distance_to(pts[8]), "#f4efe0", (pts[0] + pts[8]) * 0.5, Vector3.ZERO, 4)
	cyl(hand, 0.08, 0.08, 0.26, "#c8453a", Vector3(0, 0, 0.1))


## 诸葛亮 — 羽扇.
static func feather_fan(hand: Node3D) -> void:
	_shaft(hand, -0.15, 0.25)
	for i in 7:
		var a := deg_to_rad(-60.0 + 20.0 * i)
		var dir := Vector3(sin(a), cos(a), 0)
		var f := ball(hand, 0.34, "#f6f4ec" if i % 2 == 0 else "#dfe8f0", Vector3(0, 0.3, 0.012 * i) + dir * 0.34, Vector3(0.28, 1.0, 0.1))
		f.rotation.z = -a
	ball(hand, 0.09, "#3f8fb0", Vector3(0, 0.3, 0.08))


static func round_fan(hand: Node3D, hex: String) -> void:
	_shaft(hand, -0.2, 0.4, "#c98d4a")
	cyl(hand, 0.38, 0.38, 0.06, hex, Vector3(0, 0.72, 0), Vector3(90, 0, 0), 12)
	cyl(hand, 0.43, 0.43, 0.04, GOLD, Vector3(0, 0.72, 0), Vector3(90, 0, 0), 12)
	ball(hand, 0.1, "#d9486e", Vector3(0, 0.72, 0.04), Vector3(1, 1, 0.4))


static func gourd(hand: Node3D) -> void:
	ball(hand, 0.3, "#d9a23c", Vector3(0, 0.12, 0.05))
	ball(hand, 0.19, "#d9a23c", Vector3(0, 0.48, 0.05))
	cyl(hand, 0.06, 0.07, 0.18, "#7c4a2d", Vector3(0, 0.7, 0.05))
	cyl(hand, 0.2, 0.2, 0.07, "#d94a35", Vector3(0, 0.33, 0.05))


static func talisman_staff(hand: Node3D, glow: String) -> void:
	_shaft(hand, -0.8, 1.45)
	cyl(hand, 0.2, 0.2, 0.07, GOLD, Vector3(0, 1.45, 0))
	ball(hand, 0.22, glow, Vector3(0, 1.7, 0), Vector3.ONE, 0.7)
	box(hand, Vector3(0.22, 0.52, 0.03), "#f6de7e", Vector3(0.18, 1.16, 0), Vector3(0, 0, 8))
	box(hand, Vector3(0.05, 0.34, 0.035), "#c23a30", Vector3(0.18, 1.16, 0), Vector3(0, 0, 8))
	box(hand, Vector3(0.14, 0.05, 0.035), "#c23a30", Vector3(0.18, 1.2, 0), Vector3(0, 0, 8))
