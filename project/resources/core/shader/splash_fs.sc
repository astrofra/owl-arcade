$input v_texcoord0

#include <bgfx_shader.sh>

uniform vec4 u_splash; // viewport in design units, loading progress, opacity
uniform vec4 u_owl;    // blink, vertical offset
uniform vec4 u_color;  // shared with the settings screen

float ink(float distanceToEdge, float aa) {
	return 1.0 - smoothstep(-aa, aa, distanceToEdge);
}

void main() {
	vec2 p = v_texcoord0 * u_splash.xy;
	float aa = max(fwidth(p.x) * 0.6, 0.35);
	vec3 accent = u_color.rgb;
	vec3 white = vec3(0.93, 0.97, 1.0);
	float glow = exp(-dot(p, p) / 118000.0);
	vec3 color = mix(vec3(0.029, 0.045, 0.091), vec3(0.084, 0.147, 0.225), glow);

	// Mirror one half of the owl around the centre of its beak.
	vec2 q = vec2(abs(p.x), p.y + 55.0 + u_owl.y);
	vec2 eye = q - vec2(28.0, 0.0);
	float mask = length(eye) - 27.0;
	float brow = max(0.72 * q.x + q.y - 5.0, -q.y - 13.0 - 0.56 * q.x);
	mask = min(mask, max(brow, q.x + 0.6 * q.y - 31.0));
	mask = max(mask, 18.5 - length(eye));
	color = mix(color, white, ink(mask, aa));
	float lid = abs(eye.y) - mix(8.5, 1.4, u_owl.x);
	color = mix(color, accent, ink(max(length(eye) - 8.5, lid), aa));
	float beak = max(1.7 * q.x + q.y - 36.0, 20.0 - q.y);
	color = mix(color, vec3(1.0, 0.7, 0.31), ink(beak, aa));

	float track = ink(max(abs(p.x) - 85.0, abs(p.y - 107.0) - 1.25), aa);
	float fill = ink(p.x - 170.0 * (u_splash.z - 0.5), aa);
	color = mix(color, mix(vec3(0.16, 0.22, 0.34), accent, fill), track);
	gl_FragColor = vec4(color, u_splash.w);
}
