// Wspólne kawałki shaderów widoku. Użycie: #include "res://view/kit/common.gdshaderinc"

// Kolor wierzchołków (sRGB) → liniowy. W trybie Compatibility (przeglądarka, stary sprzęt) silnik robi to sam –
// drugie przeliczenie dawało ciemne, jaskrawe barwy.
vec3 vertex_color(vec3 c, bool output_is_srgb) {
	return output_is_srgb ? c : mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// Plamy łąki w punkcie świata (x, z): mnożnik koloru trawy. Tę samą funkcję mają ziemia i źdźbła – kępki wtapiają się w tło.
vec3 meadow_tone(sampler2D noise, vec2 xz, bool output_is_srgb) {
	float big = texture(noise, xz / 118.0).r;
	float mid = texture(noise, xz.yx / 37.0 + 0.31).r;
	float t = big * 0.6 + mid * 0.4;
	vec3 shade = vec3(0.72, 0.84, 0.80); // chłodniejsza, ciemniejsza zieleń
	vec3 sunny = vec3(1.12, 1.05, 0.95); // cieplejsza, podsuszona
	vec3 tone = mix(shade, sunny, smoothstep(0.18, 0.82, t));
	// Compatibility: słońce mocniej wybija jasne plamy – łagodniejsza różnica
	return output_is_srgb ? mix(tone, vec3(0.86, 0.91, 0.88), 0.45) : tone;
}
