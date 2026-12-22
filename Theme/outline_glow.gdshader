shader_type canvas_item;
// Белый световой контур вокруг непрозрачной части картинки (подсветка при наведении).
// glow 0 — картинка как есть; 1 — контур полностью виден. radius — в пикселях ТЕКСТУРЫ
// (код пересчитывает из пикселей экрана под масштаб показа).
uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float radius = 20.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (glow <= 0.0) {
		COLOR = c;
	} else {
		float near = 0.0;
		float far = 0.0;
		for (int i = 0; i < 16; i++) {
			float ang = 6.2831853 * float(i) / 16.0;
			vec2 dir = vec2(cos(ang), sin(ang)) * TEXTURE_PIXEL_SIZE * radius;
			near = max(near, texture(TEXTURE, UV + dir * 0.5).a);
			far = max(far, texture(TEXTURE, UV + dir).a);
		}
		float halo = clamp(near * 0.75 + far * 0.25 - c.a, 0.0, 1.0) * glow * glow_color.a;
		vec4 h = vec4(glow_color.rgb, halo);
		COLOR = vec4(mix(h.rgb, c.rgb, c.a), max(h.a, c.a));
	}
}
