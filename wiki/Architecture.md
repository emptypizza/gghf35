# 시스템 아키텍처

> 28개 GDScript · 3,978줄 · 씬 4개. 씬은 최소 구조(루트+스크립트)이고 액터·UI는 코드로 동적 생성.

## 구조도

```mermaid
flowchart LR
    subgraph AUTOLOAD["Autoload (전역)"]
        SM["SaveManager<br/>user://save.json"]
        SS["StageState<br/>난이도 파라미터"]
        AM["AudioManager<br/>SFX 풀"]
        WF["WindowFit<br/>9:16 창"]
    end
    subgraph SCENES["씬 흐름"]
        TI["Title.tscn"] --> ST["StageSelect.tscn"] --> MA["Main.tscn"]
    end
    MA --> GM["GameManager (539줄)<br/>게임 루프·상태·스폰·FX"]
    GM --> BD["Board (716줄)<br/>타일 MultiMesh·숲·HQ마을·포탈"]
    GM --> GR["Grail — 성배마차<br/>자동 전진·HP·무적"]
    GM --> PL["Player — 용사<br/>grid hop·통나무 탑승"]
    GM --> EN["Enemy ×N<br/>직각 추적·3단 폴백 메시"]
    GM --> HUD["Hud (349줄)<br/>HP바·영웅 카드·제스처"]
    GM --> CR2["CameraRig<br/>직교 추적 카메라"]
    GM -.매 프레임.-> CB["CombatResolver<br/>용사↔적·적↔성배·호위↔적"]
    GM -.매 프레임.-> WR["WaterResolver<br/>통나무 탑승/익사"]
    GM -.스폰 틱.-> ES["EnemySpawner"]
    PL & GR & EN -.좌표 유틸.-> GU["GridUtil · LaneConfig · GameConfig"]
    style GM fill:#1565c0,color:#fff
    style AUTOLOAD fill:#263238,color:#fff
```

## 시그널 흐름 (주요)

```mermaid
sequenceDiagram
    participant Hud
    participant GM as GameManager
    participant Grail
    participant Player
    Hud->>GM: hero_summon_toggled(i) — 카드 탭
    GM->>Grail: 호위 glb attach/해제 (ESCORT_SLOTS)
    Hud->>Player: hop_requested(dir) — 스와이프/키
    Grail->>GM: reached_goal → Win (포탈 도달)
    Grail->>GM: died → Lose (HP 0)
    GM->>Hud: health_changed / score / coins 갱신
```

## 렌더링 폴백 전략

모든 액터는 에셋이 없어도 항상 그려진다: **glb → 픽셀 스프라이트 시트 → 프리미티브 박스** 3단 폴백
(`CharacterMesh` 로더 + 각 액터 `_build_visual`). 그림자는 라이트 비의존 — 빌보드=실루엣 투영,
glb=blob — 이라 모바일 `gl_compatibility`에서도 동일하게 보인다.

## 테스트 하네스

`Tests.tscn` → `LogicTests.gd`, 헤드리스 **45/45 PASS** (RNG 없는 결정론 검증):
`godot --headless --path Game res://Tests.tscn` → `[selftest] ALL PASS`, exit 0.
