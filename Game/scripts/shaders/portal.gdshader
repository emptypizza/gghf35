shader_type spatial;
render_mode unshaded, cull_disabled;

// mokup1.png의 파란 소용돌이 포탈 코어 — GLES3(gl_compatibility) 안전.
// 노이즈 텍스처 없이 극좌표 나선 밴드(sin 합성)만으로 소용돌이를 그린다.
// EMISSION이 블룸(발광체만 번지는 현재 environment 설정)을 타고 퍼진다.

uniform vec3 deep_color : source_color = vec3(0.03, 0.10, 0.34);
uniform vec3 mid_color : source_color = vec3(0.14, 0.44, 0.95);
uniform vec3 bright_color : source_color = vec3(0.58, 0.87, 1.0);
uniform float swirl_speed = 2.1;
uniform float swirl_twist = 5.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	// 나선: 각도 + 반지름 비례 비틀림 - 시간. 밴드 2겹을 겹쳐 유기적으로.
	float s1 = sin((ang + r * swirl_twist - TIME * swirl_speed) * 3.0);
	float s2 = sin((ang - r * (swirl_twist * 0.6) + TIME * swirl_speed * 0.7) * 5.0);
	float bands = 0.5 + 0.25 * s1 + 0.25 * s2;
	float core = smoothstep(0.5, 0.0, r);    // 중심으로 갈수록 밝게
	float mask = smoothstep(1.0, 0.82, r);   // 원형 페이드(쿼드 모서리 숨김)
	vec3 col = mix(deep_color, mid_color, bands);
	col = mix(col, bright_color, core);
	ALBEDO = col;
	EMISSION = col * (0.45 + bands * 0.65 + core * 1.1);
	ALPHA = mask;
}
