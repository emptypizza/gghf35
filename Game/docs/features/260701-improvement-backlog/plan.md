---
tags: [Nordic, plan, backlog]
type: plan
created: 2026-07-01
---

# 개선 백로그 — 우선순위 Top 10 (2026-07-01)

「길건너용사들」(코드명 Nordic, Godot 4.7, GDScript) 코드베이스를 다관점 병렬 감사해 도출한
**근거 기반 개선 작업 우선순위 리스트**. 모든 항목은 `path:line` 코드 근거를 가지며,
항목별 적대적 검증(실재 여부·기존 해결 여부·impact/effort)을 거쳤다.

- 감사 파이프라인: 파인더 5종(코어루프 버그 / 구조 부채 / 테스트 공백 / design↔코드 드리프트·기능갭 / 모바일 perf·UX·콘텐츠)
  → 통합·중복제거 → 항목별 재검증 → 종합 랭킹.
- 원시 발견 27 → 후보 16 → 검증 통과 15 → **Top 10**.
- 랭킹 기준: **impact 대비 effort**(고임팩트·저노력 우선, 기반성 높은 항목은 고노력이라도 상위).
- 단일 진실 문서는 `260614-grail-escort-prototype/design.md`. 아래 4·5번은 그 문서를 코드와 동기화하는 작업이다.

> 검증 시 "호위 전투는 이미 구현됨(c23d5d9, CombatResolver.resolve_escorts + 테스트)"을
> 명시적으로 주입해, "호위가 전투를 해야 한다"류의 낡은-design 오탐을 배제했다. 그 결과
> 실재 항목은 **역방향 — design↔코드 드리프트**(4번)로 잡혔다.

---

## Top 10

### 1. 승/패 결과 패널(RETRY / STAGE SELECT) 구현 — 판이 막다른 길로 끝남
- **분류**: bug · **impact**: 高 · **effort**: 低
- **근거**: `Hud.gd:336-346` `show_result()`는 요약 문자열만 저장하고 `result_visible()`는 `return false` 하드코딩,
  `Hud.gd:7` 주석이 패널을 의도적 스텁으로 표기. 시그널 `retry_pressed`/`menu_pressed`는 선언(`Hud.gd:10-11`)·
  연결(`GameManager.gd:51-52`)만 되고 **한 번도 emit되지 않음**. `_setup_input`은 WASD/방향키만 등록(`GameManager.gd:298-302`)
  → 재시작 키도 없음. 백엔드 `_restart`는 완비(`GameManager.gd:511-539`). `design.md:147`이 이 패널을 약속.
- **왜**: 승/패 후 보드가 정지하는데 재시작/메뉴로 가는 버튼·키·시그널이 전무 → 플레이어가 하드락, 앱 강제종료뿐.
  사실상 1회성 빌드로 design과 모순. 백엔드와 시그널 연결이 이미 존재해 노력은 낮다.
- **첫 스텝**: `Hud.gd`에 중앙 Panel(제목/색은 `show_result` 인자, 요약 줄, `RETRY`/`STAGE SELECT` 버튼 2개 →
  각각 `retry_pressed`/`menu_pressed` emit)을 `process_mode = ALWAYS`로 빌드해 정지 중에도 클릭 가능하게 하고,
  `result_visible()`가 실제 가시성을 반환하게 한다. `LogicTests.gd:128-129`의 억제 단언을 갱신 후 `Tests.tscn` 재실행.

### 2. 패배 프레임 정리 마무리 — 패배 후에도 액터가 계속 동작하고 마차가 사라질 수 있음
- **분류**: bug · **impact**: 中 · **effort**: 低
- **근거**: `_process`의 종료-상태 가드가 함수 상단에만 있음(`GameManager.gd:314-315`). 프레임 도중 익사 사망이
  발생하면 `_enemy_spawner.tick`(`GameManager.gd:329-331`)이 얼지 않은 적을 추가하고, `CombatResolver.resolve/resolve_escorts`
  (`GameManager.gd:332-333`)가 이미 죽은 성배를 상대로 실행되어 코인/FX를 사후 지급. 별개로 `take_damage`가 `died` emit과
  같은 호출에서 `_invincible=1.0`을 설정(`Grail.gd:199-208`)해, `_freeze_actors`의 `set_process(false)`가 `_body.visible=false`
  깜빡임 중간에 마차를 얼릴 수 있음(`Grail.gd:186-190`).
- **왜**: 가시성과 무관한 실 버그(라운드 확정 후 코인/FX/액터 동작은 오류). 1번과 같은 패배 화면에서 함께 실행됨.
  가시 증상(떠도는 적, 사라진 마차)은 현재 `result_visible()`가 false라 가려주는 오버레이가 없어서 드러남 → 1번이
  불투명 배경을 깔면 대부분 감춰지므로 1번 바로 아래 순위.
- **첫 스텝**: `_freeze_actors`(`GameManager.gd:505`)에서 `set_process(false)` 전후로 마차를 강제 표시(`_body.visible=true`).
  `WaterResolver.update` 직후(`GameManager.gd:327` 이후)에 `if _state != State.PLAYING: return` 추가로 익사 낙수 차단.
  `CombatResolver.resolve/resolve_escorts`를 `grail.hp<=0`일 때 조기 반환(또는 332-333을 `_state`로 게이팅). `Tests.tscn` 재실행(43/43 기대).

### 3. 코어 전투 루프 + 두 패배 조건에 대한 테스트 추가
- **분류**: test · **impact**: 中 · **effort**: 低
- **근거**: `CombatResolver.resolve()`가 프레임 전투 루프(`GameManager.gd:332`) — 플레이어↔적 처치/넉백/역순 제거,
  적↔성배 `take_damage`(`CombatResolver.gd:5-35`). 패배 조건은 `Grail.take_damage`(`Grail.gd:199-208`, i-frame false 반환)와
  `drain`(`Grail.gd:211-218`), 물은 `WaterResolver.update`(`WaterResolver.gd:5-18`). LogicTests grep 결과 `resolve(`/`take_damage`/
  `.drain(`/`WaterResolver` 참조 0 — `resolve_escorts`만 커버됨(`LogicTests.gd:154-189`).
- **왜**: 가장 핵심 로직(주 전투 루프 + 양 패배 조건)이 무테스트인데 덜 핵심인 `resolve_escorts`는 테스트됨 —
  커버리지 비대칭. 처치/제거 순서, i-frame, 익사 분기 회귀가 조용히 배포될 위험. `LogicTests.gd:154-189`가 그대로 쓸 수 있는 헤드리스 템플릿이라 노력 낮음.
- **첫 스텝**: `LogicTests.gd` 에스코트 블록 뒤(~189줄)에 미러링 — 1HP 적을 `HIT_DISTANCE(0.6)` 안에 두고 카운팅 콜백으로
  `resolve()` 호출, 적 제거 + `enemy_killed` 1회 + 양쪽 넉백 단언. 2HP 생존 케이스, 성배 옆 적이 `grail_damaged`+`enemy_killed`
  발생, 연속 `take_damage`(두 번째 false), 누적 `drain>=max_hp`가 `died` 1회(hp 0 클램프), `WaterResolver` 통나무 탑승 vs
  `BOARD_EDGE_PAD` 밖 익사도 추가. `Tests.tscn` 실행.

### 4. design.md 동기화 — 호위가 이제 전투 데미지를 주고받음(문서는 아직 "코스메틱")
- **분류**: design-drift · **impact**: 中 · **effort**: 低
- **근거**: `design.md:40`("소환 호위는 여전히 코스메틱 동행…전투/방어는 하지 않고")·`design.md:193`("…코스메틱…")이
  호위를 장식으로 기술하고 §4 충돌/전투(`design.md:83-90`)는 호위 전투를 누락. 그러나 `CombatResolver.resolve_escorts`
  (`CombatResolver.gd:41-73`)는 HP 3, 닿은 적에 1 데미지(잡몹 처치), 3히트 후 호위 사망을 구현하고 라이브 배선됨
  (`GameManager.gd:87` ESCORT_HP, `:333`, `:411-424`). 테스트 `escort-dies-after-3-hits`/`escort-kills-weak-mob`가 커버.
- **왜**: 핵심 배포 기능에 대한 **명시적 모순**은 누락보다 나쁨 — 단일 진실 문서를 읽는 기여자가 호위를 장식으로 오해해
  설계 오류. docs 규칙(OVERRIDES)이 같은 작업 내 동기화를 강제. 문서 편집만이라 노력 낮음. (코스메틱 문구는 40/193줄이며,
  52줄은 소환만 기술하므로 대상 아님.)
- **첫 스텝**: `design.md` 40줄 코스메틱 문구와 193줄 "(코스메틱…)" 주석을 호위 전투(HP 3, 인접 적 1 데미지, 잡몹 처치,
  3히트 사망)로 수정하고, §4(83-90줄)에 호위↔적 항목 추가(`resolve_escorts`, ESCORT_HP/`_on_escort_hit` 참조). 5번과 동일 패스로 처리.

### 5. 메타 진행 정합 — 코인 소비처·영웅 레벨업·영웅 교체가 모두 UI로 도달 불가
- **분류**: design-drift · **impact**: 中 · **effort**: 低
- **근거**: `design.md:232`(§8 완료)는 "카드 탭=라이브 영웅 교체, 편집=코인 레벨업"을 주장하나, `design.md:41`은 편집
  오버레이를 범위 밖이라 하고 `Hud.gd:7`도 미구현 확인. `hero_selected` 선언/연결(`Hud.gd:12`, `GameManager.gd:53`)만 되고
  **emit 없음**(카드는 `hero_summon_toggled` emit, `Hud.gd:257`) → `_on_hero_selected`(`GameManager.gd:185`) 死코드.
  `SaveManager.set_hero_level`(`SaveManager.gd:88`)는 호출자 없음. 코인은 적립만(`SaveManager.gd:70`, `GameManager.gd:401`), 소비처 없음.
- **왜**: 문서 §8 "완료" 목록이 자기 41줄 및 코드와 모순 — 4번의 역방향(거긴 코드가 앞섬, 여긴 문서가 미구현을 완료로 주장).
  코인 소비처·영웅 교체가 불가능해 문서화된 메타 진행이 전부 접근 불가. 문서 정합은 저노력(기능 구현은 별도·고노력).
- **첫 스텝**: `design.md:232`의 라이브 영웅 교체·코인 레벨업을 "완료"에서 "범위 밖/남은 과제"로 이동(41줄·코드와 일치, 카드 탭은
  코스메틱 호위 소환만). 스캐폴딩만 존재하되 도달 불가(hero_selected 미emit, _on_hero_selected 死, set_hero_level 무호출, 코인 소비 경로 無)임을
  기록해 구현엔 편집 오버레이 UI + 코인 소비 경로가 필요함을 명시. 4번과 동일 패스.

### 6. 영웅 레벨을 스탯에 연동 — 현재 레벨업은 숫자만 바뀜
- **분류**: feature-gap · **impact**: 中 · **effort**: 中
- **근거**: 영웅 레벨은 영속(`SaveManager.gd:16,85-89`)·Lv 배지 렌더(`Hud.gd:222`)되나 어떤 게임플레이도 레벨을 읽지 않음 —
  호위 HP는 상수 `ESCORT_HP := 3`(`GameManager.gd:87`, `:113` 적용, 단 hero는 `:105`에서 이미 스코프 내), 성배 max_hp는 상수 5
  (`Grail.gd:9`), Player는 활성 영웅을 메시에만 사용(`Player.gd:67-68`). `design.md:266`이 "레벨은 숫자만, 스탯 미연동" 확인.
- **왜**: 핵심 성장 판타지 훅이자 로스터 차별화(낡은-design 아님, 정당한 남은 과제). 다만 임팩트가 동반 공백(레벨업 루프 부재 —
  set_hero_level 무호출로 레벨 영구 1)에 일부 묶여 있고 현재 영웅이 기계적으로 동일해 中/低 밴드 아래. 최소 배선은 한 줄 근처지만
  비-허울 버전은 영웅별 기본 스탯 + 코인 소비 경로 + 테스트 필요라 중노력.
- **첫 스텝**: `GameManager._summon_escort`의 상수 `ESCORT_HP`(113줄)를 이미 가져온 hero(105줄) 기반 HP로 교체,
  예: `pivot.set_meta('hp', ESCORT_HP + max(0, hero.level - 1))`. `HeroRoster.DEFS/Hero`에 영웅별 기본 스탯, `SaveManager.set_hero_level`
  호출하는 코인 소비 레벨업 진입점, 고레벨 호위가 더 버티는 LogicTests 케이스 추가, `design.md:266`을 같은 커밋에 갱신.

### 7. 3개 스테이지를 스폰 압박 이상으로 차별화 — 동일 보드 재사용
- **분류**: feature-gap · **impact**: 中 · **effort**: 中
- **근거**: STAGES 항목은 `spawn_interval/max_enemies/strong_chance/enemy_speed_mul`만 다름(`StageState.gd:9-31`).
  `GameManager._apply_stage_config`는 그 값을 스포너에만 전달(`GameManager.gd:194-196`). `LaneConfig` 레이아웃 함수는 정적·
  스테이지 인자 없이 모듈 상수 `RIVER_BANDS/PATH_BANDS`를 읽음(`LaneConfig.gd:10-11`), `Board.gd:144-146`도 스테이지 입력 없이
  타일 생성 → 3스테이지 모두 동일한 19×30 맵 렌더.
- **왜**: 리플레이성 공백: 전 콘텐츠 클리어가 한 보드를 밀도만 올려 3번 하는 것. 실 플레이어 가치(레인 레이아웃이 호위 라우팅을
  바꿈)지만 이미 플레이 가능한 프로토타입 위의 콘텐츠/폴리시라 中 임팩트. 레이아웃을 Board/Enemy/GameManager/LogicTests에
  스테이지별로 관통시키되 스테이지 0을 불변으로 유지(하드코딩 z=6/17/10의 43 자가테스트 그린 유지)해야 해 중노력.
- **첫 스텝**: 각 `StageState.STAGES` 항목에 레이아웃 서술자(river_bands / path_bands / bridge_half) 추가, 스테이지 0 = 현재 값 유지.
  `LaneConfig`가 활성 스테이지 레이아웃을 읽도록 리팩터(config 주입 또는 `StageState.config()` 해석)해 스테이지 1-2가 다른 레이아웃을
  받게 함. `godot --headless --path Game res://Tests.tscn`(ALL PASS) + 스테이지별 `Main.tscn` 실행 검증.

### 8. 영속 왕복 + 스테이지 난이도 계약 테스트 추가
- **분류**: test · **impact**: 中 · **effort**: 中
- **근거**: `SaveManager.report_score`는 엄격히 클수록만 BEST 갱신(`SaveManager.gd:59-65`), `mark_stage_cleared`는 단조 해금(`:96-101`),
  `_load`는 누락 키 + 중첩 audio/hero_levels dict만 병합(`:37-46`). `StageState.STAGES`는 spawn_interval 3.0→2.3→1.7, max_enemies 4→6→8,
  strong_chance .10→.18→.28 인코딩(`StageState.gd:9-31`), `select()` 클램프(`:38-39`), `EnemySpawner.configure`가 복사(`EnemySpawner.gd:10-14`).
  grep: `report_score`/`mark_stage_cleared`/`add_coins`/`StageState`/`configure`/`choose_spawn_cell` 모두 LogicTests 참조 0.
- **왜**: 자가테스트가 촘촘한 스위트에서 하중 로직이 무테스트: STAGES 상수 하나만 뒤집혀도 스테이지 3이 1보다 쉬워지고,
  `_load` 병합이나 `report_score`/`mark_stage_cleared` 단조성 회귀가 저장 진행을 조용히 손상. 현재 코드는 정상이라 회귀 가드(中 임팩트).
  영속 왕복이 스위트의 무-파일시스템 불변을 깨서(SAVE_PATH가 user://save.json 하드코딩) 스냅샷/복원 필요라 중노력.
- **첫 스텝**: 가장 싼 가드부터 — STAGES 단조성 단언(spawn_interval 엄격 감소, max_enemies + strong_chance 엄격 증가, ~3줄, 부작용 無).
  이어 무-I/O 테스트: `configure(StageState.config())` 4필드 배선, `select(99)`/`select(-1)` 클램프, `choose_spawn_cell` ~200회 반복이
  경계 내 + 맨해튼 `>=ENEMY_MIN_SPAWN_DISTANCE`. 왕복/`_load` 부분병합 테스트는 2단계로 미루고 user://save.json 스냅샷/복원으로 비파괴 유지.

### 9. HUD의 하드코딩된 'Lv 80' 라벨을 실제 값으로 교체(또는 제거)
- **분류**: ux · **impact**: 低 · **effort**: 低
- **근거**: `Hud.gd:77`이 `var lv := _label('Lv\n80', 30, ...)`를 로컬로 생성, 83줄에서 추가되고 보존 안 됨. Hud 멤버 필드
  (15-19줄)에 레벨 라벨 없고 set_level setter도 없어 변경 불가. '도터 본부' 타이틀(`Hud.gd:85`)·HP바 옆 상시 크롬으로 앉아
  어떤 데이터에도 매핑 안 됨(HQ/계정 레벨 시스템 부재).
- **왜**: 플레이어 대면 퀵윈: 항상 보이는 'Lv 80'이 아무것도 반영 못 하면 목업 잔재로 읽히고, 실 영웅 레벨 시스템도 무동작인
  게임에서 진행을 오도. §8 스탯 드리프트(카드 레벨)와 구별 — 이건 완전 하드코딩 상단바 크롬. 低 임팩트지만 노력 극소, 플레이어 가시라 순수 dev 항목 위.
- **첫 스텝**: 의도 결정. 가장 단순·정직: `Hud.gd` 77-83줄 삭제(가짜 'Lv 80' 제거). 값을 원하면 `lv`를 멤버 `_lv_label`로 승격,
  Hud에 `set_hq_level(n)` 추가, GameManager가 실값(활성 영웅 `SaveManager.get_hero_level` 또는 집계)을 HUD 초기화/갱신 시 공급.

### 10. 호위 HP 상수를 GameConfig로 승격 — 파일 간 매직넘버 드리프트 제거
- **분류**: structure · **impact**: 低 · **effort**: 低
- **근거**: 호위 기본 HP 3이 세 파일에 손주석으로만 묶인 채 중복: `GameManager.gd:87`(const ESCORT_HP, `:113` 적용),
  `CombatResolver.gd:69`(get_meta 폴백 `int(esc.get_meta('hp', 3)) - 1`), `LogicTests.gd:159/176`(`set_meta('hp', 3)`, 주석 "GameManager.ESCORT_HP와 동일 값").
  `GameConfig.gd`가 이미 CAMERA_*/HUD_*/ENEMY_* 상수를 중앙화.
- **왜**: 진짜 DRY 정리이자 Top10의 structure 대표(건강한 믹스용). 임팩트는 dev 전용/低(프로덕션은 항상 meta 설정 → 현 런타임 버그 없음,
  미래 소환 경로가 set_meta 누락 시에만 잠재 함정). 노력 低/기계적. 후보에 묶였던 HIT_DISTANCE 주장은 제외(단일 파일 const, 드리프트 아님).
- **첫 스텝**: `GameConfig.gd`에 `const ESCORT_HP := 3` 추가 후 `GameManager.gd:87/113`, `CombatResolver.gd:69` 폴백,
  `LogicTests.gd:159/176`에서 `GameConfig.ESCORT_HP` 참조. HIT_DISTANCE는 CombatResolver 로컬 const 유지.
  헤드리스 자가테스트(`godot --headless --path Game res://Tests.tscn`, ALL PASS) 재실행.

---

## Top 10에서 제외(cut) — 근거와 함께

- **design §1·§5의 낡은 "스테이지 1개" 문구 수정**(design-drift, 低/低): 진짜 드리프트지만 문서 3종 중 최저 임팩트 —
  §8과 코드가 이미 3스테이지를 명시하므로 위험은 §1 개요를 기준선으로 쓰는 경우에 한정. 4·5번이 docs 동기화 의무를 이미 충족.
  편할 때 동일 design.md 패스에 접기.
- **사운드 볼륨 슬라이더 UI**(feature-gap, 低/低): 전체 음소거 토글이 이미 핵심 필요를 커버하고 BGM 재생이 현재 no-op
  (`AudioManager.gd:78-81`)이라 SFX 슬라이더만 가청 — 캐주얼 모바일에 한계 가치.
- **539줄 GameManager 신-파일 분해**(structure, 低/中): dev 전용 유지보수성, 세 관심사(호위/FX/환경)가 이미 명명 잘 된 메서드로
  분리돼 파일 분할은 위험 저감 아닌 취향. 동작·테스트된 루프에 실 회귀 위험 있는 중노력. 단, 정직한 소득 하나(공유 FX `spawn_burst` 헬퍼, ~30-40줄)는 기회 있을 때 가능.
- **애니메이션 Portal / HeroCardBar 노드 추출**(structure, 低/中): dev 전용, 포탈은 design §8이 에셋 교체 예정으로 명시한
  플레이스홀더라 플레이스홀더 빌더 리팩터는 폐기 가능성. HeroCardBar 추출은 Hud 공개 API + `hero_summon_toggled` 재배선인데 게임플레이 이득 없음.
- **적 glb 인스턴스 풀링/병합**(perf, 低/中): 동시 상한 8, 스폰이 ~1.7s당 1로 스로틀(EnemySpawner 타이머 리셋)이라 버스트 아닌 꾸준한 소량.
  드로우콜/프레임 병목의 프로파일링 증거 없고 MultiMesh가 이 애니메이션 복셀 메시를 배칭 못 함. 시기상조 — 타깃 폰에서 먼저 측정.

---

## 추천 실행 순서(요약)

1. **1 + 2를 한 작업으로** (같은 패배 화면; 결과 패널 + 프레임 정리) — 코어 루프 완성, 최고 우선.
2. **3** (전투/패배 테스트) — 1·2 회귀 가드.
3. **4 + 5를 한 design.md 패스로** (+ 여유 시 cut의 §1·§5 문구) — docs 규칙상 코드 상태와 동기화.
4. 이후 콘텐츠·성장: **6**(레벨→스탯) → **7**(스테이지 레이아웃) → **8**(영속/난이도 테스트).
5. 퀵윈: **9**('Lv 80' 정리), **10**(ESCORT_HP → GameConfig).

> 감사 방법·규모: Opus 다관점 파인더 5 → 통합 → 항목별 재검증 15 → 랭킹. 총 23 서브에이전트, ~108만 토큰.
> 모든 근거는 재읽기로 확인된 `path:line`. 낡은-design 오탐(호위 전투)은 사전 주입으로 배제됨.
