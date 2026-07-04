# 게임 설계 요약

> 상세 규범: [`design.md`](../Game/docs/features/260614-grail-escort-prototype/design.md) (단일 진실)

## 코어 루프

성배마차는 멈추지 않는다 — 용사가 따라가며 몸으로 지킨다.

```mermaid
flowchart TD
    T["🏰 Title<br/>길건너용사들"] --> S["🗺️ Stage Select<br/>10스테이지 — levels.json (난이도=스폰 압박)"]
    S --> P["▶️ Playing (실시간, 입력 대기 없음)"]
    P --> G["🛒 성배마차: +z 자동 전진 (≈0.667 u/s)"]
    P --> H["⚔️ 용사: 4방향 1타일 hop<br/>(WASD/방향키/스와이프)"]
    P --> E["👹 적: 격자 직각 추적<br/>지상=다리 우회 · 박쥐=물 위 직진"]
    G --> W{"판정 (매 프레임)"}
    H --> W
    E --> W
    W -->|"적↔용사: 적 HP−1<br/>상호 1칸 넉백+기절"| P
    W -->|"적↔성배: HP−1 (1초 무적)"| L{"성배 HP 0?"}
    W -->|"용사 익사: HP 드레인<br/>+직전 땅으로 첨벙 넉백"| L
    L -->|Yes| LOSE["❌ MISSION FAILED"]
    W -->|"성배가 끝 행 도달"| WIN["✨ ARRIVED! (포탈)"]
    WIN --> S
    LOSE --> S
    style WIN fill:#2e7d32,color:#fff
    style LOSE fill:#b71c1c,color:#fff
    style G fill:#8d6e63,color:#fff
    style H fill:#1565c0,color:#fff
    style E fill:#6a1b9a,color:#fff
```

## 보드 · 레인 구조 (19×30, 결정론 배치)

```mermaid
flowchart TD
    Z29["z 29..27 — 🌿 잔디 안전지대 + ✨ 포탈(골) + 🏘️ HQ 마을 (대장간·집·상점)"]
    Z24["z 24 — 🛤️ 흙길 밴드"]
    Z18["z 18..17 — 🌊 강 밴드 (통나무 드리프트, 중앙 ±1칸 다리)"]
    Z12["z 12 — 🛤️ 흙길 밴드"]
    Z7["z 7..6 — 🌊 강 밴드 (통나무 드리프트, 중앙 ±1칸 다리)"]
    Z2["z 2..0 — 🌿 잔디 안전지대 (성배·용사 시작: z=0)"]
    Z2 -->|"마차 전진 방향 ↑"| Z7 --> Z12 --> Z18 --> Z24 --> Z29
    style Z29 fill:#33691e,color:#fff
    style Z24 fill:#6d4c41,color:#fff
    style Z18 fill:#1565c0,color:#fff
    style Z12 fill:#6d4c41,color:#fff
    style Z7 fill:#1565c0,color:#fff
    style Z2 fill:#33691e,color:#fff
```

- **강**: 다리(중앙 ±1칸)로 안전 횡단, 또는 떠다니는 통나무 탑승(Frogger). 다리 밖 물 = **익사**(HP 점진 드레인 + 직전 땅으로 넉백). 성배마차는 물 면역.
- **적**: 잡몹 HP 1(고블린/슬라임/스켈레톤/박쥐 픽셀 시트), 강한 적 HP 2–3(Boogeyman glb). 지상 적은 강을 다리로 우회, 박쥐만 비행.
- **호위 소환**: 하단 영웅 카드(라비/소희/아론) 탭 → 마차 옆 슬롯에 소환. **호위 전투**: HP 3, 닿은 적에 1뎀(잡몹 처치), 3히트 후 전사.
- **스코어** = 전진 행 수, **BEST** 영속, **코인** = 처치 누적 (SaveManager, `user://save.json`).
