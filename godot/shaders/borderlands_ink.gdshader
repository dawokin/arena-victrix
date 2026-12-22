shader_type canvas_item;
render_mode unshaded;

// Round 37 — ЧЕРНИЛЬНЫЙ КОНТУР (стиль Borderlands).
// Полноэкранный проход поверх 3D-сцены: он не трогает ни материалы, ни свет —
// берёт уже отрендеренный кадр из заднего буфера, находит перепады яркости
// (собель по четырём соседям) и заливает их чернилами, а в тенях добавляет
// редкую штриховку. Выключенный шейдер не рисуется вообще, поэтому путь
// «ПОСТООБРАБОТКА ВЫКЛ» остаётся ровно тем же, что и раньше.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

// Цвет чернил: тёплая почти-чёрная тушь, не чистый #000 — так контур не
// выглядит дырой в кадре.
uniform vec4 ink_color : source_color = vec4(0.055, 0.043, 0.031, 1.0);
// Толщина линии в пикселях экрана.
uniform float line_width : hint_range(0.5, 3.0) = 1.15;
// Минимальный перепад яркости, который считается краем.
uniform float threshold : hint_range(0.01, 0.30) = 0.055;
// Насколько плотно контур закрывает край (0 — совсем нет, 1 — наглухо).
uniform float strength : hint_range(0.0, 1.0) = 0.88;
// Косая штриховка в глубоких тенях.
uniform float hatch_amount : hint_range(0.0, 0.5) = 0.14;
// Затемнение по краям кадра: держит взгляд в центре арены.
uniform float vignette : hint_range(0.0, 0.6) = 0.22;

float luma_of(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * line_width;
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;

	// Собель 3x3 по яркости: центр нужен только для сравнения, поэтому
	// веса сведены к «лево + право − 2·центр» по каждой оси.
	float l = luma_of(texture(screen_tex, SCREEN_UV - vec2(px.x, 0.0)).rgb);
	float r = luma_of(texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb);
	float u = luma_of(texture(screen_tex, SCREEN_UV - vec2(0.0, px.y)).rgb);
	float d = luma_of(texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb);
	float lu = luma_of(texture(screen_tex, SCREEN_UV + vec2(px.x, px.y)).rgb);
	float ld = luma_of(texture(screen_tex, SCREEN_UV + vec2(px.x, -px.y)).rgb);
	float ru = luma_of(texture(screen_tex, SCREEN_UV - vec2(px.x, px.y)).rgb);
	float rd = luma_of(texture(screen_tex, SCREEN_UV - vec2(px.x, -px.y)).rgb);

	float gx = (ru + 2.0 * r + rd) - (lu + 2.0 * l + ld);
	float gy = (lu + 2.0 * u + ru) - (ld + 2.0 * d + rd);
	float edge = length(vec2(gx, gy));

	// Мягкий порог: до threshold ничего, дальше линия быстро набирает плотность.
	float line = smoothstep(threshold, threshold * 2.6, edge) * strength;
	vec3 col = mix(c, ink_color.rgb, line);

	// Тени штрихуются: там, где кадр тёмный, кладём редкую косую сетку —
	// приём из комикса, а не честная тень.
	float lum = luma_of(c);
	float shadow = 1.0 - smoothstep(0.06, 0.34, lum);
	float stripes = smoothstep(0.55, 1.0, abs(sin((FRAGCOORD.x + FRAGCOORD.y) * 0.85)));
	col = mix(col, ink_color.rgb, shadow * stripes * hatch_amount * strength);

	// Виньетка: края темнее, центр чистый.
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	col *= 1.0 - vignette * smoothstep(0.55, 1.45, length(p));

	COLOR = vec4(col, 1.0);
}
