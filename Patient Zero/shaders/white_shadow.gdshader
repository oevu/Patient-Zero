shader_type canvas_item;

uniform vec4 shadow_color : source_color = vec4(1.0, 1.0, 1.0, 0.8);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	COLOR = vec4(shadow_color.rgb, tex.a * shadow_color.a) * COLOR;
}

