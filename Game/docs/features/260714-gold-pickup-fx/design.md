# 적 처치 골드 획득 연출 (코인 플라이 + 콤보 차임)

2026-07-14. 캐시워크 앱의 코인 획득처럼 "띠링" 만족감을 주는 처치 보상 연출.
적을 처치하면 처치 지점(화면좌표)에서 작은 코인들이 팝 → 우상단 코인 pill로
베지어 아크를 그리며 날아가 꽂히고, **첫 코인이 pill에 닿는 순간** 라벨이 오르며
차임이 울린다. 연속 처치는 차임 피치가 반음씩 상승(콤보).

## 핵심 설계 결정

- **논리 지급은 동기, 연출만 비동기.** `_coins += 1`과 `SaveManager.add_coins(1)`은
  처치 즉시(동기) 수행한다. 치명타(성배 자폭) 경로는 kill 콜백 → `take_damage` →
  `died` → `_finalize_run`(commit)이 **같은 프레임에 동기로** 내달리므로, 마지막
  코인이 커밋에 포함되려면 지급이 늦어져선 안 된다(`combat-lethal-hit-order`
  셀프테스트가 이 순서를 고정). 지연되는 것은 **HUD 라벨 갱신뿐**이다.
- **unproject는 처치 순간 1회.** 카메라(ORTHOGONAL, CameraDirector가 매 프레임
  이동+셰이크)를 계속 추적하면 코인이 흔들린다. 처치 순간
  `_camera.unproject_position(pos + UP*0.5)`로 화면좌표를 뽑고 이후엔 2D 트윈만.
- **pill 중심 좌표도 스폰 시 1회 캡처.** 비행이 1초 미만이라 세이프 마진이
  중간에 바뀔 일이 없다 — 도착마다 rect를 다시 읽지 않는다.
- **트윈은 코인 노드에 바인딩.** HUD가 헐리면(씬 전환 등) 코인과 함께 트윈
  체인이 죽는다. 콜백은 전부 `is_instance_valid` 가드. 도착 콜백의 라벨 갱신은
  `_coins`를 캡처가 아니라 **라이브로 읽어** 재시작을 넘긴 스테일 버스트가
  0으로 리셋된 새 런의 라벨을 오염시키지 않는다.
- **안전망 2중.** `_finalize_run()`과 `_restart()`가 `_hud.set_coins(_coins)`를
  강제 동기화 — 런 종료 시 비행 중 코인이 있어도 결과 패널과 라벨이 항상 일치.

## 연출 시퀀스

```
enemy killed (4경로 전부: 플레이어 접촉 / 성배 자폭 / 트레일 DoT / 호위)
  └─ GameManager._on_enemy_killed(pos)                 GameManager.gd:513
       ├─ _spawn_death_fx(pos), 카메라 셰이크           (기존 유지)
       └─ _award_coin(pos)                              GameManager.gd:470
            ├─ [동기] _coins += 1, SaveManager.add_coins(1)
            ├─ [동기] 콤보 판정: 직전 처치와 2.0s 이내면 _coin_combo+1, 아니면 0
            │         콤보 3+ → punch_zoom(0.45) 아주 약하게
            ├─ [동기] from = camera.unproject(pos+UP*0.5)   ← 1회만
            ├─ Hud.show_coin_float_text(from)  "+1" 골드 텍스트 90px 상승 0.6s 페이드
            └─ Hud.play_coin_burst(from, count, on_first_arrival)
                 count = 4 + combo (최대 7)
                 코인 i마다 (트윈은 코인 노드 바인딩):
                   1) 팝: 랜덤 방향 40~90px 바깥으로 0.14s QUAD-out
                      + 스케일 0→1 BACK-out + 살짝 회전
                   2) 스태거: 0.02 + i*0.045s 대기
                   3) 비행: 콰드라틱 베지어(중점을 좌우 교대로 22% 밀어 아크)
                      0.4s QUAD ease-in, 스케일 1.0→0.7, pill 중심으로
                   4) 도착: queue_free + coin_tick(작게 -6dB, 피치 변주)
                      ├─ 첫 코인 → on_first_arrival 1회 호출
                      │    └─ GameManager 콜백: set_coins(_coins) 라벨 갱신
                      │       + punch_coin_pill() 풀 펀치(1.22x BACK + 라벨 골드 플래시)
                      │       + coin_chime 재생 (pitch = combo_pitch(combo))
                      └─ 이후 코인 → 마이크로 펀치(0.45 강도)
```

콤보 차임 피치(순수 정적 헬퍼, 단위 테스트): `GameManager.combo_pitch(combo)`
= `2^(min(combo·1반음, 7반음)/12)` → 콤보 0=1.0, +7반음(≈1.5x)에서 캡.

## 튜너블 (GameConfig.gd:71-93, COIN_FX_*)

| 상수 | 값 | 의미 |
|---|---|---|
| `COIN_FX_BURST_BASE` | 4 | 콤보 0의 비주얼 코인 개수 |
| `COIN_FX_BURST_MAX` | 7 | 콤보 상승 시 코인 개수 캡 |
| `COIN_FX_POP_RADIUS_MIN/MAX` | 40/90 | 팝 반경(px, 디자인 캔버스) |
| `COIN_FX_POP_TIME` | 0.14 | 팝 시간(s) |
| `COIN_FX_STAGGER` | 0.045 | 코인별 비행 시작 간격(s) |
| `COIN_FX_FLY_TIME` | 0.4 | pill까지 비행 시간(s) |
| `COIN_FX_ARC_FRAC` | 0.22 | 베지어 제어점 측면 오프셋(거리 비율) |
| `COIN_FX_COMBO_WINDOW` | 2.0 | 콤보 유지 창(s) |
| `COIN_FX_PITCH_STEP` | 1.0 | 콤보당 차임 피치 상승(반음) |
| `COIN_FX_PITCH_CAP` | 7.0 | 차임 피치 캡(반음, ≈1.5x) |
| `COIN_FX_COMBO_ZOOM_MIN` | 3 | punch_zoom이 걸리는 최소 콤보 |
| `COIN_FX_COMBO_ZOOM` | 0.45 | punch_zoom 강도(소환 펀치 1.2보다 훨씬 약함) |
| `COIN_FX_FLOAT_RISE/TIME` | 90/0.6 | "+1" 텍스트 상승량(px)/수명(s) |
| `COIN_FX_TICK_DB` | -6.0 | 도착 틱 볼륨 오프셋(dB) |

## 접합점 (file:line)

- `Game/scripts/GameManager.gd:456` `combo_pitch()` / `:462` `coin_burst_count()` —
  순수 정적 헬퍼(테스트 대상). `:470` `_award_coin(pos)` — 동기 지급 + 콤보 +
  unproject + 버스트 발사. `:513` `_on_enemy_killed`. `:678` `_finalize_run` 라벨
  안전망. `_restart`에서 콤보 리셋.
- `Game/scripts/Hud.gd:379` `play_coin_burst(from, count, on_first_arrival)` /
  `:442` `punch_coin_pill(strength)` / `:462` `show_coin_float_text(from, text)` /
  `:479` `coin_fx_node_count()`(셀프테스트용). `:55` `_fx_layer` — Hud 트리 마지막
  자식이라 pill 위에 그려진다. coin pill pivot을 중앙으로 설정(펀치가 중심에서 팝).
- `Game/scripts/AudioManager.gd:23-24` `"coin_chime"`/`"coin_tick"` 매핑,
  `:105` `sfx(event, pitch_var, pitch_base, volume_db_offset)` — 하위호환 확장.
  기존 `"coin"` 매핑은 폴백 경로(HUD/카메라 부재)용으로 유지.
- 에셋: `Game/audio/sfx_coin_chime.wav`(0.92s 2타 차임),
  `Game/audio/sfx_coin_arrive.wav`(60ms 틱). `--import` 완료(.import 생성됨).

## 테스트 (LogicTests.gd, 146 PASS)

- `coin-combo-pitch-base/monotone/cap` — combo_pitch 0=1.0, 단조 증가, 1.5x 캡.
- `coin-burst-count-ramp` — 4에서 시작, +1/콤보, 7 캡.
- `coin-burst-spawns-fx-nodes/autocleans/first-arrival-once` — 맨 Hud에서 버스트
  스폰(5코인+1텍스트) → 1.6s 후 자동 정리, 첫 도착 콜백 정확히 1회.
- `coin-label-deferred-until-arrival` — E2E 실게임에서 처치 직후 라벨 불변(논리
  `_coins`만 +1), 도착 후 라벨 일치. `coin-label-finalize-syncs` — 비행 중
  finalize가 라벨을 강제 동기화. (테스트 코인·신기록은 저장 원복.)
- 기존 전부 유지, 특히 `combat-lethal-hit-order`(치명타 동기 지급).

## 트레이드오프 / 남긴 것

- 게임오버 순간 비행 중이던 코인은 결과 오버레이 **위에** 그려진다(_fx_layer가
  최상단). 1초 미만이라 수용 — 거슬리면 _fx_layer를 결과 오버레이 앞에 두면 됨.
- 도착 콜백의 chime은 게임오버 뒤 늦게 울릴 수 있다(치명타 처치 등). 라벨은
  finalize 안전망으로 일치 보장; 소리 1회는 보상감 유지 차원에서 허용.
- 코인 pill이 펀치 트윈 중일 때 rect 캡처가 미세하게 커질 수 있으나(스케일 포함)
  체감 불가 수준.
