# 260720 — 캐릭터 비주얼 패리티 P1: 복셀 주인공 + 로스터 표기 정식화

260719 환경 패스(타일/강/나무/소품/DOF)로 배경은 목업 패리티가 끝났고, 남은 갭인
**캐릭터 비주얼** 중 이번 패스는 **주인공(플레이어 용사)** 과 **로스터 표시명**만 다룬다.

## 사전 결정 3건 (확정, 사람 위임)

1. **캐릭터 표현 방식 = B. 복셀 glb 통일.**
   - 근거: ① 이미지 생성 크레딧 없이 무비용·결정론 재생산 가능(절차 빌더 스크립트가
     소스 오브 트루스, goblin/slime/log/cart 선례). ② 260719 환경 패스가 이미 복셀
     빌리지 룩이라 HD 픽셀 빌보드보다 배경과의 톤 정합이 좋다. ③ glb는 yaw 회전으로
     4방향이 공짜(빌보드는 방향별 텍스처 4장 + L/R 라벨 사고 전과 260628).
2. **슬라임 = 주먹밥 슬라임 유지** (260711 캐논, 도토 컨셉). 목업 주황 젤리 recolor 안 함.
3. **범위 = 주인공만** + 로스터 표시명 정식화. 잡몹 4종·강한 적·호위 3종은 후속 패스.

## 로스터 표시명 (id는 세이브 키라 불변)

| id (불변) | 구 표시명 | 신 표시명 | 역할 |
|---|---|---|---|
| ravi | 용병W | **레온** | 전사 (Warrior 01.glb) |
| sohee | 용병S | **루미엘** | 힐러 (Gatpa.glb) |
| aron | 용병D | **포포** | 마법사 (Wizard 01.glb) |

표시 텍스트만 변경 — 카드 레이아웃/포트레이트/비용(3/5/7)/소환 로직 불변.

## 구현

### 복셀 주인공 glb (`tools/build_hero_glb.gd` → `glbs/hero_voxel.glb`)

- **2등신 치비 복셀 검사**: 따뜻한 피부 + 금발(앞머리 지그재그 뱅 + 뒷머리 풀 패널) +
  크림 튜닉 + 빨간 태버드/폴드론 악센트 + 벨트·금 버클 + 오른손(+X, goblin 규약) 검
  (금 폼멜/가드 + 강철 블레이드). 정면 -Z(출하 glb 규약 — Player가 `atan2(dx,dz)+PI` yaw).
- **전/후 실루엣 분리**: 앞=얼굴 텍셀(남색 눈+글린트·볼터치·입)+뱅, 뒤=금발 풀 커버 —
  4방향 yaw가 게임 스케일에서 읽힌다.
- **단일 ArrayMesh 복셀**(외부 면만, slime 선례): 드로콜 1, **2,572 tris / 5,144 verts /
  glb 264KB**. 색·emission은 **페이스당 1텍셀 아틀라스로 베이크** — Godot glTF 임포터는
  COLOR_0이 있어도 `vertex_color_use_as_albedo`를 안 켜서 정점색만 실으면 인게임에서
  하얗게 나온다(260711 실측 함정, `hero-voxel-glb-textured` 셀프테스트가 계약 게이트).
- **역광 보정 베이크**(slime v2 선례): 인게임 태양이 역광이라 카메라를 향한 수직면은
  차가운 fill만 받는다 → 페이스 셰이딩(윗면 ×0.84, 수평 4방 동일 웜 리프트 — yaw 회전
  때문에 방향별 차등 금지) + 8-이웃 AO + emission 웜 리프트(수직면 albedo×0.13,
  눈·입은 0으로 콘트라스트 보존, 눈 글린트는 glow 임계(1.25) 초과 스파클).
- 검은 팔·머리카락과 **한 칸 이상 띄워** 배치(인접 복셀은 면이 컬링돼 융합돼 보이는
  함정 회피) — 가드/그립이 주먹 앞에 붙어 "쥔" 것으로 읽힌다.

### 배선

- `Player._build_visual` **신규 1순위**: `hero_voxel.glb`(target 1.4 — goblin 1.15보다 크고
  강한 적 1.6/마차 1.7보다 작게). 정적 메시라 `_anim=null` → hop 아크+착지 스쿼시가
  모션 담당(goblin/slime 선례), 기존 폴백 사슬(② Healer 01.glb ③ 기사 빌보드 ④ 영웅
  glb/Test Ch)은 그대로 유지. 그림자 = `make_blob_shadow`(기존 glb 경로).
- `CharacterMesh.NATIVE_HEIGHT`에 실측 **1.15** 등록(`measure_glb.gd`, footY 0.00).
- `GameManager._warm_character_meshes`에 예열 경로 추가.
- `HeroRoster.DEFS` name 3건 교체(위 표).

### 셀프테스트 (LogicTests 말미 anchored append, +5)

- `hero-voxel-scene-loadable` / `hero-voxel-glb-loads` / `hero-voxel-glb-textured`
  (albedo+emission 텍스처 임포트 생존 게이트) / `hero-voxel-native-height`(등록값이
  실제 메시 AABB와 일치해야 통과 — 미등록 시 FALLBACK 45로 ~40배 축소 붕괴) /
  `roster-canonical-names`(레온/루미엘/포포 + hero_at 경유).

## 검증 (전부 통과)

- `--import` → `Tests.tscn` **217 PASS, ALL PASS** (기존 212 + 신규 5).
- `Main.tscn --quit-after 450` exit 0, SCRIPT ERROR 0.
- `screenshot_hero.gd` 창모드 4방향 캡처 육안 확인: 텍스처 정상(흰색 아님)·접지·블롭
  그림자·**L/R 정상**(move_right=우향+검 카메라쪽 / move_left=좌향+검 가림 — 검 손
  기하로 교차 검증, 260628 스왑 사고 재발 없음)·통나무 탑승 깊이 정상·마차 대비 스케일
  적정. 로스터 카드 레온/루미엘/포포 라이브 확인.

## 남은 것 (후속 패스)

- **잡몹 통일**: skeleton/bat은 아직 픽셀 시트 — 복셀 glb 빌더 추가로 SPECIES 슬롯 자동
  픽업(코드 무수정). 강한 적(Boogeyman)·호위 3종(Warrior/Gatpa/Wizard) 복셀화도 대기.
- **포트레이트**: 카드 아트는 여전히 higgsfield 생성 이미지 — 복셀 렌더 통일 여부 미결.
- **HD 픽셀 빌보드 옵션 재검토**: 크레딧 확보 시 A안(목업 그대로) 비교 실험 여지.
- Healer 01.glb는 폴백으로 유지 중 — 복셀 룩 확정 후 제거(APK 용량 절감) 검토.
