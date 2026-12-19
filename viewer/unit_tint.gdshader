shader_type canvas_item;
render_mode unshaded;

// Recolor Blues coats keyed at #29478C. Blues keep the source; Reds shift to the red tint.
uniform vec4 key_color : source_color = vec4(0.1607843137, 0.2784313725, 0.5490196078, 1.0);
uniform vec4 tint_color : source_color = vec4(0.5490196078, 0.1803921569, 0.1607843137, 1.0);
uniform float key_radius = 0.30;
uniform bool tint_enabled = false;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tint_enabled && tex.a > 0.01) {
		float d = distance(tex.rgb, key_color.rgb);
		if (d < key_radius) {
			float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
			float key_luma = max(dot(key_color.rgb, vec3(0.299, 0.587, 0.114)), 0.001);
			vec3 shifted = clamp(tint_color.rgb * (luma / key_luma), 0.0, 1.0);
			float w = 1.0 - smoothstep(key_radius * 0.5, key_radius, d);
			tex.rgb = mix(tex.rgb, shifted, w);
		}
	}
	COLOR = tex;
}
