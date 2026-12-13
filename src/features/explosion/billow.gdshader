shader_type spatial;
render_mode specular_disabled;

uniform float age = 0.0;
uniform float lifetime = 2.0;
uniform float seed_offset = 0.0;
uniform bool dust = false;
varying vec3 field;
varying float density;

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec3 x = vec3(1, 0, 0);
	vec3 y = x.zxy;
	vec3 z = x.yzx;
	return mix(
		mix(mix(hash3(i), hash3(i+x), f.x), mix(hash3(i+y), hash3(i+x+y), f.x), f.y),
		mix(mix(hash3(i+z), hash3(i+x+z), f.x), mix(hash3(i+y+z), hash3(i+x+y+z), f.x), f.y),
		f.z);
}

void vertex() {
	field = VERTEX * 4.6 + vec3(seed_offset, -age * 0.85, age * 0.42);
	density = noise3(field) * 0.72 + noise3(field * 2.13) * 0.28;
	VERTEX *= 0.70 + density * 0.68;
}

void fragment() {
	float detail = noise3(field * 4.3) * 0.7 + noise3(field * 9.1) * 0.3;
	float billow = density * 0.75 + detail * 0.25;
	float progress = age / lifetime;
	float edge = 1.0 - max(dot(NORMAL, VIEW), 0.0);
	// Break the silhouette apart as the cooler smoke disperses.
	if (billow - edge * edge * 0.16 < smoothstep(0.36, 1.0, progress)) {
		discard;
	}
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = normalize(mix(NORMAL, faceforward(facet, -VIEW, facet), 0.62));
	float sky = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
	vec3 ash = dust ? vec3(0.12, 0.095, 0.076) : mix(vec3(0.023, 0.019, 0.024), vec3(0.17), progress);
	ash *= (0.35 + billow * 1.3) * (0.55 + sky);
	float heat = dust ? 0.0 : 1.02 - age * 1.43 + (0.5 - billow) * 1.85 - edge * 0.18;
	vec3 fire = mix(vec3(1.7, 0.045, 0.002), vec3(4.0, 0.65, 0.015), smoothstep(0.18, 0.68, heat));
	fire = mix(fire, vec3(6.0, 3.6, 0.65), smoothstep(0.68, 1.13, heat));
	ALBEDO = ash;
	ROUGHNESS = 1.0;
	EMISSION = ash * (0.18 + sky * 0.34) + fire * smoothstep(0.0, 0.38, heat);
}

