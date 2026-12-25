shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never;

// Label3D supplies each surface's glyph atlas and vertex colour.
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform float minimum_scale;
uniform float bottom;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	// Match Godot's fixed-size billboard independently in each camera.
	float scale = IS_MULTIVIEW ? length(center) : -center.z;
	// Stereo eye translations can give a perspective matrix nonzero [3][3].
	// Only orthographic projection has clip W independent of view depth.
	if (!IS_MULTIVIEW && abs(PROJECTION_MATRIX[2][3]) < 0.5) {
		scale = abs(1.0 / PROJECTION_MATRIX[1][1]);
	}
	// Grow upwards from the layout's lower edge. Its offset from the
	// head attachment stays in metres, even when the letters scale up.
	VERTEX.y -= bottom;
	center.y += bottom;
	MODELVIEW_MATRIX = mat4(mat3(max(scale, minimum_scale)));
	MODELVIEW_MATRIX[3] = vec4(center, 1.0);
}

void fragment() {
	vec4 glyph = texture(texture_albedo, UV) * COLOR;
	ALBEDO = glyph.rgb;
	ALPHA = glyph.a;
}
