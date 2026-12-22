extends RefCounted
## Round 37 — ЛЕСТНИЦА ПЛОСКИХ СЛОЁВ ЗЕМЛИ.
##
## Всё, что лежит на песке (разметка, следы боя, зоны опасности, контактные
## тени, маркеры бойцов, ауры, телеграфы удара, кольца способностей), — это
## поверхности практически нулевой толщины. Две такие поверхности на одной
## высоте дерутся за буфер глубины, и при движении камеры начинают мерцать.
##
## Правило этого файла: у каждого слоя СВОЯ высота, между соседними слоями
## минимум 2 мм, а у плоских альфа-настилов ещё и `DEPTH_DRAW_DISABLED` плюс
## явный `render_priority`, чтобы порядок отрисовки не зависел от сортировки.
##
## Новый плоский эффект? Возьмите высоту отсюда (или ступень `trace_y()`),
## а не подбирайте число на месте.

## Земля за пределами арены (ниже уровня песка).
const GROUND_Y := -0.05
## Песок/земля арены — верхняя грань диска.
const FLOOR_Y := 0.0
## Каменный бортик по кромке и «пыльная» тень под стеной.
const TRIM_Y := 0.004
## Разметка: S·P·Q·R, концентрические круги, клеймо арены.
const MARK_Y := 0.015
## Основание пула следов боя (борозды, траншеи, кровь, отпечатки).
const TRACE_Y := 0.020
## Ступень между слотами пула: 0.2 мм. 30 слотов занимают 0.0200…0.0258 —
## строго под полосой `FX_*` и зонами опасности, поэтому свежая траншея никогда
## не спорит со старой бороздой.
const TRACE_STEP := 0.0002
const TRACE_SLOTS := 30
## Долгие пятна `Fx.gd` (кровь и задиры) — над пулом следов.
const FX_BLOOD_Y := 0.0272
const FX_SCAR_Y := 0.0278
## Зоны опасности: зыбучка, лава, лунки, кольца костров и жаровен.
const HAZARD_Y := 0.030
## Контактная тень под бойцом.
const SHADOW_Y := 0.0325
## Кольцо игрока, маркеры врагов, дуги здоровья на полу.
const MARKER_Y := 0.035
## Ауры элиты и боссов.
const AURA_Y := 0.040
## Телеграф замаха врага: обязан читаться поверх любых следов.
const TELEGRAPH_Y := 0.055
## Кольца захвата/наведения и подсветка подбора.
const AIM_Y := 0.070
## Крупные кольца способностей (взрыв, власть, парирование).
const RING_Y := 0.090

## Приоритеты отрисовки прозрачных настилов (больше — позже и выше).
const PRIO_BLOOD := 10
const PRIO_SCAR := 11
const PRIO_TRACE := 12
const PRIO_HAZARD := 22
const PRIO_SHADOW := 24
const PRIO_MARK := 26
const PRIO_MARKER := 30
const PRIO_AURA := 32
const PRIO_TELEGRAPH := 40
const PRIO_AIM := 44
const PRIO_RING := 50


## Кэш процедурных нормальных карт: одна арена — одна текстура на песок и одна
## на камень, а не новая на каждый меш.
static var _normal_cache: Dictionary = {}


## Процедурный тайл нормалей из шума: мелкая рябь песка/земли и сколы камня,
## без внешних ассетов. `seamless` + мипмапы, иначе на стыках видна сетка.
static func noise_normal(freq: float, bump: float) -> NoiseTexture2D:
	var key := "%.3f/%.3f" % [freq, bump]
	if _normal_cache.has(key):
		return _normal_cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 3
	n.fractal_gain = 0.5
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.seamless_blend_skirt = 0.2
	tex.as_normal_map = true
	tex.bump_strength = bump
	tex.generate_mipmaps = true
	tex.noise = n
	_normal_cache[key] = tex
	return tex


## Обычный непрозрачный материал. Анизотропия включена всегда: под 54° камерой
## любая текстура без неё начинает «рябить» на движении.
static func solid_mat(color: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = clampf(rough, 0.0, 1.0)
	m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Материал земли: шероховатый (0.85…0.95 — мокрый песок не бывает зеркалом),
## с нормальной картой и повторением по UV, чтобы рябь не «плыла» по диску.
static func ground_mat(color: Color, rough: float = 0.93, freq: float = 0.5,
		bump: float = 0.6, uv_scale: float = 9.0) -> StandardMaterial3D:
	var m := solid_mat(color, clampf(rough, 0.85, 0.95), 0.0)
	m.metallic_specular = 0.12
	m.normal_enabled = true
	m.normal_texture = noise_normal(freq, bump)
	m.normal_scale = 0.85
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	return m


## Материал камня/дерева: та же нормальная карта, но крупнее и злее — на стенах
## и колоннах она даёт сколы, а не «пластиковую» поверхность.
static func stone_mat(color: Color, rough: float = 0.93, freq: float = 1.1,
		bump: float = 0.9, uv_scale: float = 3.0) -> StandardMaterial3D:
	var m := solid_mat(color, rough, 0.0)
	m.normal_enabled = true
	m.normal_texture = noise_normal(freq, bump)
	m.normal_scale = 1.0
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	return m


## Высота слота пула следов. Строго монотонная: два живых следа никогда не
## оказываются на одной плоскости.
static func trace_y(slot: int) -> float:
	var n: int = clampi(slot, 0, TRACE_SLOTS - 1)
	return TRACE_Y + float(n) * TRACE_STEP


## Материал плоской росписи на песке: без записи глубины (аналог Godot
## `DEPTH_DRAW_DISABLED`), без отсечения задних граней, с мипмапами и
## анизотропией, чтобы тонкие линии не «рябили» на ходу камеры.
static func paint_material(color: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = prio
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.disable_receive_shadows = true
	return m


## Один плоский аннулус (кольцо) в плоскости XZ на высоте `y_pos`.
## Общая геометрия для разметки, бортиков и следов: ничего не пересекает пол,
## поэтому нет ни z-fighting, ни игл от теней.
static func flat_ring(radius_v: float, width: float, y_pos: float, segs: int = 84) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0: float = radius_v - width * 0.5
	var r1: float = radius_v + width * 0.5
	var i := 0
	while i < segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var v00 := d0 * r0
		var v01 := d0 * r1
		var v10 := d1 * r0
		var v11 := d1 * r1
		for v in [v00, v01, v11, v00, v11, v10]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(Vector3(v.x, y_pos, v.z))
		i += 1
	return st.commit()


## Плоский диск с тёмной кромкой (зыбучка, клякса): одна геометрия, один слой,
## поэтому край не спорит с серединой. Цвет кромки задан вершинным цветом.
static func flat_disc_banded(radius_v: float, y_pos: float, segs: int = 40) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var i := 0
	while i < segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var inner0 := d0 * radius_v * 0.82
		var inner1 := d1 * radius_v * 0.82
		var outer0 := d0 * radius_v
		var outer1 := d1 * radius_v
		# середина светлее, кромка темнее и плотнее
		for tri in [
			[inner0, Color(1, 1, 1, 0.75), inner1, Color(1, 1, 1, 0.75), outer1, Color(0.45, 0.42, 0.38, 1.0)],
			[inner0, Color(1, 1, 1, 0.75), outer1, Color(0.45, 0.42, 0.38, 1.0), outer0, Color(0.45, 0.42, 0.38, 1.0)],
		]:
			var k := 0
			while k < 6:
				st.set_normal(Vector3.UP)
				st.set_color(tri[k + 1])
				var v: Vector3 = tri[k]
				st.add_vertex(Vector3(v.x, y_pos, v.z))
				k += 2
		i += 1
	return st.commit()


## Плоский диск (для пятен опасности и клякс).
static func flat_disc(radius_v: float, y_pos: float, segs: int = 48) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var i := 0
	while i < segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3(0.0, y_pos, 0.0))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(cos(a0), sin(a0)))
		st.add_vertex(Vector3(cos(a0) * radius_v, y_pos, sin(a0) * radius_v))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(cos(a1), sin(a1)))
		st.add_vertex(Vector3(cos(a1) * radius_v, y_pos, sin(a1) * radius_v))
		i += 1
	return st.commit()
