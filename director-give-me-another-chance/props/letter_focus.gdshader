shader_type canvas_item;
render_mode unshaded;

// Only ink is sampled. Keep paper, black covers and their melting edges sharp.
uniform vec2 gaze;
uniform vec4 ink : source_color;
uniform sampler2D last_seen : filter_nearest, repeat_disable;
uniform float clock;

float defocus(vec2 p, vec2 center) {
	return smoothstep(0.81, 1.37, length((p-center)/vec2(99.0, 44.0)));
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) / TEXTURE_PIXEL_SIZE;
	float age = clock - texture(last_seen,UV).r;
	float blur = min(defocus(p,gaze),smoothstep(0.0,5.0,age));
	float a = texture(TEXTURE, UV).a;
	if (blur > 0.001) {
		float sum = 0.0;
		vec2 d = vec2(0.86,0.51);
		for (int i = 0; i < 36; i++) {
			float r = sqrt((float(i)+0.5)/36.0);
			vec2 delta = d * r * vec2(20.0, 13.5) * TEXTURE_PIXEL_SIZE * blur;
			sum += texture(TEXTURE, UV + delta).a * (1.0-r*r);
			d = mat2(vec2(-0.73737,0.67549),vec2(-0.67549,-0.73737)) * d;
		}
		a = sum / 18.0;
	}
	COLOR = vec4(ink.rgb, a * (1.0 - 0.64 * blur));
}
