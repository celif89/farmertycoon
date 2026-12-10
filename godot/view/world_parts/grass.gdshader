// Kępy trawy i kwiatki (MultiMesh, tysiące sztuk) – wersja toy.gdshader z dodatkami „żywej łąki”:
//  - wiatr jak w toy.gdshader (faza z położenia kępy), mocniej na czubkach,
//  - u nasady ciemniej, na czubku jaśniej (miękkie, malowane źdźbła),
//  - kwiatki: łodyżka zielona (poniżej stem_h), główka w kolorze sztuki; `grow` – kwiaty rosną wiosną, więdną jesienią,
//  - zimą trawa przygina się pod śniegiem, a czubki bieleją.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

global uniform float snow_amount;
global uniform vec4 foliage_tint;
global uniform float autumn_rust;
global uniform vec4 ground_tint;
global uniform float wind_strength;
global uniform vec4 snow_color;

uniform float foliage = 0.8;
uniform float snow = 1.0;
uniform float wind_amount = 0.07;
uniform float wind_max_h = 0.6;
// 0..1 – wysokość (kwiatki wiosną rosną, jesienią znikają)
uniform float grow = 1.0;
// > 0: poniżej tej wysokości (lokalnie) łodyżka w kolorze stem_color
uniform float stem_h = 0.0;
uniform vec4 stem_color : source_color = vec4(0.42, 0.66, 0.31, 1.0);
uniform float root_dark = 0.32;

varying float local_y;
varying float tip;

vec3 srgb_to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	local_y = VERTEX.y;
	tip = clamp(VERTEX.y / wind_max_h, 0.0, 1.0);
	// pod śniegiem źdźbła się kładą
	float squash = grow * (1.0 - 0.7 * snow_amount * snow);
	VERTEX.y *= squash;
	VERTEX.xz *= mix(0.6, 1.0, grow);
	vec3 base = MODEL_MATRIX[3].xyz;
	float phase = base.x * 0.21 + base.z * 0.17;
	float sway = sin(TIME * 1.3 + phase) * 0.7 + sin(TIME * 2.7 + phase * 1.7) * 0.3;
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + base.x * 0.03);
	// drobne „falowanie łąki” – fala przechodząca przez pole
	float wave = 0.5 + 0.5 * sin(TIME * 0.9 - base.x * 0.12 - base.z * 0.05);
	float a = (sway * gust + wave * 0.6) * wind_amount * wind_strength * tip * tip;
	VERTEX.x += a;
	VERTEX.z += a * 0.6;
}

void fragment() {
	vec3 c = srgb_to_lin(COLOR.rgb);
	if (stem_h > 0.0 && local_y < stem_h) {
		c = srgb_to_lin(stem_color.rgb);
	}
	if (foliage > 0.0) {
		vec3 tinted = c * foliage_tint.rgb;
		vec3 rust = vec3(c.g * 1.2, c.g * 0.8, c.b * 0.5);
		tinted = mix(tinted, rust * foliage_tint.rgb, autumn_rust * 0.7);
		c = mix(c, tinted, foliage);
	}
	// nasada ciemniejsza, czubek lekko rozjaśniony słońcem
	c *= mix(1.0 - root_dark, 1.12, tip);
	float s = snow * snow_amount * (0.6 + 0.35 * smoothstep(0.1, 0.9, tip));
	c = mix(c, snow_color.rgb, s);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
	// trochę światła przechodzi przez źdźbła (pod słońce trawa się świeci)
	BACKLIGHT = c * 0.35;
	RIM = 0.15;
	RIM_TINT = 0.6;
}
