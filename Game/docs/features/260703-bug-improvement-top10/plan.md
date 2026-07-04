---
tags: [Nordic, plan, backlog]
type: plan
created: 2026-07-03
---

# 버그·개선점 Top 10 (2026-07-03 갱신판)

「길건너용사들」(코드명 Nordic, Godot 4.7, GDScript) 코드베이스의 버그·개선점 우선순위 리스트.
2026-07-01자 백로그(`260701-improvement-backlog/plan.md`) 이후 변경분(StageState JSON 레벨 전환,
HUD 3카드 복원, ONIGIRL/spine 반입, 테스트 43→57)을 반영한 **갱신판**이다.

- 감사 파이프라인: Explore 3렌즈 병렬(코어 게임플레이 / UI·입력·씬 흐름·저장 / 성능·메모리·에셋·테스트)
  → 원시 발견 23건 → 기존 백로그와 중복 제거·직접 재검증 → Top 10 랭킹.
- 랭킹 기준: **impact 대비 effort** (고임팩트·저노력 우선).
- 모든 항목은 `path:line` 코드 근거 포함. 백로그 잔존 항목은 재검증 후 승계 표기.

---

## 진행 상태 (2026-07-03, 전 항목 처리 완료)

| # | 커밋 | 비고 |
|---|------|------|
| 1 | `4849a59` | 결과 오버레이(다시 하기/스테이지 선택) |
| 2 | `4849a59` | 프레임 상태 재검사 + 홉/소환 게이트 |
| 3 | `e616a6f` | 타입 안전 병합 + 원자 쓰기 + 라이프사이클 commit |
| 4 | `78a983b` | exclude_filter + shadow mesh off + .uid 커밋. 죽은 glb 3개(Crow×2·Healer 01, ~327MB)는 07-04 사용자 승인 후 사이드카 PNG·죽은 참조와 함께 삭제 완료 |
| 5 | `2ce3ba3` | CharacterMesh threaded warm+캐시 (콜드 330ms→웜 ~1ms) |
| 6 | `c3ba4fc` | 첫 터치 index 래치 |
| 7 | `0fbf84c` | 전투/성배/익사 테스트 7건 |
| 8 | `2ce3ba3` | MoveGuide 멤버 추적+해제 (재시작 4회 누수 0 검증) |
| 9 | `994e112` | 스턴 가드 + 물 스폰 리젝트(+테스트 2건) |
| 10 | `994e112` | Lv80 제거 + SOUND 라벨 |

셀프테스트 59→75. 상세는 아래 원문 참조.

## Top 10

### 1. 승/패 결과 패널 구현 — 게임오버가 막다른 길
- **분류**: bug · **impact**: 高 · **effort**: 低 · (백로그 #1 잔존, 재검증됨)
- **근거**: `Hud.gd:336-346` — `show_result()`는 요약 문자열만 저장, `result_visible()`은 `return false` 하드코딩.
  `retry_pressed`/`menu_pressed`(`Hud.gd:10-11`)는 `GameManager.gd:51-52`에서 연결만 되고 **emit 0회**.
- **증상**: 승/패 후 화면 정지, 재시작·메뉴 경로 전무 → 플레이어는 앱 강제종료뿐. 여전히 최우선.
- **수정**: `show_result`에 RETRY/STAGE SELECT 버튼 패널 빌드(`process_mode = ALWAYS`), 두 시그널 emit,
  `result_visible` 실가시성 반환. 백엔드 `_restart`·씬 전환 연결은 이미 완비.

### 2. 게임오버 프레임 누수 + 사후 입력 미차단
- **분류**: bug · **impact**: 高 · **effort**: 低 · (백로그 #2 후속, 범위 확대)
- **근거**: `GameManager.gd:318` 상태 가드가 `_process` 상단 1회뿐 — 프레임 중간 익사 패배
  (`:323`→`_drown_player :443`→`drain :447`) 후에도 스폰 tick(`:333`)·전투 resolve(`:336-337`)·코인 적립(`:401`)이
  같은 프레임에 실행. 그 프레임에 스폰된 적은 `_freeze_actors`(`:509-513`) 순회 **이후** 리스트에 추가되어
  영영 얼지 않음 → 게임오버 화면 위를 살아 돌아다님. 또한 `try_hop`(`Player.gd:114-116`)·
  `_toggle_escort`(`GameManager.gd:90-96`)에 `_state` 게이트 없음 → 죽은 뒤에도 홉/소환/SFX/FX 동작.
- **수정**: `WaterResolver.update` 직후 `if _state != State.PLAYING: return` 재검사,
  홉·소환 경로에 `_state == State.PLAYING` 게이트.

### 3. SaveManager 견고화 — 타입 오염 크래시 + 비원자적 쓰기
- **분류**: bug · **impact**: 高 · **effort**: 低~中
- **근거**: `SaveManager.gd:37-39` 탑레벨 blind copy(`for k in parsed.keys(): if _data.has(k): _data[k] = parsed[k]`)가
  중첩 dict 타입 가드(`:41-46`)보다 먼저 실행 — `"hero_levels": 5` 같은 유효 JSON·잘못된 타입이 들어오면
  dict가 스칼라로 덮여 이후 **매 실행 런타임 에러**. `save()`(`:48-53`)는 실경로 직접 truncate-write —
  원자적 쓰기(temp→rename) 없어 Android가 commit 중 앱을 킬하면 저장 전체 리셋.
  라이프사이클 저장 훅(`NOTIFICATION_APPLICATION_PAUSED`) 부재로 라운드 중 코인도 유실.
- **수정**: 값별 타입 검증 병합(디폴트 타입 불일치 시 폐기), `user://save.tmp` 쓰기 후 `DirAccess.rename`,
  autoload에서 백그라운드 진입 시 `SaveManager.commit()`.

### 4. APK 다이어트 — export가 프로젝트 전체를 패킹
- **분류**: improvement · **impact**: 高 · **effort**: 低
- **근거**: `export_presets.cfg:9,11` `export_filter="all_resources"` + `exclude_filter=""` —
  테스트 전용 spine 트리 `assets/onigirl/`(33MB/1325파일, 런타임 게임 코드 참조 0 — LogicTests만 사용)이 APK에 포함.
  미사용 glb 3개: `scripts/glbs/Crow.glb`(89MB)·`assets/Crow.glb`(89MB 중복)·`scripts/glbs/Healer 01.glb`(149MB) —
  `CharacterMesh.gd:26,29` NATIVE_HEIGHT dict에만 등장, 실제 load 경로 없음. 모든 `*.glb.import`에
  `create_shadow_meshes=true`·`generate_lods=true`(gl_compat 모바일은 미사용 — 블롭 섀도우로 대체 중).
  spine `.uid` 52개 git 미추적 → 클린 클론에서 `spine-onigirl-loads` 셀프테스트 깨질 위험.
- **수정**: `exclude_filter`에 onigirl 추가. **★주의: export_filter를 "scenes"로 바꾸지 말 것** —
  캐릭터 glb가 문자열 경로 `load()`라 의존성 스캐너가 추적 못 해 조용히 누락됨.
  죽은 glb 제거/제외, shadow mesh off, `.uid` 일괄 커밋. APK 수십 MB 감소 예상.

### 5. 소환/스폰 시 동기 load() 프레임 히치
- **분류**: perf · **impact**: 高 · **effort**: 中
- **근거**: `CharacterMesh.gd:50` `load(glb_path)` — 영웅 카드 첫 탭 순간 87-94MB glb를 메인 스레드에서
  동기 로드(`GameManager.gd:106`), 강적 첫 스폰도 동일(`Enemy.gd:131`, Boogeyman 24MB).
  Android 실기기에서 가시적 스톨.
- **수정**: 씬 로드 시 preload 또는 `ResourceLoader.load_threaded_request`로 사전 적재,
  런타임 소환·스폰은 이미 상주한 리소스의 `instantiate()`만 수행.

### 6. 멀티터치 인덱스 무시 — 두 손가락 접촉 시 오입력 홉
- **분류**: bug · **impact**: 中 · **effort**: 低
- **근거**: `HudGestureInput.gd:13-30` — `event.index` 미검사, 모든 손가락이 단일 `_swipe_active`/`_swipe_start` 공유.
  손가락 A press 후 손가락 B press가 시작점을 리셋 → A의 release가 B시작→A끝 델타로 해석되어 엉뚱한 방향 홉.
- **수정**: 첫 press의 `event.index` 래치, 해당 손가락 release까지 다른 index의 터치/드래그 무시.

### 7. 핵심 전투·익사 로직 테스트 공백
- **분류**: test · **impact**: 中 · **effort**: 低~中 · (백로그 #3 잔존, 재검증됨)
- **근거**: LogicTests(57개)에 `CombatResolver.resolve`(매 프레임 주 전투 루프) / `WaterResolver.update` 라이브 경로 /
  `Grail.take_damage` / `drain` 참조 0 — 덜 핵심인 `resolve_escorts`만 커버. resolve의 역순 순회는 현재 정상이나
  회귀 가드가 전무.
- **수정**: 가짜 적/통나무로 `resolve`·`update` 구동, 처치/제거 순서/i-frame/익사 콜백 단언.
  #1·#2 수정의 회귀 가드 겸용 — #1·#2와 같은 패스에서 처리 권장.

### 8. MoveGuide 재시작 누수
- **분류**: bug · **impact**: 中 · **effort**: 低
- **근거**: `GameManager.gd:70-71`에서 생성·add_child, `_restart`(`:515-540`)는 `_enemies`/`_grail`/`_player`만 해제 —
  재시도마다 스테일 MoveGuide(자식 레티클 4개 포함) 누적 + freed player를 `attach` 대상으로 유지.
- **수정**: 멤버 변수로 추적, `_restart`에서 `queue_free()` 후 재생성.

### 9. 전투·스폰 정합성 소소 수정 2건
- **분류**: bug · **impact**: 中低 · **effort**: 低
- **(a) 스턴 적의 성배 타격**: `CombatResolver.gd:27` — 플레이어 분기(`:14`)·호위 분기(`:54`)에 있는
  `e.stun <= 0.0` 가드가 성배 분기에만 누락. 넉백+스턴 직후의 적이 성배를 타격 가능. 한 줄 수정.
- **(b) 스폰 셀 물 레인 미필터**: `EnemySpawner.gd:36-58` — 성배 거리로만 셀 선택, `LaneConfig.lane_type` 미검사 →
  지상 적이 강 위에 스폰. `LaneConfig.gd:82`의 도하 금지 가드는 육지 출발일 때만 적용되어, 물에서 출발한 적은
  물을 걸어서 통과 — "지상 적은 강을 못 건넌다" 계약(`LaneConfig.gd:18,73`) 위반. 물 셀 리젝트(재추첨) 추가.

### 10. 플레이어 대면 크롬 정리
- **분류**: ux · **impact**: 低 · **effort**: 極低 · (백로그 #9 잔존 포함)
- **'Lv 80' 하드코딩**: `Hud.gd:77` — 어떤 데이터에도 매핑 안 되는 가짜 라벨이 상시 노출. 삭제 또는 실값 연동.
- **"BGM" 토글이 실제론 SFX 뮤트**: `AudioManager.gd:80-81` `play_bgm`이 hard no-op(음악 자체가 없음)인데
  토글 라벨은 "BGM ON/OFF"(`TitleScreen.gd:57-65`), `_muted`는 `sfx()`만 게이트(`:93-95`) —
  존재하지 않는 채널을 표기하고 다른 채널을 제어. "SOUND ON/OFF"로 라벨 수정(또는 BGM 실제 도입).

---

## 제외(cut) — 근거와 함께

- **영웅 교체 도달 불가**(`hero_selected` emit 0회, `_on_hero_selected` 死코드, `HeroRoster.gd:4` docstring 불일치):
  버그라기보다 카드 제스처 의미(탭=소환 vs 교체, 롱프레스 분리 등)의 **설계 결정 필요** — 별도 논의 후 착수.
- **일시정지 중 소환 desync**(Hud ALWAYS vs 소환 트윈 pause-bound, scale 0 유지): 발생 조건 좁고
  #2의 입력 게이트가 완화. 후순위.
- **넉백 폴리시 2건**(홉 중 position 트윈 중복 `Player.gd:198-215` vs `:128-134`, 넉백 기준이 현재 위치가 아닌
  목표 셀 `Enemy.gd:269-277`): 시각적 문제만, 로직은 `_move_token`으로 자기수정.
- **grail 접촉 시 적 HP 무관 일격 소멸**(`CombatResolver.gd:28-33`)·**호위 1프레임 다중 타격**(`:61-73`):
  의도로 보임 — 버그 단정 대신 디자인 확인 항목.
- **project.godot max_fps/vsync 미설정**: 배터리 최적화 여지 있으나 효과 측정 전 시기상조.

## 무혐의 확인(재발 방지용 기록)

- 프레임당 힙 할당 없음(`_process` 경로 전수 확인, `for i in range()`는 GDScript에서 무할당).
- 재시작 경로 상태 리셋 정상(`_escorts.clear()`, 타이머 자기리셋, Grail 시그널 재연결 — 이중 연결 없음).
- `Log.gd`는 통나무(river log) 클래스 — 로깅 시스템 아님, 파일 I/O는 부팅 로드·라운드 종료 commit뿐.
- 코드명 "Nordic" 플레이어 노출 없음 — Android 라벨은 `package/name="길건너용사들"` 정상.
- `CombatResolver.resolve` 역순 순회·제거 정상(mutation-during-iteration 아님).
- WIN 경로는 #2의 프레임 누수 없음(`reached_goal`이 Grail 자체 `_process`에서 재게이트).

## 추천 실행 순서

1. **#1 + #2를 한 작업으로** (같은 게임오버 화면) — 코어 루프 완성, 최고 우선.
2. **#7** (전투/익사 테스트) — #1·#2의 회귀 가드.
3. **#3** (SaveManager) — 실사용자 진행 데이터 보호.
4. **#4** (APK 다이어트) — 다음 빌드부터 체감.
5. **#5** (로드 히치) → **#6·#8·#9·#10** 퀵윈 일괄.

> 감사 방법·규모: Explore 3렌즈 병렬(각 8-9건) + 메인 스레드 직접 재검증(백로그 잔존 4건 확인).
> 원시 23건 → 중복 제거·랭킹 → Top 10 + cut 5건 + 무혐의 6건.
