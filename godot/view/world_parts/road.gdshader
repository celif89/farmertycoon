// Polna droga: miękkie, postrzępione brzegi wtopione w trawę, koleiny i pas trawy pośrodku.
// UV.x = w poprzek drogi (−1..1), UV.y = wzdłuż (metry); alfa koloru = zanikanie na końcu drogi.
shader_type spatial;
render_mode blend_mix, depth_draw_never, diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://view/kit/common.gdshaderinc"

global uniform float snow_amount;
global uniform vec4 ground_tint;
global uniform vec4 snow_color;

// 1 – droga (koleiny, pas trawy), 0 – sama wydeptana ziemia (wybieg kur)
uniform float lanes = 1.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = vertex_color(COLOR.rgb, OUTPUT_IS_SRGB);
	vec2 p = wpos.xz;
	float x = abs(UV.x);
	float n = texture(noise_tex, p / 6.0).r - 0.5;
	float fine = texture(noise_tex, p / 2.1).g;
	c *= 0.88 + 0.2 * fine + 0.14 * n;
	// koleiny: dwa ciemniejsze, ubite pasy; między nimi i przy brzegach jaśniejszy piasek
	float rut = lanes * smoothstep(0.17, 0.05, abs(x - 0.47 + n * 0.05));
	c *= mix(vec3(1.05, 1.03, 1.0), vec3(0.84, 0.82, 0.8), rut);
	// pas trawy pośrodku – przerywany, prześwituje łąka
	float middle = lanes * smoothstep(0.2, 0.06, x + n * 0.16) * smoothstep(0.32, 0.55, texture(noise_tex, vec2(UV.y / 23.0, 0.2)).r + fine * 0.2);
	float edge = smoothstep(0.98, 0.7, x + n * 0.3 + (fine - 0.5) * 0.1);
	c = mix(c, c * ground_tint.rgb, 0.3);
	c = mix(c, snow_color.rgb * mix(1.0, 0.86, rut), snow_amount * 0.85);
	ALBEDO = c;
	ALPHA = edge * (1.0 - middle * 0.8) * COLOR.a;
	ROUGHNESS = 0.96;
	SPECULAR = 0.06;
}
