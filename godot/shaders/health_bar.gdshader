shader_type spatial;
// World-space fighter health bar, drawn from one quad.
//
// The old bar scaled a billboarded quad and offset it by hand; billboarding
// rewrites the model basis, so the fill drifted and read the wrong value.
// Here the fill is a shader uniform: `fill` = hp / max_hp exactly, `frac` maps
// straight to screen columns, and nothing depends on node scale.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tint : source_color = vec4(0.88, 0.33, 0.25, 1.0);
uniform vec4 back : source_color = vec4(0.05, 0.04, 0.03, 0.86);
uniform vec4 border : source_color = vec4(0.55, 0.4, 0.18, 1.0);
uniform float dither = 0.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;

	// 1px-ish frame: the quad is thin, so a fraction of the height works
	float edge_y = step(v, 0.08) + step(0.92, v);
	float edge_x = step(u, 0.012) + step(0.988, u);
	float frame = clamp(edge_x + edge_y, 0.0, 1.0);

	vec3 col = mix(back.rgb, tint.rgb, step(u, fill));
	float a = mix(back.a, 1.0, step(u, fill));
	if (frame > 0.5) {
		col = border.rgb;
		a = 1.0;
	}

	// subtle inner shading so the bar reads as a solid plate, not a glow
	col *= 0.85 + 0.15 * smoothstep(0.0, 1.0, v);
	ALBEDO = col;
	ALPHA = a;
}
