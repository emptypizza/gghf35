# Nordic — 성배 호위 / Grail Escort

🌏 **한국어** · [English ↓](#nordic--grail-escort)

> **Godot 4.7 (GDScript, 3D)**로 제작된 실시간 그리드 **호위** 게임입니다.
> 검을 휘두르는 전사가 자동으로 전진하는 성배 수레를 호위하며 레인 기반 보드를 가로지릅니다.
> 강을 피하고, 통나무를 타고, 짐승과 몸으로 부딪치며 빛나는 포털에 도달하세요.
> 안드로이드 버전은 **"Magrous Story"**라는 이름으로 출시됩니다.

![게임 내 목업](mokup1.png)

---

## 이 게임은 무엇인가요?

Nordic은 오리지널 *Galapagos: Escort Mission*(`game00nordic`)의 호위 핵심 루프를
재구현한 게임입니다. C#으로 작성되었던 코드를 **GDScript**로 재구축하고,
Crossy-Road 스타일의 레인 크롤러로 재구성했습니다. 성배는 더 이상 당신을 기다리지
않습니다 — 마치 수레처럼 스스로 앞으로 나아가며, 당신의 임무는 성배가 목표 지점에
도달할 때까지 살아남도록 지키는 것입니다.

- **엔진:** Godot 4.7, GDScript, 3D (직교 투영 탑다운 시점의 추적 카메라)
- **대상:** 모바일 세로형 `1080×1920` (데스크톱에서는 창 모드로도 실행)
- **상태:** 플레이 가능한 프로토타입 — 단일 스테이지, 실시간, 턴 대기 없음

## 게임플레이

- **성배 수레**가 보드 상단을 향해 일정한 속도로 자동 전진합니다.
- 당신은 **전사**가 되어 4방향으로 한 칸씩 점프하며, 짐승이 수레에 닿기 전에 막아냅니다.
- **클리어:** 수레가 마지막 줄의 빛나는 **포털**에 도달합니다.
- **게임 오버:** 성배의 HP가 0이 됩니다.
- **점수** = 전진한 행 수 · **최고 기록** = 세션 최고 점수 · **코인** = 처치한 적 수

### 보드와 레인

보드는 **19 × 30** 타일이며, 결정론적인 **레인 밴드**로 배치됩니다(랜덤 없음 →
헤드리스 테스트와 리플레이가 안정적으로 유지됩니다):

| 레인 | 동작 |
|---|---|
| **풀밭** | 안전 지대. 시작 구역과 포털 주변은 항상 풀밭입니다. |
| **강** | 치명적인 물. 중앙의 **통나무 다리**로 건너거나 떠다니는 **통나무**에 올라타세요(Frogger 스타일). 다리 밖 물에 빠지면 → **익사**, HP 손실 없이 가장 가까운 안전한 행으로 튕겨 돌아옵니다. |
| **길** | 가라앉은 흙길 — 시각적 레인 다양성을 위한 장식. |

통나무는 레인별 속도로 좌우로 흘러갑니다. 타고 건너되, 하나라도 당신을 가장자리
밖으로 실어 나르게 두지 마세요.

### 전투

- **적 ↔ 성배:** 접촉 시 성배가 1의 피해를 입습니다(1초간 무적 + 깜빡임). 공격한 적은
  파괴됩니다. 성배가 무적인 동안에는 공격이 무시되고 적이 대신 뒤로 밀려납니다.
- **적 ↔ 전사:** 기절하지 않은 적에게 몸으로 부딪히면 1의 피해를 입힙니다. 양쪽 모두
  **대칭으로 1칸 넉백**되며, 적은 약 0.5초간 추가로 기절합니다.
- 적은 엄격한 격자 위에서 추격합니다(팩맨 유령 스타일) — **계속 미끄러지듯 이동하고,
  직각으로만 꺾으며, 절대 대각선으로 가지 않습니다.** 잡몹은 HP 1이고, 강한 적일수록
  더 크고 느리며 2~3대를 맞아야 쓰러집니다.

### 영웅

선택 가능한 세 영웅 — **랍비(전사) / 소희(치유사) / 아론(마법사)** — 을 HUD 카드에서
실시간으로 교체할 수 있습니다. 활성 영웅과 레벨은 세션 간에 유지됩니다.

## 조작법

| 플랫폼 | 입력 |
|---|---|
| **데스크톱** | WASD / 방향키 — 한 번 누를 때마다 한 칸 점프(길게 누르면 반복). |
| **모바일** | HUD에서 스와이프 / 드래그 — 짧은 드래그 = 탭 = 앞으로 이동, 긴 드래그 = 해당 방향으로 이동. |

> 추적 카메라가 `+z` 방향을 바라보므로, 월드 축 방향과 무관하게 화면 좌/우가 자연스럽게
> 느껴지도록 매핑되어 있습니다(A/◀ = 화면 왼쪽).

## 화면 흐름

`타이틀` → `스테이지 선택` → `플레이` → 결과 패널(`도착!` / `임무 실패`)에서 **다시 시도**(같은
판 재시작) 또는 **스테이지 선택**. 메뉴는 `_ready()`에서 코드로 생성하며 — 씬은 UI 자식을
저장하지 않습니다.

## 프로젝트 구조

```
.
├── CLAUDE.md                  # 기여자/에이전트 지침
├── README.md                  # 현재 위치
└── Game/                      # ← Godot 프로젝트 루트 (이 폴더를 여세요)
    ├── project.godot          # 메인 씬: res://Title.tscn
    ├── Title.tscn / StageSelect.tscn / Main.tscn / Tests.tscn
    ├── audio/                 # 효과음 + (음소거된) BGM WAV
    ├── docs/features/         # 디자인·계획 문서 (단일 진실 소스)
    └── scripts/
        ├── GameManager.gd     # 게임 상태, 스폰, 물 판정, 점수/HP
        ├── GridUtil.gd · LaneConfig.gd · Board.gd   # 그리드, 레인, 타일, 소품
        ├── Player.gd · Enemy.gd · Grail.gd · Log.gd # 액터
        ├── CharacterMesh.gd · MoveGuide.gd          # 비주얼 & 지면 그림자
        ├── Hud.gd · MenuUI.gd · HeroRoster.gd       # UI
        ├── Save/StageState/Audio/WindowFit (자동 로드)
        ├── shaders/water.gdshader                   # 흐르는 강 공간 셰이더
        └── LogicTests.gd                            # 헤드리스 자체 테스트
```

**자동 로드(순서 중요):** `SaveManager` → `StageState` → `AudioManager` → `WindowFit`.

## 시작하기

### 요구 사항

- **Godot 4.7**(stable) — GDScript 전용, 실행·테스트에 .NET/Mono 불필요.
- **Git LFS** — `Game/scripts/` 아래의 `.glb` 복셀 메시와 `.png` 스프라이트는 LFS로
  추적됩니다. 에셋이 제대로 받아지도록 클론 전에 `git lfs install`을 실행하세요.

### 에디터에서 실행

1. Godot 4.7을 열고 (저장소 루트가 아니라) **`Game/`** 폴더를 임포트합니다.
2. **Play**를 누릅니다 — 메인 씬은 `res://Title.tscn`입니다.

### 테스트 스위트 실행 (헤드리스)

```bash
godot --headless --path Game res://Tests.tscn
```

`[selftest] ALL PASS`로 끝나는 **33/33 PASS**가 나오면 정상입니다. 이 스위트는 그리드
계산, 레인/강/통나무 로직, 스프라이트 로딩, 물 셰이더, 이동 가이드, 영웅 로스터, 보드
결정성, HUD 카드를 검증합니다.

### 안드로이드 빌드

`export_presets.cfg`의 안드로이드 프리셋(앱 라벨 **"Magrous Story"**, 패키지
`org.godotengine.nordic`)으로 내보냅니다. 서명된 APK는 `Game/build/nordic.apk`에
생성됩니다. 빌드 산출물(`/Game/android/`, `/Game/build/`, `*.apk`)은 git에서 무시됩니다.

## 렌더링 노트

- **라이팅:** 절차적 한낮 하늘 + 따뜻한 태양 + Filmic 톤매핑. 그늘진 면이 검게 뭉개지지
  않도록 차가운 보조광을 더해 자연스러운 오후 톤으로 조정했습니다(2026-06-28 이후 패스).
- **그림자:** 태양 그림자 + SSAO는 **forward+** 렌더러에서만 켜집니다. 폰
  (`gl_compatibility`)에서는 방향성 그림자가 어차피 그려지지 않으므로, 모든 액터에
  **실루엣 / 블롭 지면 그림자**를 수동으로 그립니다 — 데스크톱·모바일·헤드리스에서
  동일하게 렌더링됩니다.
- **프레임 페이싱:** 전 플랫폼에서 `Engine.max_fps = 60` + vsync. 전투 FX 메시/머티리얼은
  한 번만 만들어 재사용하여 전투 중 할당 스파이크를 피합니다.

## 문서 & 디자인

기획·디자인 문서는 개인 vault가 아니라 **저장소 안**에 둡니다:
`Game/docs/features/YYMMDD-title/`. **단일 진실 소스**는
[`Game/docs/features/260614-grail-escort-prototype/design.md`](Game/docs/features/260614-grail-escort-prototype/design.md)
이며 — 작업을 시작하기 전에 읽고, 동작이나 구조가 바뀌면 같은 작업에서 동기화하세요.

## 기여

여러 명이 함께 작업하는 공용 저장소입니다. 디자인·계획·코드를 모두 저장소 안에
자체 완결적으로 두어 협업자가 전부 볼 수 있게 하세요.

- 외부 공개 텍스트(README, CLAUDE, 커밋, PR, 코드 주석): **영어**.
- 기획·디자인 문서는 팀에 맞춰 **한국어** 가능.

## 크레딧

호위 핵심 루프는 *Galapagos: Escort Mission*(`game00nordic`)에서 가져와
Godot/GDScript로 재구축하고 Crossy-Road 스타일 레인 연출을 입혔습니다.

---

# Nordic — Grail Escort

🌏 [한국어 ↑](#nordic--성배-호위--grail-escort) · **English**

> A real-time grid **escort** game built in **Godot 4.7 (GDScript, 3D)**.
> A sword-wielding warrior guards an auto-advancing sacred grail-cart across a
> lane-based board — dodge rivers, ride logs, body-check beasts, and reach the
> glowing portal. Ships to Android as **"Magrous Story."**

![In-game mockup](mokup1.png)

---

## What is this

Nordic reimplements the escort core loop of the original *Galapagos: Escort Mission*
(`game00nordic`) — but rebuilt from C# into **GDScript** and reframed as a
Crossy-Road-style lane crawler. The grail no longer waits for you: it rolls
forward on its own like a cart, and your job is to keep it alive long enough to
reach the goal.

- **Engine:** Godot 4.7, GDScript, 3D (orthographic top-down-ish chase camera)
- **Target:** mobile portrait `1080×1920` (also runs windowed on desktop)
- **Status:** playable prototype — single stage, real-time, no turn waiting

## Gameplay

- A **grail-cart** auto-advances at a steady pace toward the top of the board.
- You play the **warrior**, hopping one tile at a time in 4 directions to
  intercept beasts before they reach the cart.
- **Clear:** the cart reaches the glowing **portal** on the final row.
- **Game over:** the grail's HP hits 0.
- **Score** = rows advanced · **Best** = session high · **Coins** = enemies slain.

### Board & lanes

The board is **19 × 30** tiles, laid out in deterministic **lane bands** (no RNG,
so headless tests and replays stay stable):

| Lane | Behaviour |
|---|---|
| **Grass** | Safe ground. Start zone and the area around the portal are always grass. |
| **River** | Deadly water. Cross on the central **log bridge**, or hop onto a drifting **log** (Frogger-style). Step into open water off the bridge → **drown**, splash back to the nearest safe row (no HP loss). |
| **Path** | Sunken dirt road — cosmetic lane variety. |

Logs drift left/right at per-lane speeds; ride them across, but don't let one
carry you off the edge.

### Combat

- **Enemy ↔ grail:** on contact the grail takes 1 damage (1s invulnerability +
  blink); the attacker is destroyed. While the grail is invulnerable, hits are
  ignored and the enemy is knocked back instead.
- **Enemy ↔ warrior:** body-checking a non-stunned enemy deals 1 damage. Both
  sides take a **symmetric 1-tile knockback**; the enemy is also stunned ~0.5s.
- Enemies chase on a strict grid (Pac-Man-ghost style) — **continuous slide,
  right-angle turns only, never diagonal.** Mobs have 1 HP; stronger foes are
  bigger, slower, and take 2–3 hits.

### Heroes

Three selectable heroes — **Rabbi (Warrior) / Sohee (Healer) / Aaron (Wizard)** —
swappable live from the HUD cards. Active hero and levels persist across sessions.

## Controls

| Platform | Input |
|---|---|
| **Desktop** | WASD / arrow keys — each press = one tile hop (hold to repeat). |
| **Mobile** | Swipe / drag on the HUD — short drag = tap = move forward, longer drag = move in that direction. |

> The chase camera looks toward `+z`, so screen-left/right are mapped to feel
> natural (A/◀ = screen left) regardless of world-axis orientation.

## Screen flow

`Title` → `Stage Select` → `Play` → result panel (`ARRIVED!` / `MISSION FAILED`)
with **Retry** (same run) or **Stage Select**. Menus are built in code at
`_ready()` — scenes don't store UI children.

## Project layout

```
.
├── CLAUDE.md                  # contributor/agent instructions
├── README.md                  # you are here
└── Game/                      # ← the Godot project root (open this folder)
    ├── project.godot          # main scene: res://Title.tscn
    ├── Title.tscn / StageSelect.tscn / Main.tscn / Tests.tscn
    ├── audio/                 # SFX + (muted) BGM WAVs
    ├── docs/features/         # design & plan docs (single source of truth)
    └── scripts/
        ├── GameManager.gd     # game state, spawning, water checks, score/HP
        ├── GridUtil.gd · LaneConfig.gd · Board.gd   # grid, lanes, tiles, props
        ├── Player.gd · Enemy.gd · Grail.gd · Log.gd # actors
        ├── CharacterMesh.gd · MoveGuide.gd          # visuals & ground shadows
        ├── Hud.gd · MenuUI.gd · HeroRoster.gd       # UI
        ├── Save/StageState/Audio/WindowFit (autoloads)
        ├── shaders/water.gdshader                   # flowing-river spatial shader
        └── LogicTests.gd                            # headless self-tests
```

**Autoloads (order matters):** `SaveManager` → `StageState` → `AudioManager` → `WindowFit`.

## Getting started

### Requirements

- **Godot 4.7** (stable) — GDScript only, no .NET/Mono needed to run or test.
- **Git LFS** — `.glb` voxel meshes and `.png` sprites under `Game/scripts/` are
  tracked via LFS. Run `git lfs install` before cloning so assets fetch correctly.

### Run in the editor

1. Open Godot 4.7 and import the **`Game/`** folder (not the repo root).
2. Press **Play** — the main scene is `res://Title.tscn`.

### Run the test suite (headless)

```bash
godot --headless --path Game res://Tests.tscn
```

Expect **33/33 PASS** ending in `[selftest] ALL PASS`. The suite covers grid
math, lane/river/log logic, sprite loading, the water shader, the move guide,
hero roster, board determinism, and HUD cards.

### Android build

Export uses the Android preset in `export_presets.cfg` (app label
**"Magrous Story"**, package `org.godotengine.nordic`). The signed APK lands at
`Game/build/nordic.apk`. Build artifacts (`/Game/android/`, `/Game/build/`,
`*.apk`) are git-ignored.

## Rendering notes

- **Lighting:** procedural midday sky + warm sun + Filmic tonemap, tuned to a
  natural afternoon tone (post-2026-06-28 pass) with a cool fill light so shaded
  sides don't crush to black.
- **Shadows:** sun shadows + SSAO are gated to the **forward+** renderer. On
  phones (`gl_compatibility`) directional shadows aren't drawn anyway, so every
  actor also gets a **silhouette / blob ground shadow** drawn manually — these
  render identically on desktop, mobile, and headless.
- **Frame pacing:** `Engine.max_fps = 60` + vsync across platforms; battle FX
  meshes/materials are built once and reused to avoid mid-combat allocation spikes.

## Docs & design

Planning and design docs live **in the repo**, not in any personal vault:
`Game/docs/features/YYMMDD-title/`. The **single source of truth** is
[`Game/docs/features/260614-grail-escort-prototype/design.md`](Game/docs/features/260614-grail-escort-prototype/design.md) —
read it before starting work, and keep it in sync when behaviour or structure changes.

## Contributing

This is a shared, multi-contributor repo. Keep design, plans, and code
self-contained here so collaborators see everything in the repository.

- External-facing text (README, CLAUDE, commits, PRs, code comments): **English**.
- Planning/design docs may be in **Korean** to match the team.

## Credits

Escort core loop adapted from *Galapagos: Escort Mission* (`game00nordic`),
rebuilt in Godot/GDScript with a Crossy-Road-inspired lane presentation.
