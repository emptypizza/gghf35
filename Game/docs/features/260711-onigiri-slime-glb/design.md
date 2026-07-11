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
| `scripts/glbs/slime.glb` | 본체(SPECIES slime 슬롯, 자동 배선). native 높이 0.75, ~3.0k tri, 346KB |
| `scripts/glbs/slime_salmon.glb` | 연어 토핑 변형(미배선 — 스왑/이벤트용). native 1.0, ~3.6k tri |
| `scripts/tools/build_slime_glb.gd` | 빌더(SceneTree). 두 glb를 결정론 재생성 |
| `scripts/tools/screenshot_slime.gd` | 라이브 게임 주입 캡처 툴(아래 검증) |
| `CharacterMesh.NATIVE_HEIGHT` | slime 0.75 / slime_salmon 1.0 등록(SPECIES target 0.9) |
| `LogicTests` | `slime-glb-loads`(로드+build 정규화) / `slime-glb-textured`(색 계약) 추가 |

## 재생성 / 스왑

```
godot --headless --path Game --script res://scripts/tools/build_slime_glb.gd
godot --headless --path Game --import
```

- 파라미터(형태·팔레트·얼굴 배치·연어 헴라인)는 빌더 상수. 해시 기반 결정론이라 같은 입력=같은 glb.
- 연어 변형을 쓰려면 `slime_salmon.glb`를 `slime.glb` 자리에 복사(높이 다르니
  `NATIVE_HEIGHT` 값 1.0을 slime.glb 키에 반영) 하거나 SPECIES에 종을 추가한다.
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
