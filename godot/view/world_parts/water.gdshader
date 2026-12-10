// Woda w stawie: płycizna jaśniejsza, głębia ciemniejsza, zmarszczki (normalne z kilku fal), połysk nieba,
// jasna obwódka przy brzegu i zimą lód (uniform `ice` 0..1 ustawia widok z pory roku).
// UV.x = 0 w środku stawu, 1 na brzegu (siatka biegunowa z terrain.gd).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

global uniform float snow_amount;
global uniform vec4 snow_color;

uniform vec4 shallow : source_color = vec4(0.52, 0.82, 0.86, 1.0);
uniform vec4 deep : source_color = vec4(0.25, 0.58, 0.70, 1.0);
uniform vec4 ice_color : source_color = vec4(0.86, 0.93, 0.96, 1.0);
uniform vec4 foam_color : source_color = vec4(0.95, 0.97, 0.94, 1.0);
uniform float ice = 0.0;
uniform float alpha = 0.92;

varying vec3 wpos;

vec2 hash2(vec2 q) {
	q = vec2(dot(q, vec2(127.1, 311.7)), dot(q, vec2(269.5, 183.3)));
	return fract(sin(q) * 43758.5453);
}

// odległość od granicy komórek (pęknięcia lodu) – szum komórkowy F2 − F1
float cell_edge(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + hash2(i + o) - f;
			float d = dot(r, r);
			if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
		}
	}
	return sqrt(f2) - sqrt(f1);
}
varying float radial;

void vertex() {
	radial = UV.x;
	float amp = 0.03 * (1.0 - ice);
	VERTEX.y += (sin(TIME * 1.4 + VERTEX.x * 1.3) + cos(TIME * 1.1 + VERTEX.z * 1.7)) * amp * smoothstep(1.0, 0.85, radial);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float calm = 1.0 - ice;
	// zmarszczki: suma kilku fal w różnych kierunkach (pochodne → normalna)
	vec2 g = vec2(0.0);
	g += vec2(0.9, 0.3) * cos(dot(p, vec2(0.9, 0.3)) * 2.2 + t * 1.6) * 0.5;
	g += vec2(-0.4, 0.8) * cos(dot(p, vec2(-0.4, 0.8)) * 3.1 - t * 1.9) * 0.35;
	g += vec2(0.6, -0.7) * cos(dot(p, vec2(0.6, -0.7)) * 5.3 + t * 2.4) * 0.2;
	g += vec2(-0.8, -0.5) * cos(dot(p, vec2(-0.8, -0.5)) * 8.7 - t * 3.1) * 0.1;
	g *= 0.26 * calm;
	vec3 n_world = normalize(vec3(-g.x, 1.0, -g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float depth = smoothstep(0.98, 0.2, radial);
	vec3 col = mix(shallow.rgb, deep.rgb, depth);
	// plamy cienia chmur / głębsze doły – woda nie jest jednolita
	col *= 0.96 + 0.04 * sin(p.x * 0.45 + t * 0.05) * sin(p.y * 0.38 - 0.6);
	// odbicie nieba pod kątem (Fresnel) – rozjaśnia wodę z daleka
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	col = mix(col, shallow.rgb * 1.2, fres * 0.5);
	// jasna obwódka przy brzegu, lekko „oddycha”
	float ang = atan(wpos.z, wpos.x);
	float foam = smoothstep(0.86, 0.98, radial) * (0.55 + 0.45 * sin(t * 1.3 + radial * 30.0 + ang * 3.0)) * calm;
	col = mix(col, foam_color.rgb, foam * 0.55);
	// lód: matowy, z pęknięciami (ciemniejsze linie) i śniegiem przy brzegu
	float crack = (1.0 - smoothstep(0.0, 0.035, cell_edge(p * 0.42))) * 0.13;
	vec3 icec = ice_color.rgb * (1.0 - crack);
	icec = mix(icec, snow_color.rgb, smoothstep(0.7, 1.0, radial) * snow_amount);
	col = mix(col, icec, ice);
	ALBEDO = col;
	ALPHA = mix(mix(alpha * 0.9, alpha, depth), 0.97, ice);
	ROUGHNESS = mix(0.06, 0.45, ice);
	SPECULAR = mix(0.65, 0.35, ice);
	METALLIC = 0.0;
}
