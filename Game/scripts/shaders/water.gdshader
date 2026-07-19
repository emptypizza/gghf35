shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// v2 (2026-07-19, mockup2 픽셀 패리티): 부드러운 사인 그라데이션 → "픽셀 블록" 포스터라이즈 물.
// 월드 XZ를 px_scale 격자로 양자화(floor)해 블록 단위로 색이 바뀌고, 시간도 anim_fps로
// 계단화해 저프레임 픽셀아트 셔머처럼 깜빡인다. 타일 경계 이음새 없음(월드 좌표 기반).
// GLES3(gl_compatibility) 안전: floor/step/fract/sin만 사용(파생함수·노이즈텍스처 불필요).

uniform vec3 deep_color : source_color = vec3(0.09, 0.39, 0.66);
uniform vec3 shallow_color : source_color = vec3(0.18, 0.63, 0.88);
uniform vec3 foam_color : source_color = vec3(0.84, 0.94, 1.0);
uniform vec2 flow = vec2(0.16, 0.05);
uniform float wave_scale = 1.05;
uniform float foam_amount = 0.6;
uniform float px_scale = 10.0;   // 1유닛당 물 픽셀 블록 수(타일 텍스처 32px보다 굵게)
uniform float anim_fps = 6.0;    // 물 애니 계단 프레임레이트(픽셀아트 셔머)

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 사인 합성 파동(모든 백엔드 호환).
float waves(vec2 p, float t) {
	float v = sin((p.x * 1.7 + p.y * 0.9) + t * 1.3);
	v += sin((p.x * 0.9 - p.y * 1.9) - t * 1.1) * 0.7;
	v += sin((p.x * 2.7 + p.y * 2.3) + t * 1.9) * 0.4;
	return v / 2.1;
}

// 블록 셀 해시(반짝이 픽셀용).
float cell_hash(vec2 c) {
	return fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float tt = floor(TIME * anim_fps) / anim_fps;          // 계단화된 시간
	vec2 cell = floor(world_pos.xz * px_scale);            // 픽셀 블록 격자
	vec2 p = (cell / px_scale) * wave_scale + flow * tt;
	float w = waves(p, tt);
	float m = clamp(0.5 + 0.5 * w, 0.0, 1.0);
	float mp = floor(m * 3.0 + 0.5) / 3.0;                 // 4단 포스터라이즈(플랫 밴드: 0,1/3,2/3,1)
	vec3 col = mix(deep_color, shallow_color, mp);
	// 반짝이: 밝은 밴드 위 셀에서 드물게 흰 픽셀이 프레임 단위로 점멸.
	// 시간 항은 mod로 묶는다 — 안 묶으면 TIME 누적으로 해시 sin() 인자가 ~1.2e6 rad까지 자라
	// 모바일 GPU(fp32 범위축소 한계 ~1e4)에서 반짝이가 줄무늬로 붕괴/고착된다. 해시는 랜덤값이라
	// 41초 랩 이음새는 보이지 않는다(41은 1/anim_fps 스텝의 정수배).
	float th = mod(tt, 41.0);
	float tw = cell_hash(cell + vec2(th * 7.0, th * 3.0));
	float spark = step(0.965, tw) * step(0.55, m);
	col = mix(col, foam_color, spark * foam_amount);
	ALBEDO = col;
	ROUGHNESS = 0.42;   // 목업의 무광 플랫 물(스펙큘러 번들거림 억제)
	SPECULAR = 0.25;
	METALLIC = 0.0;
	EMISSION = foam_color * spark * 0.5 + shallow_color * 0.03;  // 반짝이만 블룸에 살짝 걸린다
}
