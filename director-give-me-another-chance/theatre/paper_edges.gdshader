shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Catch remaining stair steps on moving cutouts (polygons and sprites).
// Only blend at an L-shaped contrast change, keeping grain and straight strokes intact.
uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_nearest;

float luma(vec3 rgb) {
	return dot(rgb, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 dx = vec2(SCREEN_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, SCREEN_PIXEL_SIZE.y);
	vec4 source = textureLod(frame, SCREEN_UV, 0.0);
	vec3 left = textureLod(frame, SCREEN_UV - dx, 0.0).rgb;
	vec3 right = textureLod(frame, SCREEN_UV + dx, 0.0).rgb;
	vec3 up = textureLod(frame, SCREEN_UV - dy, 0.0).rgb;
	vec3 down = textureLod(frame, SCREEN_UV + dy, 0.0).rgb;
	vec4 delta = vec4(luma(left), luma(right), luma(up), luma(down)) - luma(source.rgb);
	vec2 along_x = abs(delta.x) > abs(delta.y) ? delta.xy : delta.yx;
	vec2 along_y = abs(delta.z) > abs(delta.w) ? delta.zw : delta.wz;
	float contrast = min(abs(along_x.x), abs(along_y.x));
	float corner = smoothstep(0.12, 0.42, contrast);
	corner *= 1.0 - smoothstep(0.04, 0.18, max(abs(along_x.y), abs(along_y.y)));
	corner *= 1.0 - smoothstep(0.04, 0.20, abs(along_x.x - along_y.x));
	vec3 across = (abs(delta.x) > abs(delta.y) ? left : right) + (abs(delta.z) > abs(delta.w) ? up : down);
	COLOR = vec4(mix(source.rgb, across*0.5, 0.22*corner), source.a);
}
