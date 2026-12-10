// Wspólny materiał „zabawkowej dioramy” (odpowiednik mat() + wind.js z wersji przeglądarkowej):
//  - kolor = albedo × kolor wierzchołków (scalone bryły mają kolory „wypieczone” w wierzchołki),
//  - wiatr: kołysanie drzew, krzaków i trawy (wyżej = mocniej),
//  - pory roku: odcień liści i trawy, rdza jesienią, śnieg na powierzchniach skierowanych w górę,
//  - delikatna „miękkość” światła (wrap) i obwódka od nieba – wygląda jak malowane drewienko.
// Wartości wspólne dla całej wsi (śnieg, odcienie, wiatr) to zmienne globalne – ustawia je widok (DayNight/Seasons).
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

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

varying vec3 world_normal;

vec3 srgb_to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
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

void fragment() {
	vec3 c = albedo.rgb * srgb_to_lin(COLOR.rgb);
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
