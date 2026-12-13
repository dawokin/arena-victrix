shader_type spatial;
// Filling attack telegraph painted on the sand.
//
// The quad is laid flat under the attacker and the shape is evaluated in world
// space from per-instance uniforms, so the zone never depends on UV layout or
// node rotation: `origin` is the attacker's feet, `forward` its committed
// direction. `progress` runs 0 → 1 during the wind-up; the filled part glows in
// the attack colour (turquoise = parryable, crimson = unparryable).
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 zone_color : source_color = vec4(0.0, 1.0, 0.8, 1.0);
uniform vec3 origin = vec3(0.0);
uniform vec3 forward = vec3(0.0, 0.0, -1.0);
uniform int shape_type = 0;        // 0 cone, 1 strip, 2 circle
uniform float radius = 2.6;        // cone / circle radius
uniform float arc_deg = 90.0;      // cone opening
uniform float strip_length = 3.0;  // strip length
uniform float strip_width = 1.5;   // strip width
uniform float opacity = 1.0;
uniform float pulse = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 rel = world_pos.xz - origin.xz;
	vec2 fwd = normalize(vec2(forward.x, forward.z));
	vec2 side = vec2(-fwd.y, fwd.x);
	float along = dot(rel, fwd);
	float across = dot(rel, side);
	float dist = length(rel);

	// ---- shape mask: 1 inside the danger zone, 0 outside
	float inside = 0.0;
	float extent = radius;
	if (shape_type == 2) {
		inside = step(dist, radius);
		extent = radius;
	} else if (shape_type == 1) {
		inside = step(abs(across), strip_width * 0.5) * step(0.0, along) * step(along, strip_length);
		extent = strip_length;
	} else {
		float cos_lim = cos(radians(arc_deg * 0.5));
		float dir_ok = step(cos_lim, along / max(dist, 0.0001));
		inside = step(dist, radius) * dir_ok;
		extent = radius;
	}

	if (inside < 0.5) {
		discard;
	}

	// ---- fill: the danger grows from the attacker outwards (circle/cone) or
	// from the attacker along the strip
	float reach = mix(along, dist, step(shape_type, 1.0) * 0.0);
	if (shape_type == 1) {
		reach = along / max(extent, 0.0001);
	} else {
		reach = dist / max(extent, 0.0001);
	}
	float filled = step(reach, progress);

	// ---- look: dim floor warning + bright leading edge + centre glow
	float edge = smoothstep(progress - 0.08, progress, reach) * (1.0 - step(1.0, reach));
	vec3 col = zone_color.rgb;
	float base_a = mix(0.16, 0.42, filled);
	float glow = mix(0.35, 1.0, filled) + edge * 0.8;
	float flicker = 0.92 + 0.08 * pulse;

	ALBEDO = col * glow * flicker;
	ALPHA = clamp(base_a + edge * 0.45, 0.0, 0.85) * opacity;
}
