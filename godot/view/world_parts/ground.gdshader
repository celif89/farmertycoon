// Łąka: gładki teren z „malowanymi” plamami trawy (zamiast mozaiki trójkątów). Kolor wierzchołków = kolor podłoża
// (trawa, piasek przy stawie, wydeptane przy domach), alfa = ile tu trawy (1 – łąka, 0 – ziemia albo piasek).
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://view/kit/common.gdshaderinc"

global uniform float snow_amount;
global uniform vec4 ground_tint;
global uniform vec4 snow_color;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = vertex_color(COLOR.rgb, OUTPUT_IS_SRGB);
	vec2 p = wpos.xz;
	float grass = smoothstep(0.25, 0.75, COLOR.a + (texture(noise_tex, p / 4.0).r - 0.5) * 0.5);
	// źdźbła: dwie skale, lekko obrócone, żeby nie było widać powtórzeń
	float b1 = texture(noise_tex, p / 3.4).b;
	float b2 = texture(noise_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / 7.1).b;
	float tufts = texture(noise_tex, p / 11.0 + 0.5).r;
	vec3 g = c * meadow_tone(noise_tex, p, OUTPUT_IS_SRGB);
	g *= 0.80 + 0.26 * b1 + 0.16 * b2;
	g *= mix(vec3(0.93, 0.97, 0.93), vec3(1.06, 1.03, 0.98), smoothstep(0.3, 0.7, tufts));
	vec3 dirt = c * (0.86 + 0.18 * texture(noise_tex, p / 2.3).g + 0.1 * tufts);
	c = mix(dirt, g, grass) * mix(vec3(1.0), ground_tint.rgb, mix(0.35, 1.0, grass));
	// śnieg: nierówna pokrywa, przy końcu zimy widać łaty
	float cover = smoothstep(0.0, 0.35, snow_amount * 1.35 - 0.35 * texture(noise_tex, p / 19.0).r);
	c = mix(c, snow_color.rgb * (0.88 + 0.08 * tufts + 0.05 * b1), cover * min(1.0, snow_amount * 1.1));
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.08;
}
