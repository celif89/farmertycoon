// Spadające liście jesienią (odpowiednik InstancedMesh liści z src/view/seasons.js) – ruch liczony na karcie graficznej.
// Każdy liść to mały prostokąt: VERTEX = narożnik liścia (lokalnie), CUSTOM0 = (x, z, wysokość startu, faza), UV2.x = prędkość.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, shadows_disabled;

uniform float amount = 1.0;

vec3 srgb_to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

mat3 rot_xyz(vec3 r) {
	float cx = cos(r.x); float sx = sin(r.x);
	float cy = cos(r.y); float sy = sin(r.y);
	float cz = cos(r.z); float sz = sin(r.z);
	mat3 mx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cx, sx), vec3(0.0, -sx, cx));
	mat3 my = mat3(vec3(cy, 0.0, -sy), vec3(0.0, 1.0, 0.0), vec3(sy, 0.0, cy));
	mat3 mz = mat3(vec3(cz, sz, 0.0), vec3(-sz, cz, 0.0), vec3(0.0, 0.0, 1.0));
	return mx * my * mz;
}

void vertex() {
	vec4 d = CUSTOM0;
	float speed = UV2.x;
	float t = TIME;
	float fall = mod(d.z + t * speed * 0.6, 5.0);
	float y = 5.0 - fall;
	vec3 pos = vec3(d.x + sin(t * 1.3 + d.w) * 0.8, y + 0.05 + UV2.y, d.y + cos(t + d.w) * 0.5);
	mat3 r = rot_xyz(vec3(sin(t * 2.0 + d.w) * 1.4, t + d.w, cos(t * 1.7 + d.w)));
	vec3 local = r * (VERTEX * amount);
	vec3 n = r * vec3(0.0, 0.0, 1.0);
	VERTEX = pos + local;
	NORMAL = n;
}

void fragment() {
	ALBEDO = srgb_to_lin(COLOR.rgb);
	ROUGHNESS = 0.85;
	BACKLIGHT = ALBEDO * 0.4;
}
