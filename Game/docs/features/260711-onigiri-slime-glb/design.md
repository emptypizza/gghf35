---
tags: [Nordic, design, assets]
type: design
created: 2026-07-11
---

# 주먹밥 슬라임 glb — 컨셉아트의 인게임 테스트 반입

컨셉아트(복셀 주먹밥 슬라임 — 왕눈이+이중 글린트, 볼터치+주근깨, 벌린 입, 분홍 발,
변형은 연어 토핑+새싹)를 절차 복셀 glb로 조립해 **일반몹 슬라임 종을 시트 → 3D로 승격**했다.
Enemy의 SPECIES 배선이 `glbs/slime.glb` 존재만으로 자동 승격하는 설계(goblin 선례)라
**게임 코드는 무수정**이다.

## 산출물

| 파일 | 내용 |
|---|---|
| `scripts/glbs/slime.glb` | 본체(SPECIES slime 슬롯, 자동 배선). native 높이 0.72, ~4.6k tri, 470KB |
| `scripts/glbs/slime_salmon.glb` | 연어 토핑 변형(미배선 — 스왑/이벤트용). native 1.04, ~5.5k tri |
| `scripts/tools/build_slime_glb.gd` | 빌더(SceneTree). 두 glb를 결정론 재생성 |
| `scripts/tools/screenshot_slime.gd` | 라이브 게임 주입 캡처 툴(아래 검증) |
| `CharacterMesh.NATIVE_HEIGHT` | slime 0.72 / slime_salmon 1.04 등록(SPECIES target 0.9) |
| `LogicTests` | `slime-glb-loads`(로드+build 정규화) / `slime-glb-textured`(색 계약) 추가 |

## 재생성 / 스왑

```
godot --headless --path Game --script res://scripts/tools/build_slime_glb.gd
godot --headless --path Game --import
```

- 파라미터(형태·팔레트·얼굴 배치·연어 헴라인)는 빌더 상수. 해시 기반 결정론이라 같은 입력=같은 glb.
- 연어 변형을 쓰려면 `slime_salmon.glb`를 `slime.glb` 자리에 복사(높이 다르니
  `NATIVE_HEIGHT` 값 1.04를 slime.glb 키에 반영 — 빌더 print의 실측값 사용) 하거나
  SPECIES에 종을 추가한다.
- AI 생성/정식 아트로 교체 시에도 파일만 갈아끼우면 된다(높이 실측 → NATIVE_HEIGHT 갱신,
  `tools/measure_glb.gd`).

## 핵심 계약 — 색은 텍스처 베이크

메시는 외부 면만 방출한 **단일 ArrayMesh**(복셀 수천 개를 노드로 만들지 않음 → 적 1마리 =
드로콜 1). 색은 정점색(COLOR_0)이 아니라 **페이스당 1텍셀 아틀라스**(64×N, 쿼드 4정점이
텍셀 중심 UV 공유, NEAREST)로 베이크한다.

> ⚠ Godot 4.7 glTF **임포터는 COLOR_0이 있어도 재질의 `vertex_color_use_as_albedo`를
> 켜주지 않는다** — 정점색만 실으면 인게임에서 흰 슬라임이 나온다(실측). 익스포트 자체는
> COLOR_0을 잘 쓰므로 외부 뷰어에선 멀쩡해 보여 함정. `slime-glb-textured` 셀프테스트가
> 이 계약을 게이트한다.

정적 메시(애니 클립 없음)라 생동감은 Enemy의 기존 절차 bob/breathing(`_bob`)이 담당한다.

## 룩 v2 — 베이크 셰이딩·emission 패스 (2026-07-11)

인게임 검증에서 v1이 "노이즈 낀 흰 공"으로 읽혔다(패치워크 틴트가 게임 스케일에선 먼지처럼
보임 + 면 방향 셰이딩 부재로 입체감 없음). 인게임 라이팅 실측(태양 energy 0.95가 **역광** —
카메라를 향한 수직면은 차가운 fill 0.30+하늘 앰비언트만 받아 잔디 휘도의 청회색으로 렌더)을
근거로 같은 날 룩 패스를 적용:

- **역광 보정 페이스 셰이딩**(`FACE_SHADE`): 엔진 빛과 **반대 방향**으로 굽는다 — 윗면
  ×0.84(과노출 완화), 수평 4방향 전부 동일한 웜 리프트 (1.10, 1.06, 0.97)(채널별,
  blue-cut), 아랫면 ×0.58. 수평 4방향을 동일하게 두는 이유: Enemy가 pivot을 yaw 회전시키므로
  방향별 차등은 적마다 빛 방향이 도는 것처럼 보인다. 윗면/수직면 렌더 격차(실측 45%)를 좁혀
  돔의 복셀 계단 지브라 밴딩을 제거.
- **8-이웃 크리스 AO**(`_face_ao`): 면이 바라보는 빈 셀의 면내 이웃 8칸을 샘플, 접힘부
  (발-몸 접점·입 안·연어 헴 밑·계단턱 링)를 최대 -32% 어둡게.
- **emission 웜 리프트 아틀라스**: albedo는 1.0 캡이라 그늘면을 못 밝힌다 → face-texel
  emission 아틀라스(`emission_texture`, factor는 순백 유지 + energy 1.6, 텍셀은
  1/1.6로 프리스케일)를 부위별로 굽는다. 쌀 수직면 (0.18,0.155,0.115) 웜 크림 리프트 /
  윗면 최소 / **눈·입 내부·아랫면 0**(콘트라스트 보존) / 글린트 유효 1.0(글로우 임계 1.25
  초과 스파클) / 볼·링·발·연어·잎 albedo×k. 유색 emission **factor**는 이중 감마 리프트로
  파스텔화되지만 **텍셀**은 무손실 왕복(실증). 임포터가 `slime__emission.png`(+.import)
  사이드카를 추출한다(연어 변형 동일) — 커밋 대상.
- **팔레트 웜 시프트**: RICE (0.95,0.90,0.78) blue-cut + 희소(7%) 낟알 플렉, CHEEK 장미
  (0.96,0.52,0.47), FOOT (0.97,0.56,0.63), TONGUE 상향, 연파랑 카운터글린트 폐기(순백 2개).
- **얼굴 참**: 눈 밖 웜 링(EYE_RING, 1.0<e≤1.42 밴드 — 계단 경계를 윤곽선으로), 아이리스
  크레센트 하단 1/4로 축소+어둡게, **입 O→스마일**(윗입술 평평 컷 MOUTH_LIP)+입술선
  (MOUTH_RING)+혀 면적 2배, 볼 랩 축소(CHEEK_FRONT_Z -0.06)+주근깨 히트 보장(r 0.022),
  발 확대(FOOT_R 0.085/0.065/0.09).
- **해상도 VOX 0.05→0.04**(그리드 28×27×25): 실루엣·눈·글린트가 더 둥글게.
  tri ~3.0k→~4.6k(연어 ~5.5k) — 적 1마리=드로콜 1 불변.
- **연어 변형**: 옆 헴 상향(CY+0.13 — 호박 뚜껑 인상 제거), 크림 지방선(밴드 0.13,
  SALMON_STRIPE (0.99,0.80,0.62))으로 니기리 가독, 새싹은 잔디보다 어두운 에메랄드
  (LEAF (0.30,0.58,0.28))로 재설계 + z 2겹(측면 가독).
- 세로 그라디언트 5%→12% + 접지(y<0.09) ×0.90. native 높이 0.75/1.0 → **0.72/1.04**
  (`NATIVE_HEIGHT` 동기).

검증은 v1과 동일 절차: 셀프테스트 96 PASS(ALL PASS) + emission 왕복 헤드리스 프로브 +
`screenshot_slime.gd` 재캡처 전후 비교(macOS, 비헤드리스 실프레임버퍼) — 정면·측면·후면·연어
전 각도에서 밴딩 제거·웜 톤·스마일 가독 확인.

## 검증 (2026-07-11, 샌드박스 Linux arm64 + Godot 4.7-stable)

- 셀프테스트: 신규 2건 포함 **94 PASS**. FAIL은 spine 2건뿐 — Spine GDExtension linux-arm64
  에디터 바이너리 부재(샌드박스 플랫폼 한정, 기존 상태. macOS/타깃 플랫폼 무관).
- 헤드리스 `Main.tscn` 25초 구동: SCRIPT ERROR 0.
- **플레이 상태 캡처**: `screenshot_slime.gd`가 라이브 게임(성배 전진·스폰·HUD 동작 중)에
  슬라임 종을 리롤 주입(3/3) — 성배 추격·충돌(성배 HP 감소)까지 실동작 확인.
  xvfb + `--rendering-method gl_compatibility`로 캡처(패시브 샷으론 종 랜덤이라 보장 불가).
- 임포트 산출물 검증: `CharacterMesh.build` 경로로 로드(=Enemy 실경로) + 아틀라스 재질 확인.

## 한계 / 후속(범위 밖)

- 애니메이션 클립 없음(절차 bob만). 필요 시 빌더에 squash 키프레임 AnimationPlayer 추가 가능.
- 연어 변형 배선(별도 종/강화몹/이벤트) 여부는 재미 검증 뒤 결정.
- 정식 아트 교체 시 이 glb는 스탠드인 — 파일 교체만으로 승격되는 파이프라인이 목적.
