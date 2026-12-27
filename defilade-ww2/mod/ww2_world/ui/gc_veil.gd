extends CanvasLayer
## The weather over the battlefield: a veil and rain between the field and the game's own windows.
## The engine's fog is no use here, the game's smoke and fire are drawn on flat sheets and the fog shows them.

const CODE := "shader_type canvas_item;
uniform vec4 veil;
uniform float rain;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float streaks(vec2 p, float n, float speed) {
	p.x += p.y * 0.12;
	p *= vec2(n, n * 0.05);
	float c = floor(p.x);
	p.y -= TIME * speed * (0.8 + 0.4 * h(vec2(c, 3.0)));
	float r = h(vec2(c, floor(p.y)));
	vec2 f = fract(p);
	return step(0.86, r) * smoothstep(0.5, 0.0, abs(f.x - 0.5) * 3.0) * smoothstep(0.0, 0.5, f.y) * smoothstep(1.0, 0.9, f.y);
}
void fragment() {
	vec2 p = vec2(UV.x * 1.78, UV.y);
	float s = (streaks(p, 90.0, 5.0) * 0.5 + streaks(p + 7.3, 150.0, 7.0) * 0.35) * rain;
	COLOR = vec4(mix(veil.rgb, vec3(0.78, 0.82, 0.88), clamp(s, 0.0, 1.0)), clamp(veil.a + s * 0.5, 0.0, 0.9));
}"

func _init(v: Array) -> void:
	layer = -1
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := Shader.new()
	s.code = CODE
	var m := ShaderMaterial.new()
	m.shader = s
	m.set_shader_parameter("veil", Color(v[0], v[1], v[2], v[3]))
	m.set_shader_parameter("rain", v[4])
	r.material = m
	add_child(r)
