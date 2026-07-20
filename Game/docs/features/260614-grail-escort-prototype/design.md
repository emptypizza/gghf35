---
tags: [Nordic, design]
type: design
created: 2026-06-14
---

# Grail Escort 프로토타입 — 설계

원작(`game00nordic`, "Galapagos: Escort Mission")의 호송 코어 루프를 계승하되,
**Godot(GDScript) 3D + 4방향 그리드 + 검 든 용사 + 성배** 로 재구성한 프로토타입(엔진 Godot 4.7).

> **2026-06-27 업데이트 — 「길건너용사들」 비주얼 목업**: 호위 코어 위에 Crossy Road식
> 레인 시스템(잔디/강/길), 강 통나무 + frogger 횡단, 빛나는 포탈 골, 성배=마차(馬車) 비주얼,
> 영웅 로스터(라비/소희/아론), 스코어/코인, 목업형 HUD를 얹었다. `mokup1.png` 비주얼이
> 기준. 마일스톤 계획서: `260627-gilgeonneo-yongsadeul-mockup/plan.md`. 아래 설계에
> 변경 사항을 동기화했다(이 문서가 단일 진실).
>
> **2026-06-28 업데이트 — `mokup1.png` 비주얼 고퀄리티 패스(Godot 엔진 전용)**: 외부 생성 없이
> Godot 노드·GDScript·리소스만으로 인게임 비주얼을 끌어올렸다 — (1) **흐르는 강** GLES3 spatial
> 셰이더(`shaders/water.gdshader`, 월드 좌표 기반 seamless 파도+포말 발광), (2) **타일 입체화**
> (잔디=살짝 솟은 박스 3색 변주, 흙길=함몰 박스 2색), (3) **무드 라이팅 강화**(채도·블룸 상향 +
> 반대편 채움광으로 그늘면 복원), (4) **발밑 블롭 그림자**(빌보드 캐릭터 접지감), (5) **이동 가이드
> reticle**(`MoveGuide.gd`, 발밑 흰 하이라이트 박스 맥동), (6) 가장자리 숲·꽃 밀도 상향.
> **+ L/R 스프라이트 버그 수정**: 좌우 이동 시 주인공이 반대로 보이던 버그를 `knight_left/right.png`
> 콘텐츠 스왑으로 해결(추출 단계 라벨이 뒤바뀌어 있었음, 코드 로직은 불변). 계획서:
> `260628-mokup1-visual-upgrade/plan.md`.
>
> **2026-06-29 — 제품 방향 재확정(엔진/콘셉트 결정)**: 검수 과정에서 "Unity 공항 탈출 게임
> (소녀 주인공·가면 NPC·궤적 액션·아이템 생존)"으로의 전환안이 제기됐으나, 그 전제는 이 저장소·
> 기록 어디에도 근거가 없어(repo는 일관되게 Godot 성배 호위, 셀프테스트 41/41 통과) **폐기**했다.
> **확정 방향: 이 문서의 Godot 4.7 성배마차 호위 프로토타입을 유지·발전**한다. Unity 전환·마이그레이션은
> 하지 않는다. 이후 작업은 Godot 저장소 검수/개선(코드 구조 분리·테스트 보강·콘텐츠 확장 등)으로 진행한다.
>
> **2026-06-30 — 하단 영웅 소환 카드 UI 복원**: `Hud.gd`가 한동안 "상단 점수만" 최소 HUD로 축소돼
> 이 문서가 기술하는 하단 영웅 카드가 코드에 없었다(소환 백엔드 `_toggle_escort`/`_summon_escort`와
> `hero_summon_toggled` 시그널은 그대로 살아 있었음). 이번 작업에서 **하단 3카드(라비/소희/아론)를
> 다시 빌드**해 코드를 설계와 재동기화했다 — 카드 = 포트레이트(`assets/portraits/<id>.png`, 없으면
> 역할 아이콘 폴백) + 이름 + 레벨 배지, 탭하면 `hero_summon_toggled(index)`로 해당 영웅 glb 호위를
> 마차 옆 슬롯에 소환(다시 탭=거둠), **소환 중인 카드는 위로 솟으며 영웅색 테두리 + "출전중" 태그**로
> 강조된다. 셀프테스트 `hud-cards`(카드 수 == 로스터 수)로 교체. 소환 호위는 여전히 **코스메틱 동행**
> (전투/방어는 하지 않고 마차와 함께 전진). 활성 영웅 교체용 편집 오버레이는 이번 범위 밖(미복원).
>
> **2026-07-19 업데이트 — mockup2 그래픽 패리티 패스(UI 제외)**: 신규 타깃 목업(고밀도 픽셀/복셀
> 마을 + grok 애니 영상)의 환경 스타일을 이식했다 — ① **타일 텍스처 v2**(`make_map_tiles.py` 재작성:
> 32×32 픽셀아트 ×8 NEAREST, 잔디/길/물/판자 웜 팔레트 재생성 + `Board._ground_mat` NEAREST 필터,
> 타일 .import 밉맵 생성 켬 → NEAREST_WITH_MIPMAPS 실효(원거리 시머 방지)),
> ② **강 셰이더 v2**(`water.gdshader`: 월드 XZ 픽셀 블록 양자화 + 시간 계단화(6fps) + 4단 포스터라이즈
> + 셀 해시 반짝이(시간 항 `mod(tt, 41)` 랩 — 모바일 장시간 fp32 sin 범위축소 안전), 무광),
> ③ **복셀 블롭 나무**(빌보드/구체 → 잎 큐브 11개+몸통 1 고정, 코너·크기 0.95~1.35 변주, 초록+가을
> 주황/황금 팔레트, 잎 톤별 MultiMesh 배칭 + 반투명 접지 디스크 그림자, 덤불도 2단 큐브화),
> ④ **수련잎**(강 가터 열, y=-0.085 — 통나무가 위로 지나가며 잠깐 가린다), ⑤ **미드필드 소품**
> (포장마차·발광 돌가마·파란 차양 노점·손수레·울타리 러너 — 전부 무충돌, `FIELD_PROPS` 표가 단일
> 진실: 잔디 산포(숲·잔풀·꽃) 제외 셀을 표에서 유도, 대형 소품은 액터 칸 중심을 비우는 반 칸 시프트,
> 바퀴/말뚝/가로대/짐상자는 MultiMesh 배칭, 셀프테스트 props-* 4건이 계약 가드),
> ⑥ **틸트시프트 DOF**(`CameraAttributesPractical`, forward_plus
> 전용 게이팅 — 폰 gl_compat/헤드리스 자동 스킵, HUD 무영향), ⑦ 워터라인/디테일 웜 톤 튠. 포스트프로세스
> (채도 1.14 가드)는 불변 — 채도는 소스에 베이크. 게임 규칙·레인·충돌·입력·UI 불변. 검증: 맥 Godot 4.7
> 헤드리스 셀프테스트 181 PASS(코드리뷰 반영 후 — props-* 소품 계약 4건 포함, spine 포함 전체 통과)
> + `Main.tscn` 부팅 스크립트 에러 0 + xvfb/gl_compatibility 플레이 상태 스크린샷 육안 확인(리뷰 반영 전
> 라운드; 샌드박스 arm64에선 spine 2건이 바이너리 부재로 FAIL — x86_64/맥/안드로이드 무관).
> 계획서: `260719-mockup2-graphics-parity/plan.md`. 캐릭터 HD 픽셀 스프라이트·슬라임 주황 recolor는
> 아트 트랙(도토) 결정 대기 — 범위 밖.
>
> **2026-07-20 업데이트 — UX 개선 4종(일시정지 일관성·패배 사유·다음 스테이지·온보딩)**:
> ① **일시정지 일관성 패키지** — HUD 코인 비행 FX 레이어(`Hud._fx_layer`)를 `PROCESS_MODE_PAUSABLE`로
> 내려 일시정지 중 보상 연출(코인 비행·라벨 틱·차임)이 함께 얼어붙고(결과 오버레이·일시정지 버튼은
> ALWAYS 유지), 처치 콤보 창은 벽시계(`Time.get_ticks_msec`)가 아니라 **게임 시간 누적**
> (`GameManager._run_time` — pause 중 정지)으로 측정해 긴 일시정지가 콤보를 소멸시키지 않으며,
> 승/패 스팅(`win`/`lose`)은 8보이스 라운드로빈 **밖의 전용 예약 보이스**로 라우팅해 코인 틱 스팸이
> 재생 중인 스팅을 끊지 못한다(`AudioManager.STING_EVENTS`, `sfx()` API 하위 호환). 일시정지 시
> **풀스크린 반투명 스크림 + "일시정지" + "탭하여 계속" 오버레이**(탭 어디든 재개, 보드 제스처 무누수).
> ② **패배 사유 한 줄**(`GameManager.DamageCause`: 적 습격 `성배가 습격당했습니다` / 익사
> `용사가 물에 빠져 호위력이 소진됐습니다`)을 패배 결과 패널 요약 아래 표시. ③ 승리 결과에
> **"다음 스테이지" 1차 CTA**(다음 스테이지 존재 시에만 — 마지막 스테이지는 미표시;
> `StageState.select(current+1)` 후 `Main.tscn` 재로드 = StageSelect→Main과 동일 경로).
> ④ **첫 실행 온보딩 힌트**(스테이지1 최초 진입 1회, 세이브 `first_run_done` 플래그) —
> 드래그 힌트 + "성배마차를 포탈까지 호위하세요", 전 노드 `MOUSE_FILTER_IGNORE`(입력 무소비),
> 첫 자발 hop 또는 6초 후 페이드, 헤드리스(셀프테스트 e2e)에서는 표시/기록 모두 스킵.
> 셀프테스트 말미 "260720 UX pass" 섹션 18건 추가.

## 1. 게임 개요

- 4방향 그리드 보드 위에서 **자동 전진하는 성배마차(馬車)** 를 **검 든 용사**가 호위한다.
- 보드는 **레인 밴드**(잔디 / 파란 강 / 흙길)로 구성. 강은 통나무 다리(중앙)로 안전 횡단하거나,
  떠다니는 통나무에 올라타 건넌다(Crossy Road/Frogger식). 다리 밖 물에 빠지면 **익사**(잠긴 동안 좌상단 호위 HP가 조금씩 감소, **자발 hop으로 빠진 경우에만 hop 잠금** → 곧 물에 들어오기 직전 밟던 땅으로 첨벙 넉백).
- 짐승 적들이 성배로 추격해 오고, 용사가 몸으로 받아쳐(용사·적 양쪽 **1칸 상호 넉백** + 적 기절) 막는다.
- **클리어**: 성배마차가 끝 행의 **빛나는 포탈**에 도달.
- **게임오버**: 성배 HP 0.
- **스코어** = 마차가 전진한 행 수, **BEST** 세션 최고, **코인** = 적 처치 누적.
  - **코인 획득 연출(2026-07-14)**: 처치 지점(처치 순간 1회 unproject)에서 코인들이 팝 → 우상단 pill로 베지어 아크 비행(캐시워크식). 논리 지급(`_coins`/`SaveManager`)은 처치 즉시 **동기**(치명타 커밋 순서 유지), **HUD 라벨 갱신만 첫 코인 도착 콜백으로 지연** — 그 순간 pill 펀치 + `coin_chime`. 2.0s 내 연속 처치는 차임 피치 반음씩 상승(+7반음 캡, `GameManager.combo_pitch`) + 코인 4→7개 + 콤보 3부터 약한 punch_zoom. 런 종료(`_finalize_run`)/재시작은 라벨 강제 동기화. **(2026-07-20 일시정지 일관성)** 콤보 창은 벽시계가 아니라 **게임 시간**(`GameManager._run_time` — `_process`에서만 누적, pause 중 정지, `combo_after_kill` 순수 헬퍼) 기준이라 긴 일시정지가 콤보를 소멸시키지 않는다. 코인 비행 FX 레이어(`Hud._fx_layer`)는 `PROCESS_MODE_PAUSABLE` — 일시정지 중 코인 비행·라벨 틱·차임이 함께 얼어붙는다. 승/패 스팅은 SFX 풀 밖 전용 예약 보이스(§5 AudioManager)라 코인 틱 스팸에 끊기지 않는다. 상세: [골드 획득 연출 설계](../260714-gold-pickup-fx/design.md).
- 영웅 로스터: **라비 / 소희 / 아론**(id — 카드 표시명은 260720 정식화: **레온 / 루미엘 / 포포**). **게임 시작 시 마차 주변 호위는 아무도 없고**, 하단 HUD 영웅 카드를 탭하면 해당 영웅이 **호위 NPC로 소환**된다(다시 탭=거둠). 소환에는 **골드 비용**이 든다 — 레온(전사) 3 / 루미엘(힐러) 5 / 포포(마법사) 7. 소환 시 런 코인에서 **즉시 동기 차감**되고, 잔액이 비용 미만이면 거부된다. **카드 활성화(밝음·탭 가능)는 골드 도달 기준(3/5/7)** — 표시 잔액이 비용에 못 미치는 카드는 잠김(딤). **거둠은 환불 없음**(상세는 §시각/HUD 소환 골드 비용). (활성 영웅 교체는 편집 오버레이 제거와 함께 폐기 — 2026-07-09 잔존 배선 `hero_selected`/`Player.rebuild_visual`도 삭제.)
- 스테이지 10개 — `levels/levels.json`이 단일 진실(브라우저 레벨 에디터 `tools/design-site/levels.html` + 인게임 레벨 에디터 `LevelEditor.tscn`로 편집·생성, [레벨 디자인 툴 설계](../260702-level-design-tool/design.md), [인게임 레벨 에디터 업데이트](../260714-ingame-level-editor-update/design.md), [레벨 디자인 방법론](../260710-level-design-method/design.md)). 실시간 진행(입력 대기 없음).

## 2. 그리드 / 좌표

- 보드 **19칸(가로 x) × 30칸(세로 z)**, 타일 1.0 유닛.
- 성배 시작 `(x=GridUtil.Cols / 2, z=0)`, 용사 시작 `(x=GridUtil.Cols / 2 + 1, z=0)`, 목표 행 `z=GridUtil.Rows - 1`.
- `GridUtil`이 그리드↔월드 좌표 변환과 경계(클램프)를 담당.

### 2.1 레인 시스템 (`LaneConfig`)

- 행(z)마다 레인 타입을 **결정론적**으로 배치(RNG 미사용 → 헤드리스 테스트/리플레이 안정).
  - `z ≤ 2` 및 `z ≥ ROWS-2`: 항상 **잔디**(시작/포탈 안전지대).
  - 강 밴드 `RIVER_BANDS = [6..7, 17..18]`, 흙길 밴드 `PATH_BANDS = [12, 24]`, 나머지 잔디.
- **다리**: 강 레인의 중앙 `±BRIDGE_HALF(=1)` 칸은 통나무 다리(안전). 성배마차·용사가 이 다리로 강을 건넌다.
- **파괴된 다리(2026-07-02)**: 스테이지별 `broken_bridges`(StageState → `LaneConfig.broken_bridge_rows` 주입, 결정론)로 특정 강 행의 다리를 부술 수 있다. **스테이지1은 두 번째 강 밴드(z=17–18)의 다리가 파괴** — 그 강은 중앙 칸도 익사 칸이라 **통나무로만 횡단**하고, 지상 적은 건너지 못해 물가에서 수평 배회한다(`ground_step`). 성배마차는 물 면역이라 그대로 통과. 타일은 물로 남고 부러진 널빤지 잔해가 결정론 배치(`Board._build_broken_bridges`). 기본 `[]` = 기존 동작. 스테이지별 파괴 조합은 levels.json이 정의한다 — **10레벨 전부 상이한 조합**(셀프테스트 `levels-combos-distinct`가 보장, [260718 라인업 개편](../260718-stage-lineup-redesign/design.md)에서 레벨 2·5 중복 해소). 정본 역할표는 [260710 방법론 §3](../260710-level-design-method/design.md), 초기 기믹 히스토리는 [스테이지 2·3 기믹 설계](../260705-stage23-design/plan.md).
- `is_drown_cell(cx,cz)` = 강 레인 AND (온전한 다리의) 다리 칸 아님. 용사가 이 칸에서 통나무 위가 아니면 익사.
- 강 레인 통나무 드리프트: `river_dir(z)`(짝/홀 ±1 교차), `river_speed(z)`(레인별 1.0~1.7 u/s).

## 3. 액터별 이동 모델 (핵심)

| 액터 | 이동 | 방식 |
|---|---|---|
| **성배(Grail)** | 일정 속도(≈0.667 u/s)로 `+z` 연속 직진 | 기존 평균 속도(1타일/1.5초)는 유지하고 끊김 없이 전진. 목표 도달 시 `Win` 신호 |
| **용사(Player)** | 입력당 1타일 hop (4방향) + **모바일 반자동 주행(HUD 토글, 기본 OFF)** | **방향키/WASD 한 번 누름 = 1타일 hop**(누르고 있으면 일정 간격 연속 hop). 모바일 제스처는 **기본 수동(1제스처 = 1hop)**이고, 반자동 주행은 **인게임 HUD 토글 버튼으로 켠다**(2026-07-16 개정, `GameConfig.auto_move_enabled` 런타임 플래그): 토글 ON이면 **스와이프/드래그**만 방향을 **래치**해 착지할 때마다 같은 방향으로 연속 hop(주행) — 스와이프=주행 시작/조향. **탭은 주행을 시작하지 않는다** — 주행 중이면 정지(브레이크), 정지 중이면 단발 hop 1회(스트레이 클릭·브레이크 레이스가 무한 주행이 되지 않게). 0.12s 트윈, 경계 클램프 |
| **적(Enemy)** | **연속 슬라이드 + 직각 전용** | 일정 속도로 레인을 따라 이동. **타일 중심에 도달할 때만** 성배와의 맨해튼 거리를 줄이는 4방향 중 하나로 방향 전환. **대각선 이동 절대 없음**(팩맨 유령식 격자 추적). **지상 적은 강을 직진하지 않고 다리 칸으로 우회해서 건넌다**(`LaneConfig.ground_step`; 다리가 파괴된 강은 건너지 못하고 물가에서 수평 배회); **비행 적(박쥐)만 물 위를 직진**(`_flying`). 잡몹은 HP 1, 강한 적은 HP 2~3이며 더 크고 느리다. |

> 핵심: 성배는 마차처럼 일정 속도로 앞으로 굴러가고, 용사는 칸 단위 hop(길건너친구식), 적은 격자 레인 위 연속 이동이되 방향 전환은 타일 중심에서만 직각으로. 비스듬한 직선 돌진 금지.
>
> 입력 주: WASD/방향키는 **연속 벡터가 아니라 hop 트리거**로 처리한다(누름 이벤트 → 해당 방향 1타일 이동). 모바일 가상 조이스틱/스와이프도 같은 4방향 hop으로 양자화.
>
> 반자동 주행 주(2026-07-12): 스와이프/드래그가 `Player._auto_dir`를 래치하면 `_process`가 착지 시마다 그 방향으로 hop을 체인한다. 탭/스와이프 구분은 `HudGestureInput.resolve_delta`의 `tap` 플래그(`HUD_SWIPE_MIN` 미만 = 탭)로 전달된다.
>
> **반자동 토글 UI(2026-07-16, 기본 수동)** — 반자동 주행은 이제 상수가 아니라 런타임 플래그(`GameConfig.auto_move_enabled` static var, **기본 false**)이며, 인게임 HUD 우상단(일시정지 버튼 아래)의 **"자동이동 ON/OFF" 토글 버튼**(250×68 디자인px, ON=녹색/OFF=슬레이트)으로 켜고 끈다. 버튼은 GUI 레이어의 실제 `Button`이라 탭이 보드 제스처(`_unhandled_input`)로 새지 않는다(일시정지 버튼과 같은 보장). 상태는 `SaveManager`(`user://save.json`의 `auto_move`)에 저장되고 `GameManager`가 게임 씬 부팅 시 HUD 생성 전에 복원한다. **토글을 OFF로 바꾸면 진행 중 주행이 즉시 브레이크**된다(`Hud.auto_move_toggled` → GameManager가 `stop_auto_move`). 셀프테스트: `auto-toggle-default-off/-on/-off` · `auto-move-default-manual` · `gesture-glue-manual-swipe-hops-once` · E2E `auto-move-e2e-boots-manual` / `manual-e2e-swipe-hops-once` / `auto-toggle-e2e-enables` / `auto-move-e2e-swipe-cruise` / `auto-toggle-e2e-off-brakes`.
>
> **`apply_gesture(dir, tap)`** — 스와이프(비-탭)만 `set_auto_move`로 주행을 시작/조향한다. 탭은 절대 주행을 시작하지 않는다: 주행 중이면 `stop_auto_move`(브레이크), 정지 중이면 `try_hop` 단발 1회. 이유: `emulate_touch_from_mouse`로 데스크톱 클릭이 탭이 되므로 스트레이 클릭이 무한 주행이 되면 안 되고, 브레이크 의도 탭이 (직전에 조용히 자동정지한) 주행을 재시작해 버리는 레이스도 막는다.
>
> **첫 hop vs 연속 hop** — `set_auto_move`의 첫 hop은 의도적이라 열린 물칸이라도 실행한다(플레이어가 통나무/다리 타이밍을 노려 스와이프한 것). 그러나 `_process`가 체인하는 연속 hop(`_auto_step`)은 **다음 칸이 `LaneConfig.is_drown_cell`이면 진입하지 않고 물가에서 정지** — 반자동 주행이 강에 걸어 들어가 익사를 유발하지 않게. 다리 열(중앙 ±`BRIDGE_HALF`)은 익사칸이 아니므로 직진 주행이 다리를 그대로 건넌다.
>
> **래치 해제 조건** — ① hop 거부(보드 경계·수영 잠금 → 벽에 갈리지 않게 즉시 정지), ② 연속 hop의 물가 룩어헤드 정지, ③ 강제 이동(`knockback`/`splash_reset` — 위험지대로 걸어 들어간 주행을 재개하지 않음), ④ 키보드 입력(수동 우선), ⑤ 주행 중 탭(브레이크), ⑥ 게임 종료 `freeze()`, ⑦ HUD 자동이동 토글 OFF(설정 변경 즉시 주행 정지). 수영 잠금이 hop을 거부하므로 주행이 강을 공짜로 체인 통과하는 치즈는 생기지 않는다. `GameConfig.auto_move_enabled=false`(기본)면 기존 1제스처-1hop.
>
> **이동 궤적(MoveTrail, 2026-07-12 · 소멸 방식 개정 07-13 · 셀별 시차 소멸 07-16, 같은 날 방향 반전)** — 용사가 자발적으로 밟은 그리드 칸을 반투명 청록으로 칠하는 "한붓" 스트로크(발밑 이동 가이드 톤). 스트로크가 이어지는 동안 밟은 칸은 **최대 알파로 유지**된다. 마지막 스탬프 뒤 `IDLE_SECONDS`(0.35s) 동안 새 스탬프가 없으면 스트로크 종료로 판정하고, 완성된 획을 `HOLD_SECONDS`(0.15s) 더 보여준 뒤 **칠한 순서대로 꼬리가 따라오듯 지운다** — 처음 칠한 칸이 먼저, 마지막에 칠한 칸이 마지막에 사라진다(처음 구현한 역순 되감기는 07-16 플레이 피드백으로 순방향으로 뒤집음). 칸마다 짧은 quadratic ease-out 페이드(`TRAIL_FADE_CELL_SECONDS` 0.22s)를 돌리고, 시작 시점을 칠 순서 인덱스 × 스태거(`TRAIL_FADE_STAGGER_SECONDS` 0.05s ≈ 초당 20칸 진행)만큼 늦춘다. 스태거 총합은 `TRAIL_FADE_SPAN_MAX_SECONDS`(0.6s)로 상한 — 긴 스트로크(약 13칸 초과)는 간격이 압축돼 어떤 길이든 소멸이 최대 0.82s 안에 끝난다(3칸 스트로크는 ~0.32s로 기존 일괄 페이드 0.30s와 비슷한 스냅감). **완전히 사라진 칸은 즉시 칠 집합(`has_visited` = DoT 판정 집합)에서 빠지고**, 부분 페이드로 아직 보이는 칸은 유효하다("보이는 칠 = DoT 유효" — 보이지 않는 칠이 데미지를 주는 불공정 방지). 페이드 중 다시 이동하면 **남은(보이는) 칸만** 최대 알파로 복구해 획을 이어 그린다 — 이미 사라진 칸은 되살리지 않는다(지워진 꼬리가 순간 재출현하는 어색함 방지; 반납된 슬롯은 컴팩션으로 재사용). `Player.try_hop`이 셀을 실제로 옮긴 뒤 `hopped(cx, cz)` 신호를 쏘고(**자발적 이동만** — 키보드·스와이프·반자동 주행 모두 `try_hop` 경유; `knockback`/`splash_reset`/`ride`는 신호 없음), `MoveTrail`이 받아 익사칸이 아니면(다리 칸은 칠함) 그 셀을 찍는다(같은 칸 재방문은 dedup — 카운트 불변, 타이머와 알파만 복구). 렌더는 셀당 평면 쿼드 1개를 단일 MultiMesh(COLS*ROWS 프리할당, `use_colors` per-instance 색)에 스탬프해 드로우콜 1개 유지. 슬롯 순서 = 칠한 순서라 완전 소멸은 항상 머리 prefix → MultiMesh는 앞을 못 자르므로 **alpha-0 은퇴 + `_slot_of` 반납**으로 처리하고, 페이드 중 재입력의 첫 스탬프가 산 구간을 슬롯 0부터 **컴팩션**해 죽은 prefix를 회수한다(반복 부분 소멸에도 슬롯 누수 없음). 매 프레임 색을 다시 쓰는 것은 이동 중인 페이드 창 안의 칸뿐(O(창), O(스트로크) 아님). **설계 노트:** 한붓콤보 GDD의 "손 뗌 → 초기화"를 손가락 릴리즈(`HudGestureInput`)로 직결하는 대안도 검토했으나, **반자동 주행(탭 후 손 뗀 상태로 크루즈하며 계속 밟음)과 충돌**해(릴리즈 즉시 클리어는 크루즈 중 트레일을 잘못 지움) **스탬프 무입력 방식**을 채택했다. `MoveGuide`와 동일 라이프사이클(GameManager가 `_spawn_actors`에서 생성, `_restart`에서 해제). 셀프테스트: `movetrail-idle-arming` / `movetrail-fade-paint-order` / `movetrail-fade-partial-mid` / `movetrail-fade-restamp` / `movetrail-restamp-reuses-vanished-slot` / `movetrail-fade-clears`. §6·한붓콤보 GDD 참고.
> 카메라가 +z 방향을 바라보므로 화면 좌우와 월드 x축이 반대다. 키보드와 HUD d-pad의 좌우 입력은 화면 기준으로 맞춘다(A/◀ = 화면 왼쪽, D/▶ = 화면 오른쪽).

## 4. 충돌 / 전투 (거리 기반 판정, 매 프레임)

- **적 ↔ 성배**: 근접 시 `Grail.take_damage()` 호출 — 피해가 실제로 들어갔을 때만(HP−1, 1초 무적 + 깜빡임) 적 소멸 + 파티클.
  - `take_damage()`는 피해 적용 여부를 `bool`로 돌려준다. **무적 중이면 피해를 무시하고 `false`** — 이때는 공짜 처치/파티클 없이 적을 성배 반대 방향으로 넉백한다(무적이 끝나면 재충돌해 정상적으로 피해를 입힌다). `CombatResolver`는 `Grail.is_invincible()`을 선확인해 무적/피해 분기를 나눈다.
  - **치명타 콜백 순서(2026-07-09)**: 성배 즉사 히트에서는 피격/처치 콜백(`grail_damaged`/`enemy_killed` — SFX·셰이크·코인)이 `take_damage()`보다 **먼저** 실행된다. 치명타의 `take_damage()`는 동기적으로 `died` → `_on_lose` → `_finalize_run()`(`SaveManager.commit`)까지 내달리므로, 마지막 처치 코인이 커밋에 포함되고 피격음이 패배 징글 뒤로 밀리지 않게 하기 위함.
  - **치명타 이후 정지 가드(2026-07-10)**: 성배가 죽으면(hp≤0) `CombatResolver.resolve`는 즉시 루프를 중단한다 — 매 반복 시작 시 성배 생사를 재확인하고, `take_damage()` 직후에도 hp≤0이면 바로 return. 같은 프레임의 다른 적이 사후 SFX/코인/넉백/이중 `died`를 쏘지 못한다(성배 분기·용사 분기 모두 커버). 익사 쪽 대칭 가드: `GameManager._drown_player`도 `Grail.drain` 직후 `_state != PLAYING`이면 첨벙 SFX/파티클/카메라 셰이크/`splash_reset` 전에 return(치명 드레인이 동기적으로 패배 경로를 돌린 뒤 연출이 재생되는 것 방지).
- **적 ↔ 색칠된 궤적(도트 데미지, 2026-07-13)**: LoL 신지드 독장판식. `CombatResolver.resolve_trail`이 매 프레임, 각 적의 실제 점유 셀(`world_to_cell(position)`)이 `MoveTrail.has_visited`인지 보고, 칠해진 칸 위 적은 `GameConfig.TRAIL_DOT_DPS`(=2.0) 초당 `trail_dot`을 누적한다. 정수 HP 단위로 `take_hit()`이 적용되고(잔여 소수는 계속 누적), 궤적을 벗어나면 `trail_dot`을 0으로 리셋해 **칠해진 구역 위에 있을 때만** 피해를 준다. 처치 시 일반 처치와 동일 플로우(`queue_free`+목록 제거+`_on_enemy_killed` = 코인·사망 FX). 궤적은 마지막 스탬프 0.5s 뒤부터 **칠한 순서대로(꼬리부터)** 소멸하며(§3, 스트로크 길이 무관 최대 +0.82s), 완전히 사라진 칸은 그 즉시 `has_visited` 집합에서 빠져 DoT를 멈춘다 — 부분 페이드로 아직 보이는 칸만 유효("보이는 칠 = DoT 유효"). 먼저 칠한 칸부터 DoT 창이 닫히고 **갓 칠한 칸이 가장 오래 남는다**(적을 향해 갓 그린 칠일수록 오래 굽는다 — 순방향 반전의 게임플레이 이점). 약몹(HP1)은 갓 칠한 칸 하나 통과로도 죽고(0.6s 크로스 ≈ 1.2뎀), 강몹(HP2~3)은 지속 노출(다중 칸·재도색) 필요. `TRAIL_DOT_DPS=0`이면 비활성. 셀프테스트: `trail-dot-stops-on-vanished` / `trail-dot-burns-while-visible`. 신호/시각은 §3 MoveTrail 참고.
- **적 ↔ 용사**: 근접 + 적이 기절 상태가 아니면 → 적 HP−1, 용사는 반동 넉백.
  - HP 0이 된 적은 사망하며 짧은 사망 연출 후 정리된다(+ 코인 1 — 지급은 동기, 라벨은 코인 플라이 도착 시 갱신, §1 코인 획득 연출).
  - 살아남은 적은 **1칸 넉백 + 0.5초 기절**, 용사도 **1칸 넉백**(기절 없음) — 부딪칠 때 살짝 **대칭 상호 넉백**(2026-06-27 튜닝).
  - 넉백 거리는 충돌 순간의 연속 좌표가 아니라 각 액터의 논리 셀 중심 기준으로 계산한다.
  - **넉백 목적지 가드(2026-07-09, 2026-07-10 보강)**: 지상 적은 익사 칸(다리 밖 강물)으로 밀려나지 않는다 — 밀리면 `ground_step`의 물 위 분기로 강(파괴 다리 행 포함)을 걸어 건너게 되므로, 목적지가 익사 칸이면 밀림을 취소하고 기절만 적용. **취소 시 스냅 위치는 in-flight 경로 목적지(`_cell` — 이동 중엔 이미 성배 쪽 다음 칸)가 아니라 몸이 실제 점유 중인 셀(`world_to_cell(position)`)** — 취소 넉백이 적을 성배 쪽으로 순간이동시키는 일이 없다. 온전한 다리 칸으로는 밀리며, 비행 적은 기존대로 물 위로도 밀린다.

### 4.1 강 / 통나무 (Frogger)

- 용사의 논리 셀이 매 프레임 `is_drown_cell`이면(hop 중 포함 — 아래 참조):
  - (착지 상태) 그 행의 통나무(`Log`) 중 용사 x를 덮는 것이 있으면 → **탑승**(통나무 드리프트만큼 x로 실려 이동).
    실려서 보드 밖으로 나가면 익사.
  - 없으면 → **익사(점진 피해 + 직전 땅으로 넉백)**: 물에 잠긴 동안 좌상단 호위(성배) HP가 초당
    `WATER_DROWN_DPS(=1.0)`만큼 **조금씩 깎이고**(소수 HP라 HP 바가 부드럽게 줄어듦), `WATER_RESCUE_DELAY(=0.5s)`만큼
    잠기면 **물에 들어오기 직전 밟고 있던 땅(`_player_last_safe`)으로 첨벙 넉백**(`splash_reset`)된다 — 빠진 자리에서
    앞이 아니라 **왔던 땅으로 튕겨 나간다**. `_player_last_safe`는 `GameManager._process`가 매 프레임 `not
    is_drown_cell`일 때만 갱신해, 익사 칸에 있는 동안엔 "물 들어오기 전 안전 셀(땅·다리)"이 보존된다. 드레인으로
    HP가 0이 되면 패배. `GameManager._drown_player(_cz, delta)` → `Grail.drain(amount)`(무적 무관) → `health_changed`
    → HUD HP 바.
    (이전: 즉시 복귀·HP 손실 없음 → 2026-06-30 점진 피해 → **2026-06-30 직전 땅으로 넉백**(가장 가까운 비-강 행
    복귀에서 변경). 넉백 대상은 다리 칸도 포함하는 "직전 비-익사 셀"이라, 다리에서 옆 물로 빠지면 그 다리 칸으로 되돌아온다.)
  - **hop 체이닝 치즈 차단(2026-07-09, 2026-07-10 재설계)**: ① 개수면(착지 지점을 덮는 통나무 없음)으로 향하는
    **자발 hop(`try_hop`)은 공중에서 즉시 `Player.set_swimming(true)`(hop 잠금)** — swimming 동안 `try_hop`이
    거부되므로 연속 hop으로 강·파괴 다리를 공짜로 건널 수 없다. 단 **공중에서는 익사 콜백을 쏘지 않는다** — HP
    드레인·첨벙 SFX/파티클·카메라 셰이크는 착지 전에 시작되지 않고, 착지 프레임의 착지 판정이 결정한다: 통나무가
    있으면 탑승(잠금 해제), 없으면 그때부터 일반 익사 플로우 시작(드레인·구조 타이머 모두 **착지부터** 기산).
    통나무로 착지하는 hop은 잠금조차 걸리지 않는다(통나무 징검다리 유지). ② **swimming 잠금은 자발 hop 진입
    전용**: 넉백으로 물에 밀려 들어간 경우(`Player.knockback`), 통나무에 실려 보드 밖으로 나가는 경우는 드레인만
    받고 잠금이 걸리지 않아 **자력 hop 탈출이 가능**하다(`Player._hop_voluntary`로 강제 이동(knockback/splash_reset)과
    자발 hop을 구분). ③ **잠금 수명은 `WaterResolver`가 소유** — 안전 셀(구조 넉백 비행 포함) 또는 통나무 탑승
    프레임에 해제하고, `GameManager`(`_process`/`_drown_player`)는 더 이상 `set_swimming`을 만지지 않는다.
    (이전엔 hop 중 판정 스킵 + 비익사 프레임의 타이머 리셋 조합으로 방향키를 누르고 있으면 2칸 강·파괴 다리를
    ~0.03 HP만 내고 걸어서 건널 수 있었고, 2026-07-09판은 공중에서도 드레인이 시작돼 통나무 직전 착지 hop까지
    피해를 입는 데다 모든 익사 경로에 잠금을 걸어 넉백 낙수·보드 밖 표류의 자력 구조를 막았다.) 첨벙 SFX/연출은
    잠김이 이어지는 동안 `WATER_SPLASH_INTERVAL` 주기로만 재생(재착지마다 리트리거 스팸 제거).
- 성배마차는 물 면역(마법 호위 대상, 다리로 강을 건넌다). 물/통나무 익사는 **용사 전용 위험**(익사 시 호위 HP 점진 감소).
- **적의 강 횡단**(2026-06-30): 지상 적은 더 이상 물 위를 직진하지 않는다. 앞에 강이 끼면(`river_between`) 다리 열(중앙 ±`BRIDGE_HALF`)로 수평 우회한 뒤 다리 위에서 강을 건넌다(`LaneConfig.ground_step`). 다리 위 같은 행에서의 좌우 이동은 진동 없이 수평 스텝으로 처리. **박쥐(`gen/bat/`)만 비행(`_flying`)** — 물 위를 직진하며 시각적으로 살짝 떠 있다(그림자는 지면 유지 → 부양감).
- 적 종류: 잡몹 HP 1(기존 크기/속도), 강한 적 HP 2~3(더 큰 어두운 보라색, 약간 느림). 잡몹 스프라이트 4종(고블린/슬라임/스켈레톤/박쥐) 랜덤. **고블린은 좌측을 바라보도록 시트를 셀별 좌우 반전**(2026-06-30). **고블린·슬라임 종은 절차 복셀 glb로 3D 승격**(슬라임=주먹밥 슬라임, 2026-07-11 — §6).
- HP 0 → `GameOver`. 성배 `z=GridUtil.Rows - 1` 도달 → `Win`. 패배/승리 확정 시 성배·용사·적의 진행을 정지하고 `Hud`가 **중앙 결과 오버레이**를 띄운다(§5의 화면 흐름 참조).
- **게임오버 프레임 가드**(2026-07-03): 패배는 프레임 중간에도 날 수 있다(익사 → `Grail.drain` → `died` → `_on_lose`, 또는 성배 피격 → `died`). 그래서 `GameManager._process`는 상단 1회뿐 아니라 `WaterResolver.update`·`CombatResolver.resolve` **직후에도** `_state != PLAYING`을 재검사해, 같은 프레임의 스폰 tick·전투 resolve·코인 적립이 끝난 게임에서 돌지 않게 막는다(이전엔 그 프레임에 스폰된 적이 `_freeze_actors` 순회 이후 추가돼 얼지 않고 게임오버 화면 위를 돌아다녔다). 사후 입력도 차단: 홉 제스처(`hop_requested`)·호위 소환/해제(`_toggle_escort`)는 `_state == PLAYING`일 때만 수행하며, 키보드 홉은 `_freeze_actors`가 `Player`를 멈춰서 이미 차단된다.
- **프리즈 상태 정리(2026-07-09, 2026-07-10 보강)**: `_freeze_actors`는 단순 `set_process(false)` 대신 `Grail.freeze()`(무적 깜빡임 정리 — blink로 숨겨진 `_body`를 강제 표시, 안 하면 ~50% 확률로 마차가 투명한 채 결과 화면에 얼어붙음)와 `Player.freeze()`(이동 Run 루프 → Idle 복귀 — 안 하면 결과 화면 내내 제자리 뜀)를 호출한다. `Player.freeze()`는 **진행 중 이동 트윈도 kill한다** — `try_hop` 위치 트윈·`_hop_arc` 아크/스쿼시·`knockback`·`splash_reset` 트윈을 멤버로 들고 있다가 유효한 것을 모두 끊고 모델 포즈(y/scale)를 정착시킨다(안 하면 게임오버 순간 이동 중이던 용사가 결과 화면 위를 계속 미끄러지거나 스쿼시가 찌그러진 채 남음). 승리(`reached_goal`)/드레인 패배/치명타 패배 세 경로 모두 `_on_win`/`_on_lose` → `_freeze_actors`를 지나므로 공통 커버.
- **일시정지 입력 가드(2026-07-09)**: `Hud`는 `PROCESS_MODE_ALWAYS`라 pause 중에도 버튼이 눌린다 — 영웅 카드 탭을 스와이프와 동일하게 `_paused`로 게이트하고, `GameManager._toggle_escort`도 `get_tree().paused`면 무시한다(멈춘 화면 위 소환/SFX/펀치줌 방지).
- **일시정지 상태 오버레이(2026-07-20)**: 일시정지는 이제 글리프 교체만이 아니라 **풀스크린 반투명 스크림 + "일시정지" 패널 + "탭하여 계속" 힌트**(`Hud._build_pause_overlay`, 트리 최상단 = 얼어붙은 코인 FX 위)를 띄운다. `PROCESS_MODE_ALWAYS` + `mouse_filter STOP`이라 멈춘 트리에서 어디를 탭해도 기존 `_toggle_pause`로 재개되고 탭이 보드 제스처로 새지 않는다. 재개·재시작(`reset_pause`)에서 숨고, `set_can_pause(false)`(승/패 시네마틱 창)는 방어적으로 `reset_pause`를 불러 멈춘 트리가 고립(스크림 잔존 소프트락)될 수 없다. 코인 비행 FX 레이어는 `PROCESS_MODE_PAUSABLE`이라 멈춘 화면 위에서 보상 연출이 재생되지 않는다(§1 코인 획득 연출).

## 5. 씬 / 스크립트 구조

```
Game/
  project.godot
  Title.tscn             # 루트 CanvasLayer + TitleScreen 코드-빌드 UI
  StageSelect.tscn       # 루트 CanvasLayer + StageSelect 코드-빌드 UI
  LevelEditor.tscn       # 루트 CanvasLayer + 인게임 레벨 에디터(레벨 목록/폼/보드 미리보기/저장/플레이테스트)
  Main.tscn              # 루트 Node3D + 카메라/조명/보드/UI 조립
  KitCrash.tscn          # (신규 260720) 강남 크래시!! 미니게임 씬 — KitCrash.gd 하나만 붙인 thin wrapper, 본편 루프와 독립(내부 경로명 유지)
  audio/                 # (신규) 게임 사운드 WAV (BGM 2 + SFX 14). AudioManager가 res://audio/로 참조
  levels/levels.json     # (신규) 레벨 1~10 정의(이름·스폰 난이도·broken_bridges). 레벨 에디터로 편집, export는 include_filter="*.json"으로 동봉
  bin/                   # (신규) spine-godot GDExtension 4.2 (플랫폼별 바이너리, LFS. Android용 .so는 APK에 자동 번들)
  assets/onigirl/        # (신규) ONIGIRL00 반입 어셋 라이브러리 — Spine 4.2.43 캐릭터 12종(적 11+플레이어)+UI 일러스트+WAV. spskel/spatlas/spjson 규약·라이선스 주의는 assets/onigirl/README.md
  scripts/
    SaveManager.gd       # (신규) autoload: user://save.json 영속화(BEST·누적코인·영웅레벨·활성영웅·해금스테이지·사운드설정·first_run_done 온보딩 1회 게이트)
    StageState.gd        # (신규) autoload: 선택 스테이지 + 난이도(스폰간격/동시적수/강적비율/적속도/파괴다리). res://levels/levels.json 로드·검증(int 정규화), 플레이어 빌드에서는 인게임 에디터 저장본 user://levels_custom.json 유효 시 우선 사용(헤드리스 테스트는 사용자 저장본 무시), 스키마 불량 시 FALLBACK_STAGES(3레벨)로 통째 폴백. 보드 밴드는 고정이나 스테이지별 broken_bridges로 다리 파괴 레이아웃이 변동
    AudioManager.gd      # (신규) autoload: BGM 1채널(루프) + SFX 폴리포니 풀(8보이스) + 승/패 스팅 전용 예약 보이스(STING_EVENTS — 라운드로빈 밖이라 코인 틱 스팸에 안 끊김). 논리 이벤트명→파일. 헤드리스에서 안전(no-op)
    MenuUI.gd            # (신규) Title/StageSelect 공용 스타일 헬퍼(라운드 패널/아웃라인 텍스트/그라데이션 배경)
    TitleScreen.gd       # 타이틀(게임명 + START → StageSelect + 사운드 토글 + 강남 크래시!! 버튼 → res://KitCrash.tscn 미니게임 분기, 260720). 로비 BGM, MenuUI 톤
    StageSelect.gd       # 스테이지 카드 N장 2열 그리드(행 높이는 레벨 수에 적응, SaveManager 해금 상태로 잠금/해제) → StageState.select() 후 Main.tscn
    LevelEditor.gd       # 인게임 레벨 에디터. StageState.editable_data/replace_levels 기반으로 levels 스키마 6키를 편집, Undo/Redo, 레벨1 핀 가드, 저장(user://levels_custom.json), 선택 레벨 플레이테스트, JSON 클립보드 복사
    LevelBoardPreview.gd # LevelEditor용 19×30 보드 미리보기(강/길/잔디/다리/파괴다리/출발/포탈)
    KitCrash.gd          # (신규 260720) 강남 크래시!! 미니게임 렌더/입력(Node2D _draw 기반) — 생성형 서울 배경(패널 이음새 교차), 택시·분리형 크레인(파워 장력/72% 훅 분리), 차량별 다단 FX·잔해 페이드, 본편 루프와 독립
    KitCrashSim.gd       # (신규 260720) 강남 크래시!! 내부 순수 로직 심(RefCounted, 노드/렌더 무의존 — 기존 kit/rainbow/wet 타입과 LogicTests kitcrash-* 계약 유지). 상세: 260720-kit-crash-minigame/design.md
    GameManager.gd       # 상태(Playing/Win/Lose), 스테이지 난이도 적용, 적/통나무 스폰, 물 판정, HP/스코어/코인, 호위 NPC 소환/해제(_toggle_escort/_summon_escort/_dismiss_escort), 활성 영웅 교체(편집), 사운드·세이브 훅, 재시작, 패배 사유 기록(DamageCause: 적 습격/익사 → 결과 사유 한 줄), 게임시간 콤보 창(_run_time/combo_after_kill), 다음 스테이지 전환(next_stage_pressed → select+씬 재로드), 온보딩 게이트(should_show_onboarding — 헤드리스 제외)
    GridUtil.gd          # 그리드↔월드 변환, 경계
    LaneConfig.gd        # (신규) 레인 타입(잔디/강/길) 결정론 배치, 다리/익사/통나무 파라미터, 지상 적 강 우회 경로(river_between/ground_step)
    Board.gd             # (신규) 레인 타일(머티리얼별 MultiMesh 배칭, 잔디/흙길=솟은·함몰 박스, 강=흐르는 물 셰이더) + 다리 + 가장자리 소품(나무/덤불/바위/그루터기/상자/배럴/통나무더미) + 꽃 + 랜드마크(집/대장간/상점/울타리) + 계단·블록·파티클 포탈
    shaders/water.gdshader # (신규, 2026-06-28) GLES3-safe spatial. 월드 좌표 기반 seamless 파도+포말 발광. 강 타일 단일 배치
    MoveGuide.gd         # (신규, 2026-06-28) class_name MoveGuide. 플레이어 발밑 흰 하이라이트 박스 reticle(4변, 맥동). 시각 전용, GameManager가 attach(player)
    Log.gd               # (신규) 강 통나무 드리프트 플랫폼(래핑), 탑승 판정, 물 위 bob 시각 피드백
    HeroRoster.gd        # (신규) 영웅 데이터(id ravi→Warrior / sohee→Gatpa(assets/) / aron→Wizard — id는 세이브 키라 불변) + portrait_path·badge_color·role_icon. 표시명은 260720 정식화: 레온(전사)/루미엘(힐러)/포포(마법사). 활성영웅·레벨은 SaveManager 영속, 라이브 교체 가능
    CharacterMesh.gd     # (신규) glbs/·assets/ 복셀 캐릭터를 타일 기준으로 정규화(고정 스케일+Idle 루프), pivot 래핑 로더. native 실측 높이는 NATIVE_HEIGHT 등록 필수
    Grail.gd             # 연속 전진, HP, 무적, Win/Death 신호 — 비주얼은 성배마차(몸체+캐노피+바퀴+발광 성배)만. 호위 동행은 Grail이 만들지 않고, GameManager가 카드 소환 시 마차에 attach(상시 동행 아님)
    Player.gd            # 4방향 grid hop(키 입력 트리거), 넉백 충돌, 통나무 탑승(ride)/익사 복귀(splash_reset), 익사 중 hop 잠금(set_swimming — 자발 hop 진입만, _hop_voluntary로 강제 이동과 구분), 종료 프리즈(freeze — Run→Idle 정리 + 이동 트윈 kill). 메시=절차 복셀 주인공 hero_voxel.glb(1순위, 260720 — pivot yaw 회전 4방향, 정적 메시라 hop 아크+스쿼시가 모션 담당), 폴백=Healer 01.glb(Idle/Run 클립)→흰머리 기사 4방향 빌보드(gen/hero/)→영웅 glb
    Enemy.gd             # 연속 직각 그리드 추적(스테이지 속도배수, 지상=LaneConfig.ground_step로 강은 다리 우회 / 박쥐=_flying 물 위 직진+부양), 충돌 판정(1칸 넉백 — 지상 적은 익사 칸으로 안 밀리고, 취소 시 점유 셀로 스냅). 메시=일반몹→스프라이트 4종 랜덤(고블린 `gen/goblin/`은 higgsfield 생성 로우폴리 3D를 게임 카메라 부감(~35°) 각도로 렌더한 빌보드 시트, 2×2 호흡 idle, 진행 x부호로 `flip_h`) / 강한적→Boogeyman glb(스프라이트 폴백은 bat 제외 — 지상 계약 유지), 폴백=프리미티브
    Hud.gd               # 목업 HUD: 상단(Guardian/HP바/스코어/BEST/코인) + 하단 영웅카드(포트레이트 `assets/portraits/<id>.png`(higgsfield 생성 로우폴리 카드아트)·없으면 역할아이콘 폴백, 탭=호위 NPC 소환/해제(일시정지 중 무시), 카드에 소환/호위 중 표식 + 골드 비용 배지(코인 아이콘+가격, 포트레이트 우하단 — 카드 비활성 딤 상태에서도 표시) → hero_summon_toggled) + 스와이프/드래그 + 코인 획득 연출(play_coin_burst 베지어 코인 플라이/punch_coin_pill/show_coin_float_text — _fx_layer는 PROCESS_MODE_PAUSABLE, 일시정지 시 동결) + 일시정지 상태 오버레이(스크림+"일시정지"+"탭하여 계속", 탭=재개) + 결과 패널 패배 사유 한 줄·"다음 스테이지" 버튼(동적 버튼 스택) + 첫 실행 온보딩 힌트(show/dismiss_onboarding_hint, 전 노드 MOUSE_FILTER_IGNORE). OS 이모지→노드 아이콘(Polygon2D 검/하트/지팡이, 드로운 금화). (편집 패널·hero_selected는 제거됨)
    WindowFit.gd         # autoload: 데스크톱 창을 9:16으로 리사이즈(모바일/헤드리스 비활성)
    LogicTests.gd        # GridUtil + LaneConfig(강 우회 ground_step 포함) + Log/강 + 적·기사 스프라이트 + 슬라임 glb(로드·텍스처 계약) + 물셰이더/MoveGuide + 로스터(+소환 비용 [3,5,7]·apply_summon_cost 게이트)/보드해시/HUD카드/결과 오버레이(+일시정지 카드 탭 게이트) + 코어 전투/성배 피해(치명타 콜백 순서·치명 후 루프 중단)/익사 라이브 경로(공중 잠금·착지부터 드레인·캐리어 해제/자력 탈출·swimming 잠금·넉백 물 가드(점유 셀 스냅)·프리즈 정리+트윈 kill) + 세이브 병합 + 레벨 검증자/스폰 물 리젝트 + Spine 확장/스켈레톤 로드 + 코인 획득 연출(combo_pitch 순수 헬퍼·버스트 수명·라벨 지연/finalize 동기화) + 260720 UX(FX 레이어 pausable·일시정지 오버레이 수명·게임시간 콤보·스팅 예약 보이스·패배 사유·다음 스테이지 버튼·first_run/온보딩 게이트) + 260720 캐릭터 패리티(복셀 주인공 glb 로드·텍스처/emission 계약·NATIVE_HEIGHT 실측 일치·로스터 정식명 레온/루미엘/포포) + 260720 강남 크래시!! 미니게임 심 kitcrash-* 10건(상자 생성 결정성·게이지·발사 벡터·급강하 규칙·상자 효과·시드 퍼징 60판) + 생성 에셋 6건(로드·투명도·마젠타 잔색·배경 크기·FX 프레임/셀 경계) 헤드리스 셀프테스트, Tests.tscn으로 실행(전체 PASS 게이트)
```

- **autoload 4종**(project.godot 순서): `SaveManager` → `StageState` → `AudioManager` → `WindowFit`. SaveManager를 먼저 둬 AudioManager가 사운드 설정을 읽을 수 있게 한다.
- **스크래치 폴더 주의**: `Game/scripts/newexperment/`는 2D 에셋 실험용으로 `.gitignore` 처리(게임이 쓰는 오디오는 `Game/audio/`로 편입). 루트 스크린샷도 ignore.

- 화면 흐름: `Title` → `Stage Select`(스테이지 10 — levels.json) → `Play` → **결과 오버레이**(승=`도착!`/패=`임무 실패`, `GameConfig.TEXT_RESULT_*`)에서 **다시 하기**(같은 판 in-place 재시작 `GameManager._restart`) 또는 **스테이지 선택**(`StageSelect.tscn` 복귀). 결과 오버레이는 `Hud`가 코드-빌드하는 풀스크린 딤 배경(`mouse_filter STOP` — 탭이 보드 제스처로 새지 않음) + 중앙 패널(타이틀·요약·버튼, `process_mode ALWAYS`)이며, 버튼이 `retry_pressed`/`menu_pressed`를 emit해 `GameManager`(`:51-52` 연결)로 이어진다. `show_result`가 오버레이를 채우고 표시, `hide_result`가 숨기며 `result_visible`이 실가시성을 반환한다(2026-07-03 구현 — 이전엔 `show_result`가 요약 문자열만 저장하고 `result_visible`이 `false` 하드코딩이라 게임오버가 막다른 길이었다). **(2026-07-20)** 패배 시 요약 아래 **사유 한 줄**(`result_detail_text` — 적 습격/익사, `GameManager.defeat_cause_text(_last_damage_cause)` 선택; 승리는 미표시)이 붙고, 승리 시 다음 스테이지가 존재하면(마지막 스테이지 제외, `has_next_stage`) 버튼 스택 맨 위에 **"다음 스테이지"** 1차 CTA가 추가된다 — `next_stage_pressed` → `StageState.select(current+1)` 후 `Main.tscn` 재로드(StageSelect→Main과 동일 경로; in-place `_restart`는 스테이지별 파괴 다리 보드를 재구성하지 못하므로 씬 재로드가 정본). 버튼 스택은 `show_result`가 동적 배치(2버튼=기존 패널 560 지오메트리 유지, 3버튼=676). 시작 씬은 `res://Title.tscn`이며, 화면 스크립트는 씬에 UI 자식을 저장하지 않고 `_Ready()`에서 코드로 빌드한다. **(260720)** 타이틀 메뉴의 **강남 크래시!! 버튼**은 본편 흐름과 별개로 `res://KitCrash.tscn` 미니게임으로 분기한다(내부 타이틀의 X 버튼 → `Title` 복귀; 순수 로직은 [KIT CRASH!! 미니게임 설계](../260720-kit-crash-minigame/design.md), 생성 에셋/렌더는 [강남 크래시!! 비주얼 리스킨](../260720-gangnam-crash-reskin/design.md)). 메뉴 화면(`Title`/`StageSelect`)은 `Hud`와 동일하게 `CanvasLayer` 루트 아래 중앙 정렬 `Control` 자식을 둔다.
- **첫 실행 온보딩 힌트(2026-07-20)**: 스테이지1 **최초 진입 1회**(세이브 `first_run_done` 게이트 — 표시 즉시 `mark_first_run_done`으로 기록해 앱이 중간에 죽어도 재노출 없음), `드래그해서 이동` + `성배마차를 포탈까지 호위하세요` 반투명 패널(`Hud.show_onboarding_hint`). **전 노드 `MOUSE_FILTER_IGNORE`** — 입력을 절대 소비하지 않는다(제스처/버튼 무영향). 해제는 첫 자발 hop(`Player.hopped` one-shot) 또는 `ONBOARD_HINT_SECONDS`(6s) 타임아웃의 짧은 페이드(가시성은 즉시 꺼져 검증 결정적), 재시작도 즉시 해제. **헤드리스에서는 표시/기록 모두 스킵**(`GameManager.should_show_onboarding` 순수 게이트) — e2e 셀프테스트가 라이브 세이브로 `Main.tscn`을 부팅해도 오버레이·디스크 쓰기가 없어 결정성이 유지된다.
- 적 스폰: 성배(마차)에서 최소 10칸(링 10~16칸) 떨어진 주위 그리드 레인에 스냅해 생성. **강(물) 행은 리젝트**(2026-07-03 — 물에서 출발한 지상 적은 `ground_step`의 도하 금지 가드를 우회해 물을 걸어 건너던 버그 방지, 폴백도 비-물 행으로 스캔). 동시 적 수는 `GameManager`가 제한하고, 기본 스폰 간격은 2.5초로 둔다.
- 입력: Godot `InputMap`에 `move_left/right/up/down`(WASD + 방향키) 정의 → **누름 이벤트로 1타일 hop 트리거**(이동 중에는 입력 버퍼/무시 처리). 모바일은 HUD의 **스와이프/드래그**(짧은 드래그=탭=전진, 긴 드래그=해당 방향)가 같은 4방향 hop을 발생. 화면형 가상 d-pad는 목업 HUD(영웅 카드)와 겹쳐 제거.

## 6. 카메라 / 아트 (메시 + 프리미티브 + 빌보드)

- **고정 각도 isometric 추적 카메라**: 성배(또는 성배·용사 중점)에 고정 오프셋, z 전진을 부드럽게 lerp 추적(길건너친구 룩).
- 타깃 디스플레이는 모바일 세로형 1080×1920 포트레이트이며, 19칸 폭 보드가 잘리지 않도록 카메라는 keep-width로 둔다.
- 카메라는 원근 → 직교(orthographic) 투영으로 전환한다. `Size`=직교 가시 폭(`KeepAspect=Width` 기준)이며, 각도/look-ahead 추적은 동일하게 유지한다. (`Size`·각도는 스크린샷 튜닝 대상)
  - **2026-06-27 비주얼 패스**: `Size`를 7→**11**로 넓혀 보드 폭·가장자리 소품·전방 레인을 더 보여준다(`CAMERA_LOOK_AHEAD` 7→8.5, 오프셋 높이 11→12). 게임플레이/입력/액터 로직은 불변.
  - **2026-06-30 사선 강화**: 탑다운에 가깝던 각도를 더 비스듬히(오블리크) 낮춰 길건너친구식 입체감을 살렸다 — `CAMERA_OFFSET` (0,12,-8.5)→**(0,10.5,-10.5)**, `CAMERA_LOOK_AHEAD` 8.5→**10.5** (부감 ~35°→~27°). 게임플레이/입력/액터 로직은 불변(각도는 `GameConfig`에서 튜닝).
- 데스크톱 테스트 창은 시작 시 모니터에 맞춰 9:16을 유지한 채 자동 리사이즈하고 중앙 정렬한다(`WindowFit` autoload). 모바일/헤드리스에서는 비활성화한다.
- 세로 화면용 look-ahead를 적용해 카메라가 포커스보다 +z 앞을 바라보며, 액션은 화면 하단 1/3 근처에 두고 진행 레인이 위쪽으로 길게 차도록 한다.
  - **2026-07-06 시네마틱 카메라 레이어(`CameraDirector`)**: 정사영/`KEEP_WIDTH` 프레이밍(19칸 no-crop)은 그대로 두고,
    그 위에 상태 보유 `CameraDirector`(`scripts/CameraDirector.gd`, `RefCounted`)를 얹어 "시점 전환·연출"을 추가했다.
    `CameraRig`는 순수 베이스-포즈 math로 축소(`setup`/`focus_of`/`base_position`/`look_target`; 기존 `update`/`snap`은 디렉터로 이관).
    `GameManager`가 `_cam_dir`를 소유하고, `_process`를 재구조화해 **종료(WIN/LOSE) 후에도 카메라만 계속 업데이트**(무빙 재생)한다.
    - **스테이지 인트로 확립샷**: 시작 시 카메라를 더 높고 뒤로(+살짝 넓게) 변위 → 스무딩으로 플레이 포즈에 정착(첫 진입 풀, 재시작 짧게).
    - **트라우마 셰이크**(`trauma²` 스케일, `look_at` 이후 화면평면 가산 + 롤, 매초 감쇠 — 스무딩 상태 미오염 transient):
      성배 피격(강)·적 처치·호위 피격/전사·익사 첨벙에 배선.
    - **소환 펀치줌**: 호위 소환 시 미세 push-in 킥(+미세 셰이크).
    - **승리 무빙**: 성배로 push-in + 살짝 요(yaw). **패배 무빙**: 느린 push-in + 하강 틸트(요 없음). 무빙을 보여준 뒤
      `_on_win`/`_on_lose`가 결과 오버레이를 `CAMERA_VICTORY_HOLD`/`CAMERA_DEFEAT_HOLD`만큼 지연 표시(`_defer_result`; 상태가 바뀌면 취소).
    - `_restart`는 `_cam_dir.snap`으로 위치+셰이크/줌/모드를 리셋하고 짧은 인트로를 재장전한다(재시작이 이전 무빙 포즈를 상속하지 않음).
    - 튜닝 상수는 전부 `GameConfig`의 `CAMERA_SHAKE_*`/`CAMERA_ZOOM_*`(min/max 클램프로 빈 열 노출 억제)/`CAMERA_INTRO_*`/
      `CAMERA_VICTORY_*`/`CAMERA_DEFEAT_*`/`CAMERA_SUMMON_*`. 셰이크 노이즈는 결정론적 사인 합(헤드리스/셀프테스트 안전),
      추가 후처리(DOF·원근 전환) 없음 → 모바일 gl_compat 무영향. 검증: 셀프테스트 ALL PASS + 창모드 `--write-movie`로
      인트로 정착·승리(yaw push-in)·패배(하강 push-in) 무빙 육안 확인.
    - **2026-07-06 폴리시(레퍼런스 반영)**: `su18.mov`/`gts.mov`(느리고 절제된 3/4 전투 카메라)를 근거로 ① 인트로 확립샷에
      자체 느린 이징(`CAMERA_INTRO_DUR` 1.3s / `CAMERA_INTRO_RATE` 3.0 < 팔로우 5.0)을 줘 더 의도적인 리빌로 만들고,
      ② 승/패 무빙 동안 **시네마틱 레터박스**(HUD 위 CanvasLayer의 상/하 검은 바, `CAMERA_LETTERBOX*` 플래그·트윈,
      `MOUSE_FILTER_IGNORE`로 입력 미차단)를 인/아웃(재시작 시 아웃)해 결과 화면을 감싸도록 했다. 레퍼런스가
      "조용한 카메라"라 속도반응 줌은 의도적으로 제외. (게임오버 지연 결과 오버레이가 일시정지 버튼을 즉시 가리지 못하던
      리그레션은 `Hud.reset_pause()` + 재시작/메뉴/StageSelect에서 `paused` 해제로 수정.)
- **무드 라이팅**(2026-06-27 도입 → 2026-06-28 강화 → **2026-06-28 톤 완화**): `ProceduralSkyMaterial`
  한낮 하늘 + 하늘 기반 앰비언트 + 따뜻한 태양광 + Filmic 톤맵 + 반대편 채움광 구성.
  **2026-06-28 톤 완화**: 이전(채도 1.16·노출 1.05·블룸 `glow_intensity 0.55`/`bloom 0.12`·앰비언트
  1.4)이 화면을 과하게 "쨍쨍"하게 띄우고 그림자를 씻어내, 자연스러운 오후 햇살로 낮췄다 —
  하늘 `energy_multiplier 0.85`, 앰비언트 `energy 1.05`/`sky_contribution 0.55`, 노출 0.95,
  `adjustment`(밝기 1.0·대비 1.05·**채도 1.06**), 블룸은 발광체만 번지게(`intensity 0.28`·`bloom 0.04`·
  `hdr_threshold 1.25`). 태양광 `energy 1.0`·`shadow_opacity 0.8`·`blur 1.5`·`PARALLEL_4_SPLITS`로
  그림자가 또렷하되 가장자리는 부드럽게 떨어진다. 채움광도 `0.34`로 약간 낮춰 음영 대비를 살렸다.
  **접지 음영(SSAO)** 추가: 캐릭터·소품이 바닥·서로에 닿는 곳에 부드러운 그늘(`radius 0.9`·
  `intensity 1.4`)을 줘 "그림자 쉐이딩"을 보강(forward_plus 전용, gl_compat에선 무시되나 거기선
  실루엣 그림자가 접지를 담당). `CharacterMesh.set_sun_direction()`으로 실제 태양 진행 방향을
  전달해 빌보드 실루엣 그림자가 태양과 같은 방향(좌하단)으로 늘어진다.
  - **2026-06-30 glb 그림자 일관화(연출 버그 수정)**: glb 적(Boogeyman 등)의 발밑 블롭 그림자가 작은 원판이라
    몸통 바로 밑에 가려져 "일부 NPC만 그림자가 없는 것처럼" 보이던 버그 수정 — `make_blob_shadow`도 실루엣
    그림자와 동일하게 태양 수평 방향으로 길쭉하게 드리우고 살짝 오프셋해, 스프라이트 적과 glb 적의 그림자가
    일관되게 옆으로 읽힌다(라이트 그림자 비의존이라 데스크톱/모바일 동일).
- 캐릭터는 `glbs/` 복셀 메시, 배경/소품은 프리미티브/빌보드 + 텍스처(점진 교체 중):
  - **2026-06-27 prop 빌보드 패스**: 나무·통나무·성배마차·포탈 4종을 생성형 2D 아트로 교체.
    higgsfield `z_image` 생성 → 배경 제거(투명 PNG) → `scripts/gen/props/{tree,log,cart,portal}.png`.
    `CharacterMesh.build_billboard(tex, world_size, fit)`가 카메라-페이싱 `Sprite3D`(billboard·unshaded·
    `ALPHA_CUT_OPAQUE_PREPASS`·밑면 바닥정렬)를 생성. **텍스처가 없으면 각 prop의 기존 프리미티브로 폴백**(헤드리스/누락 안전).
    포탈은 빌보드 + 상승 파티클 유지(회전 링·맥동 코어 제거), 성배마차는 빌보드 + bob 유지(바퀴 굴림 제거).
  - **2026-07-07 개천 통나무 glb화(`Log._build_visual`)**: 빌보드였던 강 통나무를 절차 생성 `glbs/log.glb`로 교체(1순위). `tools/build_log_glb.gd`(SceneTree)가 저폴리 5메시(따뜻한 갈색 껍질 원기둥 몸통 + 양 끝 밝은 톱단면 인셋 원판 2 — 몸통 자체 바크 엔드캡이 테두리가 되어 나이테 링처럼 읽힘 + 윗면·측면 옹이 그루터기 2)를 조립해 `GLTFDocument`로 익스포트(`mesh.material`). +X(드리프트/탑승 축)로 눕히고 **최종 반경(0.28)·단위 x-span(실측 `LOG_NATIVE_LEN`=1.05)** 으로 모델링 → `Log`가 `scale=(length/1.05, 1, 1)`로 **길이축만 신축**(원기둥이라 단면 왜곡 없음; 모든 자식 회전이 90° 배수라 비균일 스케일에도 shear 없음). `LOG_Y=0.10`으로 물에 반쯤 잠긴 느낌(bob·drift는 기존 `_process` 그대로). **통나무 길이·차지 폭·행 배치는 빌보드와 동일 → 게임플레이/가독성 불변**, 탑승은 위치 기반이라 비주얼만 교체. glb 없으면 빌보드(log.png)→프리미티브 폴백 유지. 3D 주인공과 함께 깊이 버퍼가 가림을 처리하므로 구 빌보드용 render_priority/blend 핵은 통나무엔 그대로 두되(폴백 경로) glb엔 불필요.
  - **2026-07-02 렌더 레이어링(주인공>통나무) 수정**: 강 밴드가 2칸이라 근접 행 통나무가 깊이상
    주인공을 가리던 문제를 Crossy Road식으로 해결. 주인공·통나무 빌보드만 blend 큐(`ALPHA_CUT_DISABLED`,
    깊이 미기록)로 옮기고 `render_priority`로 순서를 준다 — `CharacterMesh.PRIORITY_PLAYER(2)` >
    `PRIORITY_LOG(0)` > `PRIORITY_SHADOW(-1)`가 단일 기준. 주인공을 실제 깊이로 가려야 하는 것
    (마차·포탈 = `build_billboard` 기본, **일반몹 스프라이트** = `Enemy._build_sprite`)은
    `ALPHA_CUT_OPAQUE_PREPASS`로 깊이를 기록하므로 깊이 테스트가 가림을 결정한다 → 근접 행의 적은
    주인공을 정상 차폐하고, 통나무만 늘 주인공 아래로 그려진다. (`build_billboard` 자체 기본값은
    여전히 `ALPHA_CUT_OPAQUE_PREPASS`이고, 주인공·통나무 호출부에서만 blend로 덮어쓴다.)
  - 바닥: **레인 타입별 타일**에 절차적 톱다운 텍스처(`gen/map/tiles/`: 잔디/강/흙길/널빤지, seamless)를
    albedo로 입힘. 텍스처가 없으면 기존 플랫 색으로 폴백. 강 중앙 통나무 다리 판자.
    - **2026-06-28 입체화·흐르는 강**: 잔디·흙길 타일을 평면(PlaneMesh)에서 **살짝 솟은 박스**(BoxMesh)로
      바꿔 입체감을 줬다 — 잔디는 윗면 y=0의 3색 톤 변주(`_hash2`로 분포), 흙길은 윗면 y=−0.05로
      **함몰**시켜 길이 패인 느낌. 강 타일은 `shaders/water.gdshader`(GLES3-safe spatial, **월드 좌표
      기반**이라 타일 경계가 이어짐) 단일 배치로 **흐르는 물**: 사인 합성 파도 + 포말 크레스트(EMISSION
      → 블룸) + 심/천수 색 믹스. 셰이더 로드 실패 시 평면 색 폴백.
  - 가장자리 숲/소품: 나무·덤불·바위·그루터기·상자·배럴·통나무더미를 결정론 배치(단일메시는 MultiMesh). 잔디 위 데이지 꽃 클러스터 산포. 랜드마크 집/대장간(발광 화로)/상점/울타리.
    - **2026-07-02 밀도 패스(mokup1 근접)**: 직교 카메라(size=11, KEEP_WIDTH, 중심 x≈9.5)의 가시 열은 **x∈[4,15]** 뿐인데,
      기존 `edge_cols=[0,1,2,16,17,18]`·랜드마크(x=2/16)가 전부 화면 밖이라 보드가 빈 잔디로 보였다. → **엣지 숲을 가시 여백
      `[4,5,6,13,14,15]`로 이전**(밀도 그라데이션: 바깥 4/15=나무·통나무더미 촘촘, 안쪽 6/13=낮은 소품만, 중앙 hug-lane x8-10 비움).
      **랜드마크는 포탈 옆 HQ 마을 군집**(z=27,28: 대장간·집·상점·울타리·통/상자)으로 재배치(숲은 z≤26만 담당해 겹침 방지).
      신규 지형 디테일 레이어(전부 불투명·MultiMesh·무충돌): 잔디 잔풀 다발+조약돌(`_build_ground_detail`), 강가 젖은 흙 띠+포말
      라인(`_build_riverbanks`), 흙길 테두리+바퀴자국(`_build_path_detail`). 잔디 틴트를 올리브로 넓히고 군집형 어두운 패치 추가.
      컬러그레이드 온기↑(saturation 1.14, 태양색↑). 포탈에 파란 OmniLight 스필, 성배에 금빛 OmniLight 맥동. **일반 적 렌더를
      픽셀 시트 우선으로 복원**(코드가 재활용 Boogeyman glb로 드리프트해 있었음 — 목업의 균일 픽셀아트와 충돌 → `_build_sprite` 우선,
      진행 x부호로 `flip_h`. 강한 적=Boogeyman glb 유지). GUI/HUD·규칙·레인·충돌 불변. 상세: `260702-mokup1-visual-density/plan.md`.
  - 포탈(골, **2026-07-02 풀 복셀 재작성**): 빌보드(portal.png) 제거. 복셀 석재 3단 단상(전방 에이프런=계단) + 좌우 계단식 석탑(안 5·밖 3단) + 상인방을 균일 블록으로 조립(톤 3종+이끼, `_stone_tone`=`_hash2` 결정론, MultiMesh 배칭). 코어는 `shaders/portal.gdshader`(GLES3-safe 극좌표 나선 소용돌이 EMISSION, 로드 실패 시 발광 프리미티브 폴백) + 회전 발광 링 + OmniLight 스필 + 상승 motes.
  - 성배마차 비주얼 우선순위(`Grail._build_visual`): **① 절차 생성 glb 카트 → ② 빌보드 스프라이트(cart.png) → ③ 프리미티브 조립**. 어느 경로든 bob·바퀴 굴림·성배 맥동·무적 깜빡임은 `_process`가 공통 처리.
    - **2026-07-07 성배마차 glb화**: 빌보드/프리미티브였던 마차를 절차 생성 `glbs/cart.glb`로 교체(1순위). `tools/build_cart_glb.gd`(SceneTree)가 프리미티브 파츠(나무 판자 몸체+개구부 프레임 기둥+크림 천막 5세그먼트 캐노피+살 달린 바퀴 4+발광 금색 성배)를 조립해 `GLTFDocument`로 익스포트(익스포트에는 `mesh.material` 사용 — `material_override`는 glTF에 안 실림). 정면 -Z(shipped glb 규약), `Grail`이 pivot을 `PI` 회전해 **열린 뒷면(성배)이 카메라를 향하게**(목업 `cart.png` 구도). native 높이 1.59는 `CharacterMesh.NATIVE_HEIGHT`에 등록, `build(target_height=1.7)`로 스폰. 캐노피는 캡 off + `CULL_DISABLED`(양면)라 개구부가 실제로 뚫려 어두운 내부+성배가 보인다. 바퀴 4개는 `WheelFL/FR/BL/BR` Node3D를 `find_children("Wheel*")`로 수집해 굴림(pivot PI 회전으로 롤 축이 반전 → `_wheel_spin_sign=-1`). 성배는 `GrailCup` 메시의 mesh 머티리얼을 복제해 `material_override`로 되걸어 맥동. `CharacterMesh.warm`에 예열 경로 추가. glb 없으면 ②→③ 폴백(cart.png·프리미티브 보존).
  - 성배마차 프리미티브 폴백(③): 판자 짐칸(바닥+측면+앞뒤보드) + 화물 상자 + 천막(후프 살 3) + 바퀴 4(타이어+허브+살, 굴림) + 받침 위 발광 금색 성배(맥동) + 위아래 bob.
  - 주인공 비주얼 우선순위(`Player._build_visual`): **① 절차 복셀 hero_voxel.glb → ② Healer 01.glb → ③ 흰머리 기사 4방향 빌보드(gen/hero/) → ④ 활성 영웅 glb/Test Ch**. 회전·hop 아크·스쿼시는 어느 경로든 pivot(`_model`)에 공통.
    - **2026-07-20 복셀 주인공 glb화(캐릭터 패리티 P1, `260720-character-parity/plan.md`)**: 주인공을 절차 생성
      복셀 치비 검사 `glbs/hero_voxel.glb`로 교체(신규 1순위). `tools/build_hero_glb.gd`(SceneTree)가 2등신
      복셀 바디(금발 뱅/뒷머리 풀 패널로 전·후 실루엣 분리, 남색 눈+글린트·볼터치, 크림 튜닉+빨간
      태버드·폴드론, 오른손(+X) 검)를 **단일 ArrayMesh**(외부 면만, 2,572 tris, glb 264KB, 드로콜 1)로 조립해
      GLTF export — 색·emission은 slime 선례의 **페이스당 1텍셀 아틀라스 베이크**(정점색만 실으면 임포터가
      albedo 플래그를 안 켜 흰색 — `hero-voxel-glb-textured` 게이트) + 역광 보정 페이스 셰이딩/8-이웃 AO/웜
      리프트(눈·입 0, 글린트 glow 임계 초과). native 1.15 실측 등록, `build(target 1.4)`(goblin 1.15 < 주인공 <
      강한 적 1.6). 정적 메시라 이동 클립 없음 — hop 아크+착지 스쿼시가 모션 담당(goblin/slime 선례), Healer
      Run/Idle 배선은 폴백 브랜치에 보존. 그림자=블롭. 검증: 셀프테스트 5종 + `screenshot_hero.gd` 4방향
      캡처(L/R 정방향, 검 손 기하 교차 확인)·통나무 탑승 깊이.
    - **2026-07-07 주인공 Healer glb화(주인공 변경)**: 빌보드였던 주인공을 `glbs/Healer 01.glb`(전용 리그·156 애니 클립)로 교체(1순위). native 높이 48.43(Idle 정착 실측, Warrior/Wizard 48.2와 같은 리그)을 `CharacterMesh.NATIVE_HEIGHT`에 등록, `build(target_height=1.5)`로 스폰. 정면 -Z 규약이라 rest yaw 0=정면(카메라), 4방향은 `_face_direction`의 `atan2(dx,dz)+PI` yaw로 pivot 회전(빌보드처럼 텍스처 스왑 아님). **이동 애니**: hop 시작 시 `Run01`(폴백 `Walk01`) 루프 재생, 마지막 hop 후 `MOVE_REVERT_SEC(0.16s)` 지나면 `Idle`로 크로스페이드 복귀 — 이동 클립 배선은 `_move_names`가 채워진 Healer 브랜치 한정(빌보드/구 Warrior 폴백은 no-op이라 엉뚱한 첫 클립 재생 안 함). 흰머리 recolor는 구 Warrior 폴백 전용이라 Healer엔 미적용(금발+크림 로브 본래 룩 유지). `CharacterMesh.warm`에 예열 경로 추가(`Player.HEALER_GLB`). 소스 glb 156MB지만 임포트본은 ~10MB(scn 3.6MB+압축 텍스처)라 APK 영향 경미. 검증: `tools/screenshot_hero.gd`가 Main에서 `try_hop`을 4방향 구동해 회전·Run 포즈·hop 아크·Idle 복귀를 캡처(passive 샷으론 안 보이는 부분).
  - 포탈(골): 석재 단상+계단 + 블록 4단 기둥 + 상인방 + 발광 코어/회전 링 + 상승 푸른 입자 + 양옆 바위 장식.
    **호위 동행 NPC(소환식, 2026-06-29 변경)**: 게임 시작 시 마차 주변엔 **아무도 없다**. 하단 HUD 영웅 카드(레온/루미엘/포포 — id 라비/소희/아론)를 탭하면 그 영웅 glb가 마차 옆 고정 슬롯(좌/우/뒤, `ESCORT_SLOTS`)에 소환되어 함께 전진한다(코스메틱, Idle/Walk 애니, 발밑 블롭 그림자). **소환 연출**: 0에서 솟는 스케일-인(TRANS_BACK 오버슈트) + 영웅색 발광 플래시 + 상승 반짝임 파티클 + `power_up` 사운드. 카드를 다시 탭하면 축소되며 거둔다(거둠 `swipe` 사운드 — 소환 `power_up`과 대칭, 탭 `button`과 중복 없음). `GameManager._toggle_escort`/`_summon_escort`/`_dismiss_escort`가 처리하고, `_escorts` dict로 추적해 HUD 카드 하이라이트(소환/호위 중)와 동기화한다. (이전: 비선택 영웅 2명 + Crow 자동 상시 동행 → 시작 시 비고 카드 소환식으로 교체.)
    **소환 골드 비용(2026-07-17)**: 카드마다 골드 비용이 있다 — 레온(id ravi) **3** / 루미엘(id sohee) **5** / 포포(id aron) **7** (`HeroRoster.DEFS`의 `cost`, `Hero.cost`로 복사). 소환은 런 코인(`_coins`) 잔액이 비용 이상일 때만 허용되고, 부족하면 거부하며 `lose`(경고) 사운드를 낸다. **소환이 성립하면(호위 스폰 확인 후) 런 코인에서 즉시(동기) 차감**하고 HUD 라벨을 갱신한다. **거둠은 환불 없음**(소환 골드는 소비, 예치가 아님). 전이 규칙은 순수 헬퍼 `GameManager.apply_summon_cost(coins, cost, summoning)`(셀프테스트 커버)이 정의하고, 실경로(`_toggle_escort`)도 라이브 e2e 셀프테스트가 거부(무차감)→소환(정확 차감)→거둠(무환불)을 커버한다. **카드 활성화(2026-07-17)**: `MERCENARY_CARDS_ENABLED=true`로 용병 카드 시스템 활성. 카드 해금(밝음·탭 가능)은 **표시 잔액(HUD 라벨)이 비용 이상**일 때다 — 코인 비행 FX 동안 논리 잔액이 라벨보다 잠시 앞설 수 있어, 잠금은 표시 잔액을 따르고(의도된 UX) GameManager의 논리 게이트가 백스톱이다. 구매로 잔액이 내려가면 미소환 카드는 자연히 다시 잠긴다. 소환 중 카드는 잔액과 무관하게 항상 탭 가능(거둠 허용). 미달 카드는 딤(`DISABLED_CARD_MODULATE`)+버튼 비활성이지만 카드 영역 입력은 소비한다(오탭이 보드 hop으로 새지 않음). 카드의 **비용 배지**(코인 아이콘+가격, 포트레이트 우하단 — Lv 배지·"출전중" 태그와 안 겹침)는 잠금 여부와 무관하게 항상 표시된다(잠긴 카드에선 딤 함께 적용).
  - 통나무: x축으로 눕힌 갈색 원기둥(+밝은 결 스트라이프), 강 레인을 따라 드리프트.
  - 용사: **흰머리 기사 4방향 빌보드 스프라이트**(레퍼런스 아트의 파란 망토·검 치비 기사) —
    `gen/hero/knight_{front,back,left,right}.png`를 `CharacterMesh.build_billboard(front, 1.6)`로
    카메라-페이싱 `Sprite3D` 생성. 이동 방향에 따라 텍스처 교체(위=back, 아래=front, 좌=left, 우=right);
    빌보드라 회전 대신 텍스처 스왑. 깡총 hop 아크+착지 스쿼시·익사 첨벙은 pivot에 그대로(접지 일정).
    **2026-06-27 hero 빌보드 패스**: `Game/build/` 레퍼런스 영상(KakaoTalk mp4)에서 정면/뒷면/좌측 프레임
    추출(ffmpeg) → higgsfield `remove_background`(투명 PNG) → 콘텐츠 트림 후 **공통 높이 440px 정규화**
    (네 텍스처가 같은 픽셀 높이라 스왑해도 월드 스케일·접지 일정), 우측=좌측 좌우반전.
    스프라이트가 없으면 **활성 영웅 glb**(라비=Warrior 01.glb, `CharacterMesh` 정규화 + 머리카락 흰색
    `recolor_parts`)로 폴백 — 헤드리스/누락 안전. 동행/적은 무관.
    **2026-06-28 L/R 버그 수정**: 좌우 이동 시 스프라이트가 **반대로** 보이던 버그를 수정 —
    추출 단계에서 `knight_left.png`/`knight_right.png` 라벨이 뒤바뀌어 저장돼 있었다(파일 내용이
    실제 향하는 방향과 반대). 두 PNG **콘텐츠를 스왑**해 교정(코드의 방향→키 매핑은 불변).
    캡처로 `move_left`가 좌향 스프라이트를 띄우는 것을 재확인.
    **발밑 그림자(2026-06-28 실루엣化)**: 빌보드는 실제 라이트 그림자를 안 드리우므로 바닥에 따로
    깐다. ① **실루엣 그림자** `CharacterMesh.make_sprite_shadow(tex, world_size, fit, hframes, vframes)` —
    캐릭터 텍스처를 바닥에 눕혀(−90° + 태양 yaw) 반투명 검정(`modulate a=0.55`)으로 투영해 **캐릭터
    실루엣 모양** 그대로의 그림자를 만든다. 태양 고도에 따라 길이(`len_factor`)가, 태양 방위에 따라
    방향이 정해진다. 라이트 그림자에 의존하지 않아 데스크톱/모바일/헤드리스 모두 동일하게 그려진다.
    주인공은 바라보는 방향(front/back/left/right)에 맞춰 그림자 텍스처도 함께 스왑한다. ② **블롭 그림자**
    `make_blob_shadow(radius)` — 실루엣 텍스처가 없는 glb(주인공 폴백)·프리미티브용 반투명 검은 원판
    (`a≈0.62`, unshaded·깊이 미기록). 둘 다 Player 루트의 자식이라 hop/스쿼시와 무관하게 바닥에 머문다.
    **모든 캐릭터에 적용**: 주인공(실루엣)·동행 glb(블롭)·일반몹 스프라이트(실루엣, 프레임 동기화)·
    Boogeyman/프리미티브 적(블롭)·성배마차(실루엣, bob과 독립). 가장자리 복셀 나무의 접지 그림자는
    `Board._flush_trees`의 MultiMesh 반투명 평면 디스크(`_shadow_mat`)가 별도 담당(2026-07-19 빌보드 대체).
  - 적(**2026-07-02 종 단위 선택으로 재편**): 일반 몬스터는 `Enemy.SPECIES`(goblin/slime/skeleton/bat)에서
    종을 랜덤으로 고른 뒤, **그 종의 glb가 `glbs/`에 있으면 3D**(이동 방향 회전 + 절차 bob), 없으면 그 종의
    픽셀 시트(빌보드 2x2 idle)로 렌더한다 — 현재 **goblin은 절차 복셀 `goblin.glb`**(`tools/build_goblin_glb.gd`가
    GLTF export로 생성, AI 생성물로 파일 교체 가능), **slime은 절차 복셀 `slime.glb`(주먹밥 슬라임, 2026-07-11)**,
    나머지 종은 시트라 다양성이 유지된다. **강한 적은
    `Boogeyman 01.glb`**(크고 느림, 3D 메시, 이동 방향 회전 + 기절 흔들림). 종 에셋이 전무하면 Boogeyman
    재활용/프리미티브 박스 폴백.
  - **2026-07-11 주먹밥 슬라임 glb화(SPECIES slime 슬롯)**: 컨셉아트(복셀 주먹밥 슬라임 — 왕눈이+글린트,
    볼터치, 벌린 입, 분홍 발)를 `tools/build_slime_glb.gd`가 절차 복셀 **단일 ArrayMesh**(외부 면만, ~4.6k tri,
    적 1마리=드로콜 1)로 조립해 `glbs/slime.glb`(+연어 토핑 변형 `slime_salmon.glb`, 미배선 스왑용)로
    익스포트 — SPECIES 배선이 자동으로 집어 코드 무수정(goblin 선례). **색은 페이스당 1텍셀 아틀라스
    텍스처로 베이크**: Godot glTF 임포터는 COLOR_0이 있어도 `vertex_color_use_as_albedo`를 켜지 않아
    정점색만 실으면 인게임에서 흰 슬라임이 나온다(실측 함정 — 셀프테스트 `slime-glb-textured`가 계약 게이트).
    native 높이 slime 0.72/salmon 1.04를 `CharacterMesh.NATIVE_HEIGHT`에 등록(target 0.9). 정적 메시라
    Enemy 절차 bob이 생동감 담당. **같은 날 룩 v2 베이크 패스**: 인게임 라이팅 실측(태양이 역광 —
    수직면은 차가운 fill/앰비언트만 받음) 기반으로 역광 보정 페이스 셰이딩(윗면 ×0.84, 수평 4방향
    동일 웜 리프트 — Enemy yaw 회전 때문에 방향별 차등 금지)+8-이웃 크리스 AO+부위별 emission 웜
    리프트 아틀라스(눈·입은 0으로 콘트라스트 보존, 글린트는 glow 임계 초과 스파클)를 아틀라스에
    베이크, 쌀 노이즈 정리+팔레트 웜 시프트, 입 스마일化+입술선, 눈 밖 웜 링, VOX 0.05→0.04.
    검증: 셀프테스트 + `tools/screenshot_slime.gd`(라이브 게임에 종 리롤
    주입 → 플레이 상태 캡처, xvfb/gl_compatibility 호환). 상세: `260711-onigiri-slime-glb/design.md`.

## 7. 실시간 루프

- `_Process`/`_PhysicsProcess`에서 매 프레임 갱신: 성배 연속 전진, 적 연속 이동, 충돌 판정, 카메라 추적.
- 입력 대기 없이 실시간 진행.

## 8. 구현 완료 / 범위 밖

**2026-06-27 메타·연출 패스로 완료된 항목** (기존 "범위 밖"에서 이동):
- **사운드** — `AudioManager` autoload + `Game/audio/`(BGM 2 + SFX 14). 전진/처치/피격/익사/클리어/실패/버튼에 훅. 타이틀·스테이지=로비 BGM, 인게임=게임플레이 BGM.
- **세이브/로드** — `SaveManager` autoload(`user://save.json`): BEST·누적코인·영웅레벨·활성영웅·해금스테이지·사운드설정.
- **영웅 카드 스왑/편집** — 카드 탭=활성 영웅 라이브 교체(Player 메시+동행 재구성). 편집=누적 코인으로 영웅 레벨업. (→ 2026-06-29 카드가 호위 소환 토글로 교체되며 폐기, 2026-07-09 잔존 배선 `hero_selected`/`_on_hero_selected`/`Player.rebuild_visual`까지 제거.)
- **다중 스테이지** — `StageState`(3스테이지, 난이도=스폰압박). StageSelect에서 클리어 시 다음 스테이지 해금.
- **성능** — Board 바닥 타일 570개를 머티리얼별 MultiMesh로 배칭(드로우콜 ~7), 덤불/바위도 MultiMesh.
- **타이틀/메뉴 연출** — `MenuUI` 공용 스타일(그라데이션 배경·라운드 패널·아웃라인). 게임명 **"길건너용사들"**(영문 **"Crossy Heroes"**) + 부제 **"메그러스스토리"**(영문 **"Magrous Story"** = Android 라벨)(2026-07-02 공식 확정 — 이전 표기 "길건너 용사들"/"GRAIL ESCORT"에서 교체. Nordic/Grail Escort는 내부 코드명), 사운드 토글.
- **익사/통나무 손맛** — 첨벙 물 파티클 + 사운드, 통나무 bob, 레인당 통나무 4개 균등 분포.
- **death FX** — 발광 폭발 플래시 + 발광 파편 버스트(외부 에셋 무의존, voxel 톤 유지).
- **Android export** — 헤드리스 `--export-debug "Android"` → `Game/build/nordic.apk` 정상 생성(exit 0). 경고: 프로젝트 아이콘 미설정(비치명적).
- **주인공 기사 빌보드(2026-06-27)** — `Game/build/` 레퍼런스 영상에서 흰머리 기사를 추출·배경제거·정규화해
  `gen/hero/knight_{front,back,left,right}.png` 4방향 빌보드로 Player에 적용(이동 방향 텍스처 스왑). `LogicTests`에 `knight-sprites-load` 추가.
- **`mokup1.png` 비주얼 고퀄리티 패스(2026-06-28, Godot 엔진 전용)** — 외부 생성 없이 Godot 노드/셰이더/리소스만으로:
  흐르는 강 셰이더(`shaders/water.gdshader`), 잔디·흙길 타일 박스 입체화(솟음/함몰), 라이팅 강화(채도·블룸 + 채움광),
  발밑 블롭 그림자, 이동 가이드 reticle(`MoveGuide.gd`), 숲·꽃 밀도 상향. **L/R 스프라이트 반전 버그 수정**
  (`knight_left/right.png` 콘텐츠 스왑). `LogicTests`에 `water-shader-loads`·`moveguide-builds` 추가(당시 33개 → 현재 43/43 PASS).
  계획서: `260628-mokup1-visual-upgrade/plan.md`.
- **날씨 톤 완화 + 실루엣 그림자(2026-06-28)** — 과하게 쨍한 라이팅을 자연스러운 오후 햇살로 낮추고
  (채도·노출·블룸·앰비언트↓, 태양광 1.0, SSAO 접지 음영 추가), **모든 캐릭터에 그림자 부여**:
  빌보드(주인공·일반몹·마차·나무)는 `make_sprite_shadow`로 텍스처 알파를 바닥에 투영한 **실루엣 그림자**,
  glb/프리미티브(동행·Boogeyman·폴백)는 `make_blob_shadow`. 실루엣 그림자는 라이트 그림자 비의존이라
  모바일/헤드리스에서도 보인다. 헤드리스 31/31 PASS·`Main` exit 0 유지.
- **BGM 제거 + 앱 이름 + FPS 끊김 완화(2026-06-28)** — ① `AudioManager.play_bgm()`을 no-op으로 만들어
  배경음 끔(SFX는 유지). ② Android 앱 라벨을 **"Magrous Story"**로(`export_presets.cfg` `package/name`;
  unique_name=`org.godotengine.nordic` 유지). ③ **프레임 페이싱**(`WindowFit._ready`에서 headless 제외
  전 플랫폼 `Engine.max_fps=60`+vsync — headless는 `max_fps`가 더미 서버의 메인 루프도 throttle하므로
  제외해 `--quit-after N` CLI 검증이 느려지지 않게 한다) + **렌더러 인지 후처리 게이팅**: `RenderingServer.get_current_rendering_method()`로
  `forward_plus`에서만 태양 그림자·SSAO를 켜고, 폰(`gl_compatibility`)에선 끈다(거긴 directional 그림자가
  애초에 안 그려져 순수 낭비 — 실루엣 그림자가 접지 담당, 시각 손실 없음). + **FX 리소스 캐싱**:
  처치 폭발·익사 첨벙 이펙트의 Mesh/Material을 `_build_fx_resources()`에서 1회 생성·재사용(전투 중 할당·셰이더 스파이크 제거).

**여전히 범위 밖 / 남은 과제:**
- 에셋 주의: `Game/scripts/glbs/`의 `*_N.png`(개당 ~100~200B, 약 1042개 — 260704에 미사용 Crow/Healer 01 glb를 사이드카째 제거)는 **glTF가 추출한 머티리얼 팔레트 텍스처**로,
  임포트된 GLB 메시의 `StandardMaterial3D.albedo_texture`가 `res://scripts/glbs/<name>_N.png`로 **실제 참조**한다(복셀 파츠별 색).
  → **삭제 금지**(지우면 머티리얼 색이 깨짐). LFS는 `.glb` 원본만, 작은 PNG는 일반 추적.
- 성배마차/포탈/통나무는 아직 프리미티브 placeholder — 실제 lowpoly/스프라이트 에셋 교체는 후속(에셋 생성 파이프라인 필요).
- glb 캐릭터 LOD/메시 병합(동시 표시가 많을 때). 호위 동행 소환/해제는 `GameManager._toggle_escort`/`_summon_escort`/`_dismiss_escort`로 처리(카드 탭 토글).
- 프로젝트 아이콘, 사운드 볼륨 슬라이더 UI, 영웅 능력차(현재 레벨은 숫자만, 스탯 미연동).

## 9. 검증 환경 (참고)

- 엔진 **Godot 4.7** (`4.7.stable.mono`). GDScript 프로젝트라 **.NET / DOTNET_ROOT 불필요**(mono 빌드라도 C# 없이 구동).
- 헤드리스 셀프테스트 `Tests.tscn` **전체 PASS 게이트**(260709 기준 87/87, GridUtil + LaneConfig(강 우회 ground_step +
  **파괴 다리** 5종) + Log/강 + 물 익사→직전 땅 넉백 + **hop 체이닝/swimming 잠금** + 적·기사 스프라이트 +
  **goblin-glb-builds** + **slime-glb-loads/slime-glb-textured**(주먹밥 슬라임 glb 로드·색 아틀라스 계약, 260711) + 물/**포탈** 셰이더 로드 + MoveGuide 빌드 + 로스터 데이터 + 보드해시 결정성 + HUD 카드
  (+일시정지 탭 게이트) + escort 전투 + **넉백 물 가드/강한 적 폴백 비행 금지/프리즈 정리/치명타 콜백 순서** +
  gesture/spawn-fallback 등, `godot --headless --path Game res://Tests.tscn`).
  260710 물/전투 가드 재설계로 추가·조정: 공중 hop은 잠금만·드레인은 착지부터(`water-hop-chain-drowns` 재정의 +
  `water-hop-drains-from-touchdown`/`water-swim-latch-blocks-chain-hop`/`water-hop-log-touchdown-rides`),
  강제 진입 자력 탈출(`water-carrier-edge-*` 2종), 넉백 취소 점유 셀 스냅(`knockback-cancel-no-forward-teleport`),
  치명 후 루프 중단(`combat-stops-after-grail-death`), freeze 트윈 kill(`player-freeze-stops-run` 확장).
- 메인 게임 헤드리스 구동 정상 확인됨(`godot --headless --path Game res://Main.tscn --quit-after 400`, exit 0, 스크립트/파스 에러 0). Title/StageSelect도 에러 0.
- 신규 class_name(`MenuUI`/`MoveGuide`) 추가 시 글로벌 클래스 캐시가 비면 파스 에러가 날 수 있으니 단일 씬 헤드리스 실행 전에 `godot --headless --path Game --import`로 캐시를 갱신한다.
- 비주얼/손맛(레인·강·포탈·마차·HUD·사운드)은 에디터 F5로 확인.

## 10. 플랫폼 / 배포 (260710)

- **UI 폰트는 Pretendard 번들** (`assets/fonts/Pretendard-Regular.otf`, OFL,
  `project.godot`의 `gui/theme/custom_font`). 웹 빌드는 시스템 폰트 폴백이 없어 번들
  없이는 한글이 전부 □로 깨진다(Android는 시스템 Noto 폴백이라 그동안 안 드러났음).
  전 플랫폼 동일 서체가 되므로 UI 서체 기준은 Pretendard.
- **Web export는 `extensions_support=true` 필수** — false면 Spine GDExtension 때문에
  브라우저 부팅 자체가 실패한다(dlink 레이아웃: `index.wasm` 스텁 + `index.side.wasm`).
  nothreads 구성이라 COOP/COEP 헤더 없이 iOS Safari에서 동작.
- **웹은 스레드 예열 금지(2026-07-10)** — 단일 스레드 wasm(nothreads)에선 백그라운드
  스레드 로드가 스톨/행을 유발할 수 있어 `GameManager._warm_character_meshes`가
  `OS.has_feature("web")`이면 예열을 건너뛰고, `CharacterMesh._resolve_scene`도 웹에선
  IN_PROGRESS 스레드 요청에 블로킹 `load_threaded_get`을 걸지 않고 동기 `load()`로
  폴백한다(완료된 요청만 수령).
- **웹버전 배포**: https://magrous-story.netlify.app — `bash tools/deploy-web.sh`로
  export+배포 원커맨드. 상세는 `Game/docs/features/260710-web-deploy/plan.md`.
