// Top-down buildings with height: every vertex carries its height (metres) in
// UV.x, and is pushed away from the camera centre in proportion, so roofs lean
// outwards and the walls facing the camera show, like the old top-down games.
shader_type canvas_item;

uniform vec2 cam = vec2(0.0);
uniform float lean = 0.012;   // metres of lean per metre of height per metre from the camera

void vertex() {
	float h = UV.x;
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 off = (world - cam) * h * lean;
	// Rotate the offset into the node's local space (tiles aren't rotated, but be safe).
	VERTEX += (inverse(mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy)) * off);
}
