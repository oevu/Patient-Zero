shader_type canvas_item;

uniform float cutoff_y = 27.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	if (local_y > cutoff_y) {
		discard;
	}
}

