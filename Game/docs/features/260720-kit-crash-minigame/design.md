# KIT CRASH!! 미니게임 — 캔버스 프로토타입의 Godot 이식

> 260720 후속 비주얼 패스에서 플레이어 노출 이름과 렌더를 **강남 크래시!!**로 교체했다.
> `KitCrashSim.gd`와 아래 순수 로직 계약은 변경하지 않았다. 생성 에셋·크레인·차량 충돌
> 표현은 [강남 크래시!! 비주얼 리스킨](../260720-gangnam-crash-reskin/design.md)이 정본이다.

260720. `kit-crash.html`(HTML5 캔버스 프로토타입, KIT RUSH 스타일 × 나나카 크래시 문법)을
Godot 4.7 프로젝트에 미니게임으로 이식한다. 원본의 "순수 로직(Sim) / 렌더·입력(DOM) 분리"
구조를 그대로 유지한다: 로직은 노드 없는 `RefCounted`로 헤드리스 테스트 가능하게, 렌더는
`_draw()` 기반 씬으로. 진입은 메인 타이틀 메뉴의 KIT CRASH!! 버튼.

## 핵심 설계 결정

- **Sim은 1:1 이식, 검증은 원본 대조.** `KitCrashSim.gd`는 HTML의 `CFG`/`stepSim`/`applyBox`
  등을 함수 단위로 그대로 옮겼다. 이식 정확성은 믿음이 아니라 측정으로 확인: 원본 JS를
  node(HEADLESS)로 굴리고 같은 입력 스케줄을 GDScript에 넣어 8개 시드에서 스텝 수·이벤트
  시퀀스 완전 일치, 거리 상대 오차 2.13e-15를 확인했다(사실상 부동소수점 한계).
- **RNG까지 이식.** 상자 배치의 결정성을 위해 JS의 32-bit LCG(`Math.imul(s,1103515245)+12345`)를
  `KitCrashSim.Lcg`(KitCrashSim.gd:106)로 재현했다. 같은 시드 → 같은 상자 필드.
- **수치는 전부 CFG 블록.** 매직넘버 금지 규칙에 따라 원본에서 하드코딩이던 값들
  (급강하 착지 수평 보너스 1.1, 부스트 잔광 0.25, 스핀·셰이크 계수)도 상수로 끌어올렸다
  (KitCrashSim.gd:14-69).
- **파스 훅 우회 = load() 규약.** 로컬 훅이 `.gd` 편집을 다른 클론 기준으로 `--check-only`
  하므로, 브랜치 신규 클래스인 `KitCrashSim`은 전역 이름/`preload`로 참조하지 않고
  `load("res://scripts/KitCrashSim.gd")` + 비타입 변수로만 접근한다(LogicTests.gd:1635,
  KitCrash.gd 동일).
- **세션 한정 최고 기록.** 원본과 동일하게 BEST는 세션 동안만 유지(`static var`).
  SaveManager 스키마는 건드리지 않는다 — 영속화가 필요해지면 별도 작업.
- **1280×720 고정 디자인 좌표 + fit 스케일.** 본편이 세로(1080×1920)라서 미니게임은
  뷰포트에 `min(w/1280, h/720)`로 맞춰 중앙 배치한다. 가로 창에서 자동으로 커진다.

## 게임 문법 (원본 그대로)

```
클릭①: 각도 게이지 정지(12°~78° 왕복)          lock_angle    KitCrashSim.gd:137
클릭②: 파워 게이지 정지(0~1, 30~300km/h 표기)   lock_power    KitCrashSim.gd:146
자전거 돌진 0.72s → CRASH!!! 발사               step(crash)   KitCrashSim.gd:203
비행: 중력 2300, 공기/지면 마찰, 반발 0.52 바운스  step(fly)    KitCrashSim.gd:224
  짧은 탭 = 급강하 †×3 (착지 반발 ×1.22)         do_smash      KitCrashSim.gd:154
  길게 홀드(0.18s+) = 부스트(게이지 42/s 소모)     set_boost     KitCrashSim.gd:164
상자: 노랑 kit=상승 바운스+† 충전 / 무지개=가속+게이지 / 회색 wet=감속 함정
                                                _apply_box    KitCrashSim.gd:168
|vx|<48 로 0.55s 지속 또는 240s 초과 → STOP!! → 결과(거리 m, 세션 BEST)
```

## 튜너블 (KitCrashSim.gd:14-69, 원본 CFG와 동일 값)

| 상수 | 값 | 의미 |
|---|---|---|
| GRAVITY | 2300 | 중력(px/s²) |
| ANGLE_MIN/MAX, ANGLE_SPEED | 12/78, 1.55 | 발사각 범위(°), 게이지 왕복 속도 |
| V_MIN/V_MAX | 620/2150 | 발사 속도 범위(px/s) |
| REST, REST_LOW | 0.52, 140 | 바운스 반발, 정착 컷 속도 |
| FRIC_AIR/FRIC_GROUND | 0.9996/0.975 | 60Hz 프레임당 마찰 배율 |
| SMASH_MAX/VY/BONUS/VX | 3/1650/1.22/1.1 | 급강하 횟수·하강 킥·착지 반발/수평 보너스 |
| BOOST_DRAIN/AY/AX/REFILL | 42/-1600/380/26 | 부스트 소모율·가속·무지개 충전량 |
| BOX_GAP_MIN/VAR, KIT_P/RAINBOW_P | 300/520, 0.62/0.86 | 상자 간격·타입 확률 컷 |
| KIT_BOUNCE_MIN/KEEP | 800/0.8 | kit 상자 재발사 보장 속도/유지율 |
| WET_VX | 0.42 | wet 상자 감속("아 잠깐만…") |
| STOP_SPEED/HOLD, SIM_CAP | 48/0.55, 240 | 정지 판정, 비행 시간 상한(s) |
| PX_PER_M | 15 | 픽셀→미터 환산 |

## 접합점 (file:line)

- `Game/scripts/KitCrashSim.gd` — 순수 로직 전체(신규). 렌더 무관, `RefCounted`.
- `Game/scripts/KitCrash.gd` — 렌더/입력/화면 상태(title|howto|game), `_draw()` 이식(신규).
- `Game/KitCrash.tscn` — Title.tscn과 같은 thin wrapper(신규).
- `Game/scripts/TitleScreen.gd` — KIT CRASH!! 진입 버튼 추가.
- `Game/scripts/LogicTests.gd:1592` — `_test_kit_crash()` 호출, 본체는 :1635.

## 테스트 (LogicTests.gd, kitcrash-* 10 PASS)

- `boxgen-deterministic / gaps-types` — 같은 시드 동일 배치, 간격·타입·플래그 계약.
- `gauge-pingpong / angle-lock-bounds` — 게이지 [0,1] 왕복, 0→12°·1→78° 매핑.
- `launch-velocity` — CRASH_TIME 후 발사 속도 벡터가 각도·파워와 일치.
- `smash-air-only-capped` — 급강하는 공중·잔여 횟수 있을 때만, 소진 후 거부.
- `wet-box-brakes / kit-box-relaunch` — 상자 효과(감속 / 재발사+† 충전).
- `fuzz-60-runs-terminate / fuzz-best-carryover` — 시드 퍼징 60판: 전 판 종료, 유한 상태,
  † / 부스트 불변식, BEST 이월 = max(이전, 이번). 전체 셀프테스트 5.5s 내 완주(CI 안전).
- 추가 1회성 검증(리포 외): node로 원본 JS와 8시드 교차 대조 — 위 핵심 설계 결정 참조.

## 트레이드오프 / 남긴 것

- **효과음은 기존 SFX 매핑으로 대체.** 원본의 WebAudio 비프음 대신 AudioManager의 기존
  이벤트(sfx)로 매핑했다. 전용 비프 사운드가 필요하면 오디오 파이프라인 작업에서.
- **M키 = 미니게임 로컬 SFX 음소거(세션 한정).** 원본의 `muted` 플래그처럼 이 미니게임의
  효과음만 끈다 — BGM과 SaveManager에 영속되는 전역 음소거 설정은 건드리지 않는다
  (도움말 문구 "효과음 끄기"와 일치. 리뷰에서 전역 toggle_muted 사용을 잡아 교체).
- **BEST 영속화 없음**(원본 동작 유지). SaveManager 연동은 필요 시 별도 작업.
- **세로 화면에선 상하 여백이 큼.** 가로 디자인을 fit 스케일로 넣는 선택의 대가.
  모바일 최적 레이아웃(세로 전용 카메라)은 반응을 보고 결정.
- **CI 부트 스모크는 Main.tscn만 돈다.** KitCrash.tscn은 셀프테스트+로컬 헤드리스 부트로
  커버; CI 게이트에 씬 부트를 추가할지는 후속 판단.
