// Kępy trawy i kwiatki (MultiMesh, tysiące sztuk) – „żywa łąka”:
//  - kolor źdźbła u nasady = kolor łąki w tym miejscu (meadow_tone, ta sama funkcja co ground.gdshader), czubek jaśniejszy –
//    kępki wyrastają z ziemi, a nie leżą na niej,
//  - normalna w górę: trawa jest oświetlona tak samo jak ziemia, bez ciemnych plamek,
//  - wiatr jak w toy.gdshader (faza z położenia kępy), mocniej na czubkach; fala przechodząca przez łąkę,
//  - kwiatki: łodyżka zielona (poniżej stem_h), główka w kolorze sztuki; `grow` – kwiaty rosną wiosną, więdną jesienią,
//  - zimą trawa przygina się pod śniegiem, a czubki bieleją.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://view/kit/common.gdshaderinc"

global uniform float snow_amount;
global uniform vec4 foliage_tint;
global uniform float autumn_rust;
global uniform vec4 ground_tint;
global uniform float wind_strength;
global uniform vec4 snow_color;

// 1 – trawa (barwa z łąki), 0 – kwiatek (barwa sztuki)
uniform float meadow = 1.0;
uniform float snow = 1.0;
uniform float wind_amount = 0.07;
uniform float wind_max_h = 0.6;
// 0..1 – wysokość (kwiatki wiosną rosną, jesienią znikają)
uniform float grow = 1.0;
// > 0: poniżej tej wysokości (lokalnie) łodyżka w kolorze stem_color
uniform float stem_h = 0.0;
uniform vec4 stem_color : source_color = vec4(0.42, 0.66, 0.31, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying float local_y;
varying float tip;
varying vec3 tone;

void vertex() {
	local_y = VERTEX.y;
	tip = clamp(VERTEX.y / wind_max_h, 0.0, 1.0);
	// pod śniegiem źdźbła się kładą
	float squash = grow * (1.0 - 0.7 * snow_amount * snow);
	VERTEX.y *= squash;
	VERTEX.xz *= mix(0.6, 1.0, grow);
	vec3 base = MODEL_MATRIX[3].xyz;
	tone = meadow_tone(noise_tex, base.xz, OUTPUT_IS_SRGB);
	float phase = base.x * 0.21 + base.z * 0.17;
	float sway = sin(TIME * 1.3 + phase) * 0.7 + sin(TIME * 2.7 + phase * 1.7) * 0.3;
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + base.x * 0.03);
	float wave = 0.5 + 0.5 * sin(TIME * 0.9 - base.x * 0.12 - base.z * 0.05);
	float a = (sway * gust + wave * 0.6) * wind_amount * wind_strength * tip * tip;
	VERTEX.x += a;
	VERTEX.z += a * 0.6;
	if (meadow > 0.5) {
		NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	}
}

void fragment() {
	vec3 c = vertex_color(COLOR.rgb, OUTPUT_IS_SRGB);
	if (meadow > 0.5) {
		c *= tone * mix(0.8, 1.3, tip);
		c = mix(c, c * ground_tint.rgb, 1.0);
	} else {
		if (local_y < stem_h) {
			c = stem_color.rgb;
		}
		c *= mix(0.8, 1.1, tip);
	}
	float s = snow * snow_amount * (0.6 + 0.35 * smoothstep(0.1, 0.9, tip));
	c = mix(c, snow_color.rgb, s);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.06;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// trochę światła przechodzi przez źdźbła (pod słońce trawa się świeci)
	BACKLIGHT = c * 0.25;
}
