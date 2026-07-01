---
tags: [Nordic, plan, visual, mokup1, density]
type: plan
created: 2026-07-02
---

# mokup1 인게임 비주얼 밀도 업그레이드 — GUI 제외, 비주얼 전용

## 0. 목표 / 제약

- **목표**: 인게임 렌더를 `mokup1.png`(빽빽한 핸드페인트 톱다운 룩)에 근접시킨다. **GUI/HUD는 범위 밖**(사용자 지시).
- **엔진 제약**: Godot 4.7 GDScript, 코드-빌드. 절차 메시/MultiMesh/StandardMaterial3D/spatial 셰이더/CPUParticles/빌보드만.
  외부 에셋 생성 없음(higgsfield 크레딧 잠김, 잔액 0.15).
- **렌더러 제약**: 모바일 = `gl_compatibility`(GLES3). **SSAO/directional 그림자/SDFGI는 모바일 미지원**(forward_plus 데스크톱 전용).
  glow/블룸·커스텀 spatial 셰이더·MultiMesh·CPUParticles·OmniLight·정점색·빌보드는 **모바일 OK**. 접지는 blob/실루엣 그림자가 담당(구현됨).
- **규칙 불변**: 점수/코인/체력/스테이지/충돌/레인/스폰. 비주얼만. 소품은 무충돌(cosmetic).
- **테스트 불변**: 헤드리스 셀프테스트(`Tests.tscn`) 그린 유지. 레인 밴드(강 z=6/7·17/18, 길 z=12/24), `ROWS=30`/`COLS=19` 불변.

## 1. 근본 원인 진단 (렌더 캡처 + 소스 대조로 확정)

현재 인게임 캡처(`current_look.png`)는 **거의 빈 잔디밭** — 나무/덤불/바위/그루터기/건물/HQ 마을이 **하나도 안 보인다**. 이유:

- 카메라는 **직교(orthographic), `size=11`, `keep_aspect=KEEP_WIDTH`**, 중심 x=COLS/2=9.5 →
  기본 가시 열 밴드는 **x ∈ [4, 15]**(19열 중 ~12열). 카메라가 X로 따라가지만 성배가 중앙 다리(x≈9)를 타므로 통상 밴드는 ~[4,15] 유지.
- `Board._build_edge_forest`는 모든 소품을 **`edge_cols=[0,1,2, 16,17,18]`** 에만 배치.
- `Board._build_landmarks`는 모든 건물을 **x=2 / x=16** 에 배치.
- ⇒ **모든 환경 장식이 가시 밴드 밖**. 화면엔 잔디+드문 꽃만 남아 "비어" 보인다. (에셋/코드는 멀쩡, **위치만 화면 밖**.)

### 이미 반영됨 — 재작업 금지(약할 때만 보강)

흐르는 강 셰이더(`water.gdshader`), 라이팅(따뜻한 태양+차가운 채움광+sky 앰비언트, FILMIC, glow), `MoveGuide` reticle,
blob/실루엣 접지 그림자, 픽셀 빌보드(기사·성배마차·나무·포탈·통나무 — 디스크에 존재·배선됨), 잔디/길 블록 깊이(BoxMesh y=0.22)·잔디 3틴트.

### 전략적 분기 — 적 아트 스타일

일반 적은 매끈한 3D glb로 렌더(`goblin.glb` 등은 **디스크에 없어** 실제로는 작은 Boogeyman glb 재활용) → 균일 픽셀아트 목업과 **가장 큰 스타일 충돌**.
반면 **픽셀 goblin/slime/skeleton/bat 시트는 디스크에 존재·배선**. ⇒ **일반 적을 픽셀 시트로 라우팅**(권장, 아래 6번). 강한 적(보스)은 Boogeyman glb 유지.

## 2. 랭크된 작업 목록 (impact·저노력 우선, 전부 비주얼·mobile-ok)

| # | 항목 | 파일 | impact | effort |
|---|---|---|---|---|
| 1 | **엣지 숲을 가시 밴드로 이전** `edge_cols=[4,5,6,13,14,15]` + 밀도 그라데이션(바깥=나무/통나무더미, 안쪽=낮은 소품). 중앙 hug-lane(x8-10)엔 키큰 소품 금지 | `Board._build_edge_forest` | 高 | 低 |
| 2 | **바닥 디테일 레이어**: `_build_ground_detail()` — x[4,15] 잔디에 잔풀 다발(≤0.14)+조약돌, ~30%/8%, 불투명, 2-3 MultiMesh | `Board`(신규) | 高 | 中 |
| 3 | **HQ 마을 군집**을 포탈 옆(z=27,28 잔디)에 재배치(대장간/집/상점/통·상자), x8-10 클리어 | `Board._build_landmarks` | 高 | 中 |
| 4 | **따뜻한 컬러그레이드**: saturation 1.06→1.14, exposure 0.95→0.92, 태양색 더 따뜻·energy 0.95, fill 0.30, sky horizon 온기 | `GameManager._build_environment` | 高 | 低 |
| 5 | **잔디 틴트 확장 + 군집형 어두운 패치**(올리브 방향, 2×2 클럼프 ~15%). 배치당 MultiMesh 1개 유지 | `Board._build_tiles` | 高 | 低 |
| 6 | **적 아트 분기**: 일반 적 → 픽셀 시트 우선(glb는 폴백), 이동 x부호로 `flip_h`. 강한 적=Boogeyman 유지 | `Enemy._build_visual` | 高 | 中 |
| 7 | **강가 젖은 흙 띠 + 포말 라인**(z=5/8·16/19 경계, 비다리 x). 불투명 쿼드 2 MultiMesh | `Board`(신규) | 高 | 中 |
| 8 | **포탈 발광 세트피스**: OmniLight(파랑, gl_compat OK) + emission/motes 강화. world_size는 유지(밖으로 밀리므로) | `Board._build_portal` | 高 | 低 |
| 9 | **꽃 → 데이지 클러스터**(흰 위주, 3장 미니클럼프, x[3,16]) | `Board._build_flowers` | 中 | 低 |
| 10 | **흙길 리치니스**: 경계 어두운 테두리 + x축 바퀴자국 2줄(데칼 톤) | `Board`(신규) | 中 | 中 |
| 11 | **블록 단차 riser**: 고저 낙차(잔디→길 z12/24, 잔디→강 z6/17)에만 -z 수직 어두운 쿼드 1 MultiMesh. 상단면(액터 접지)은 불변 | `Board`(신규) | 中 | 中 |
| 12 | **성배 골드 발광**: `_body`에 따뜻한 OmniLight throb + 작은 emissive mote | `Grail._build_visual` | 中 | 低 |

### 제외(cut) — 근거

- **MoveGuide 상단 화살표**: 튜토리얼 어포던스 = 사실상 GUI/HUD → 범위 밖.
- **포탈 베이스 소품 huddle 별도**: 3번(HQ 군집)에 흡수(같은 셀 이중배치 방지).
- **x=6/13 울타리 런**: hug-lane 한 칸 옆 → 중앙 혼잡 위험. 필요 시 z≤5 하단만.
- **물 포말 폴리시 단독**: 셰이더 이미 반영·이득 한계. 셰이더 손댈 때 기회적으로만.

## 3. 적용 순서

1. **글로벌 리셋**(4·5): 그레이드+잔디 틴트 → 팔레트를 먼저 바로잡고 밀도 작업을 옳은 톤에서 판단.
2. **컴포지션**(1·3): 엣지 숲 이전 + HQ 군집 → 장식을 화면 안으로, 레인 프레이밍.
3. **지형 밀도**(2·7·10·11): 잔풀/강가/바퀴자국/단차. 높이 ≤0.14·x8-10 침범 금지 확인.
4. **초점 폴리시+분기**(8·9·12·6): 포탈 발광·데이지·성배 글로우·적 픽셀 시트.
5. **게이트**: 셀프테스트 + 450프레임 Main 헤드리스(exit 0). 레인/충돌 불변이라 그린 기대. 캡처 전후 대조. APK 빌드(mono).

## 4. 검증 계획

- `godot --headless --path Game res://Tests.tscn` → `[selftest] ALL PASS`.
- `godot --headless --path Game res://Main.tscn --quit-after 450` → exit 0, 파스/스크립트 에러 0.
- 데스크톱 캡처(`scripts/tools/capture.gd`, 임시)로 전후 룩 대조. (검증 후 capture.gd 제거.)
- APK: mono 에디터(`/Applications/Godot_mono.app`) `--export-debug "Android" build/nordic.apk`. 프레임·과발광 육안 확인.

## 5. 리스크

- **모바일 오버드로**: 가시 밴드로 옮긴 빌보드 나무+실루엣 그림자 = 투명 오버드로↑. 밀도 그라데이션·h%16 갭으로 억제, APK 프레임 확인.
- **과발광**: OmniLight·emission 다수 → glow 임계값(1.25)로 억제, 모바일 육안 확인.
- **가독성**: 소품 무충돌이나 중앙 hug-lane(x8-10) 시각 혼잡 주의 → 키큰 소품·건물 배제, 낮은 디테일만.
