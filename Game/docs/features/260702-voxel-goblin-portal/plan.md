---
tags: [Nordic, plan, visual, voxel]
type: plan
created: 2026-07-02
---

# 복셀 고블린 glb + 복셀 포탈 + 스테이지1 다리 파괴

`extended_15s_loop.mp4`(mokup1.png을 애니메이션화한 15.3s 레퍼런스)와 목업 수준으로
① 고블린을 3D glb로, ② 출구 포탈을 복셀 구조물로 고퀄리티화하고, ③ 사용자 지시로
**스테이지1의 두 번째 다리를 파괴**한 작업 기록.

## 크레딧 제약과 경로 결정

- higgsfield 계정(plusalpha.top@gmail.com) 잔액 **0.15cr**(Free) vs 3D 생성 최소 **5cr**
  (tripo preflight 실측) → AI 생성 불가.
- **크레딧 0 경로 채택**: Godot 코드로 복셀 모델을 조립하고 `GLTFDocument` export로
  진짜 `goblin.glb`를 생성(재질 왕복은 스모크 테스트로 선검증). 이후 충전 시 AI 생성
  glb로 **파일만 교체**하면 코드 무수정 업그레이드.

## 구현

1. **절차 복셀 고블린** — `scripts/tools/build_goblin_glb.gd`(SceneTree 도구):
   치비 프로포션 복셀 조립(초록 2톤·뾰족 귀·붉은 눈·이빨·로인클로스·검), 전방 -Z,
   `res://scripts/glbs/goblin.glb`(15KB) export. native height **0.96** 실측 →
   `CharacterMesh.NATIVE_HEIGHT` 등록.
2. **Enemy 종(species) 단위 선택** — `NORMAL_GLBS`→`SPECIES`(glb+sheet 통합).
   일반몹은 종을 랜덤으로 고른 뒤 **그 종의 glb가 디스크에 있으면 3D**(방향 회전+절차
   bob), 없으면 그 종의 시트 → goblin.glb만 있어도 slime/skeleton/bat은 시트 유지
   (전 잡몹 고블린화 방지). Boogeyman 재활용은 종 에셋 전무 시 최후 폴백으로 유지.
3. **포탈 풀 복셀 재작성** — `Board._build_portal`: 빌보드(portal.png) 제거, 복셀
   석재 3단 단상(전방 에이프런=계단) + 좌우 계단식 석탑(안5·밖3단) + 상인방을 균일
   블록으로 조립(톤 3종+이끼, `_stone_tone`=`_hash2` 결정론, MultiMesh 배칭).
   코어는 신규 `shaders/portal.gdshader`(GLES3-safe 극좌표 나선 EMISSION, 실패 시
   발광 프리미티브 폴백). OmniLight 스필·회전 링·상승 motes 유지.
4. **스테이지1 두 번째 다리 파괴** — `StageState.STAGES[0].broken_bridges=[17,18]`
   → `GameManager._apply_stage_config`가 `LaneConfig.broken_bridge_rows`에 주입
   (`_build_board` 이전). 효과: 그 강 행은 중앙 칸도 익사 칸(`is_drown_cell`,
   **통나무로만 횡단**), 지상 적은 건너지 못하고 물가에서 수평 배회(`ground_step`
   + `_first_water_row`), 타일은 물로 남고 `_build_broken_bridges`가 부러진 널빤지
   잔해를 결정론 배치. 성배마차는 물 면역이라 그대로 통과(마법 호위 연출).
   기본값 `[]`라 스테이지2·3과 기존 테스트는 불변.

## 검증

- 셀프테스트 **53/53 ALL PASS** (신규 8: goblin-glb-builds / portal-shader-loads /
  bridge-default-intact / broken-bridge-{drowns-center, blocks-ground, ground-sidles,
  first-band-intact} / stage0-breaks-second-bridge). `Main.tscn --quit-after 450` 에러 0.
- 쇼케이스 캡처(비헤드리스, forward_plus + gl_compatibility 양쪽): 고블린 3방향
  렌더(정면 붉은눈·검/뒷면/측면), 복셀 포탈+소용돌이 코어+이끼 블록, 파괴된 다리
  잔해 확인 — mokup1.png/레퍼런스 영상과 스타일 일치.

## 재생성 방법

```bash
# goblin.glb 재생성(모델 수정 시) — 이후 --import로 캐시 갱신
godot --headless --path Game --script res://scripts/tools/build_goblin_glb.gd
godot --headless --path Game --import
```

## 남은 것 / 후속

- slime/skeleton 복셀 glb는 같은 도구 패턴으로 확장 가능(이번 범위 밖).
- AI 생성 glb 업그레이드는 크레딧 충전 후 `glbs/goblin.glb` 교체만으로 적용.
- APK 재빌드·에뮬 검증은 후속.
