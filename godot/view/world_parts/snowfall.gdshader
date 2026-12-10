// Padający śnieg (odpowiednik Points z src/view/seasons.js): płatki liczone w całości na karcie graficznej.
// Każdy płatek to mały kwadrat zwrócony do kamery; VERTEX = losowe położenie bazowe w pudełku 90×30×90 m,
// UV = narożnik (-1..1), COLOR.r = faza. Płatki „zawijają się” wokół punktu, na który patrzy kamera (focus).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 focus = vec3(0.0);
uniform float amount = 1.0;
uniform float fall_speed = 1.6;
uniform float flake_size = 0.11;
uniform vec4 flake_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec2 corner;

void vertex() {
	vec3 b = VERTEX;
	float ph = COLOR.r * 10.0;
	float t = TIME;
	float y = mod(b.y - t * fall_speed, 30.0);
	vec3 p;
	p.x = focus.x + mod(b.x - focus.x + 45.0, 90.0) - 45.0 + sin(t * 0.7 + ph) * 0.8;
	p.z = focus.z + mod(b.z - focus.z + 45.0, 90.0) - 45.0 + cos(t * 0.5 + ph) * 0.8;
	p.y = y;
	corner = UV;
	// kwadrat zwrócony do kamery (w przestrzeni widoku)
	vec4 vp = VIEW_MATRIX * vec4(p, 1.0);
	vp.xy += UV * flake_size * (0.7 + COLOR.g * 0.6);
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	float d = length(corner);
	float a = smoothstep(1.0, 0.4, d) * amount * 0.9;
	ALBEDO = flake_color.rgb;
	ALPHA = a;
}
