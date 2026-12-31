// Wspólny materiał „zabawkowej dioramy” (odpowiednik mat() + wind.js z wersji przeglądarkowej):
//  - kolor = albedo × kolor wierzchołków (scalone bryły mają kolory „wypieczone” w wierzchołki),
//  - RODZAJ POWIERZCHNI w kanale alfa koloru (Pal.tiles, Pal.planks, Pal.boards, Pal.plaster, Pal.brick): dachówka, deski,
//    tynk, cegła rysowane wzorem, bez tekstur i bez dodatkowych brył; działa też po scaleniu całej wsi w jedną bryłę,
//  - wiatr: kołysanie drzew, krzaków i trawy (wyżej = mocniej),
//  - pory roku: odcień liści i trawy, rdza jesienią, śnieg na powierzchniach skierowanych w górę,
//  - delikatna „miękkość” światła (wrap) i obwódka od nieba – wygląda jak malowane drewienko.
// Wartości wspólne dla całej wsi (śnieg, odcienie, wiatr) to zmienne globalne – ustawia je widok (DayNight/Seasons).
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://view/kit/common.gdshaderinc"

global uniform float snow_amount;
global uniform vec4 foliage_tint;
global uniform float autumn_rust;
global uniform vec4 ground_tint;
global uniform float wind_strength;
global uniform vec4 snow_color;

uniform vec4 albedo : source_color = vec4(1.0);
// ile śniegu osiada na poziomych powierzchniach (0 = zwierzęta, ludzie, okna)
uniform float snow = 0.85;
// na ile materiał przyjmuje odcień liści (1 = liście, 0.3 = sosna)
uniform float foliage = 0.0;
// odcień trawy (ziemia, łąka)
uniform float ground = 0.0;
// wiatr: siła i wysokość, na której kołysanie jest pełne
uniform float wind_amount = 0.0;
uniform float wind_max_h = 1.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float roughness = 0.88;
uniform float specular = 0.18;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 world_normal;
varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	if (wind_amount > 0.0) {
		vec3 base = MODEL_MATRIX[3].xyz;
		float h = clamp(VERTEX.y / wind_max_h, 0.0, 1.0);
		float phase = base.x * 0.21 + base.z * 0.17;
		float sway = sin(TIME * 1.3 + phase) * 0.7 + sin(TIME * 2.7 + phase * 1.7) * 0.3;
		float gust = 0.6 + 0.4 * sin(TIME * 0.35 + base.x * 0.03);
		float a = sway * gust * wind_amount * wind_strength * h * h;
		VERTEX.x += a;
		VERTEX.z += a * 0.6;
	}
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.y);
}

// ciemna szczelina przy brzegu pola 0..1 (w = szerokość linii w ułamku pola, aa = rozmiar piksela)
float gap(float f, float w, float aa) {
	return 1.0 - smoothstep(w, w + aa + 0.02, min(f, 1.0 - f));
}

// Wzór powierzchni: mnożnik koloru. p = (w poziomie, w górę) na płaszczyźnie ściany albo połaci dachu, w metrach.
vec3 surface(int kind, vec2 p, vec2 fw) {
	if (kind == 9) { // dachówka: rzędy co 0,34 m, co drugi przesunięty o pół
		vec2 size = vec2(0.3, 0.34);
		vec2 q = p / size;
		float row = floor(q.y);
		q.x += mod(row, 2.0) * 0.5;
		vec2 f = fract(q);
		vec2 aa = fw / size;
		float tint = 0.88 + 0.24 * hash21(vec2(floor(q.x), row));
		// zaokrąglony dolny brzeg dachówki z cieniem pod spodem
		float lip = f.y + 0.32 * abs(f.x - 0.5) * abs(f.x - 0.5) * 2.0;
		float s = mix(0.62, 1.0, smoothstep(0.02, 0.2 + aa.y, lip)) * mix(1.0, 1.1, smoothstep(0.75, 0.2, f.y));
		s *= 1.0 - 0.22 * gap(f.x, 0.03, aa.x) * step(0.1, f.y);
		float fade = 1.0 - smoothstep(0.25, 0.7, max(aa.x, aa.y));
		return vec3(mix(0.96, tint * s, fade));
	}
	if (kind == 8 || kind == 7) { // deski poziome / pionowe
		vec2 q = kind == 8 ? p : p.yx;
		vec2 a = kind == 8 ? fw : fw.yx;
		float w = 0.3;
		float i = floor(q.y / w);
		float f = fract(q.y / w);
		float tint = 0.9 + 0.2 * hash21(vec2(i, 3.0));
		float grain = texture(noise_tex, vec2(q.x * 0.12 + i * 0.37, q.y * 1.6)).r;
		float s = tint * (0.86 + 0.28 * grain) * (1.0 - 0.42 * gap(f, 0.035, a.y / w));
		float fade = 1.0 - smoothstep(0.3, 0.8, a.y / w);
		return vec3(mix(0.95, s, fade));
	}
	if (kind == 6) { // tynk: miękkie zacieki i drobna faktura
		float big = texture(noise_tex, p * vec2(0.16, 0.1)).r;
		float fine = texture(noise_tex, p * 0.55).g;
		return vec3(0.9 + 0.13 * big + 0.07 * fine) * mix(vec3(1.0, 0.985, 0.95), vec3(1.0), big);
	}
	if (kind == 5) { // cegła
		vec2 size = vec2(0.3, 0.13);
		vec2 q = p / size;
		float row = floor(q.y);
		q.x += mod(row, 2.0) * 0.5;
		vec2 f = fract(q);
		vec2 aa = fw / size;
		float mortar = max(gap(f.x, 0.04, aa.x), gap(f.y, 0.08, aa.y));
		float fade = 1.0 - smoothstep(0.3, 0.8, aa.y);
		return mix(vec3(1.0), mix(vec3(0.86 + 0.28 * hash21(vec2(floor(q.x), row))), vec3(1.25, 1.2, 1.15), mortar * 0.55), fade);
	}
	// zwykła farba: ledwo widoczne ziarno, żeby duże ściany nie były „plastikowe”
	return vec3(0.955 + 0.09 * texture(noise_tex, p * 0.35).g);
}

void fragment() {
	vec3 c = albedo.rgb * vertex_color(COLOR.rgb, OUTPUT_IS_SRGB);
	if (foliage > 0.5) {
		// liście: kępki światła i cienia zamiast gładkiej bryły
		float l1 = texture(noise_tex, local_pos.xy * 0.42 + local_pos.z * 0.13).r;
		float l2 = texture(noise_tex, local_pos.zy * 0.42 + local_pos.x * 0.17 + 0.4).r;
		float leaf = smoothstep(0.2, 0.8, (l1 + l2) * 0.5);
		c *= OUTPUT_IS_SRGB ? 0.86 + 0.18 * leaf : 0.76 + 0.36 * leaf;
	} else if (snow > 0.0) {
		vec3 n = normalize(local_normal);
		int kind = int(round(albedo.a * COLOR.a * 10.0));
		vec2 p = local_pos.xz;
		if (abs(n.y) < 0.95) {
			vec3 t = normalize(vec3(n.z, 0.0, -n.x));
			p = vec2(dot(local_pos, t), dot(local_pos, cross(n, t)));
		} else if (kind != 7) {
			kind = 10; // wierzch płaskiej bryły – bez rzędów
		}
		c *= surface(kind, p, fwidth(p));
	}
	if (foliage > 0.0) {
		vec3 tinted = c * foliage_tint.rgb;
		// jesień: zielone liście rdzewieją (więcej czerwieni, mniej zieleni)
		vec3 rust = vec3(c.g * 1.25, c.g * 0.72, c.b * 0.45);
		tinted = mix(tinted, rust * foliage_tint.rgb, autumn_rust);
		c = mix(c, tinted, foliage);
	}
	if (ground > 0.0) {
		c = mix(c, c * ground_tint.rgb, ground);
	}
	float up = world_normal.y;
	float s = snow * snow_amount * smoothstep(0.35, 0.75, up);
	c = mix(c, snow_color.rgb, s);
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = emission_color.rgb * emission_energy;
	// miękka obwódka od nieba – bryły nie „giną” w cieniu
	RIM = 0.18;
	RIM_TINT = 0.6;
}
