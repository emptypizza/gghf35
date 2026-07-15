# 인게임 레벨 에디터 업데이트

2026-07-14. 기존 브라우저용 `tools/design-site/levels.html` 레벨 에디터를 유지하면서, 게임 안에서도 `levels.json` 난이도 데이터를 직접 편집·저장·플레이테스트할 수 있는 `LevelEditor.tscn`을 추가한다.

## 목표

- 타이틀/스테이지 선택 화면에서 바로 들어가는 **인게임 레벨 에디터** 제공.
- 현재 `StageState`가 읽는 레벨 목록을 편집하고, 저장 시 `user://levels_custom.json`에 보관.
- 저장하지 않아도 선택 레벨을 즉시 `Main.tscn`으로 플레이테스트.
- 스키마 오류/레벨 1 핀 계약 위반을 저장·플레이테스트 전에 차단.
- Undo/Redo와 보드 미리보기로 빠른 튜닝 루프 지원.

## 변경 파일

- `Game/LevelEditor.tscn`
- `Game/scripts/LevelEditor.gd`
- `Game/scripts/LevelBoardPreview.gd`
- `Game/scripts/StageState.gd`
- `Game/scripts/TitleScreen.gd`
- `Game/scripts/StageSelect.gd`
- `Game/scripts/LogicTests.gd`

## 기능 범위

### 편집 가능 필드

현재 레벨 스키마 6키를 그대로 편집한다.

```json
{
  "name": "평원의 길",
  "spawn_interval": 3.0,
  "max_enemies": 4,
  "strong_chance": 0.1,
  "enemy_speed_mul": 1.0,
  "broken_bridges": [17, 18]
}
```

### UI

- 좌측: 레벨 목록, 추가/복제/삭제/위아래 이동, Undo/Redo.
- 중앙: 이름, 스폰 간격, 동시 적 상한, 강적 비율, 적 속도 배수, 파괴 다리 체크.
- 우측/하단: 19×30 보드 미리보기. 강/길/잔디/다리/파괴 다리/출발/포탈을 즉시 갱신.
- 하단: 저장, 선택 레벨 테스트, JSON 복사, 기본값 복원, 스테이지 선택/타이틀 복귀.

### 저장/로드

- 기본 로드는 `res://levels/levels.json`.
- 플레이어 빌드에서는 `user://levels_custom.json`이 유효하면 우선 사용.
- 헤드리스 셀프테스트는 사용자 `user://` 상태에 오염되지 않도록 기본 `res://levels/levels.json`만 사용.
- 저장은 인게임 에디터에서 `StageState.replace_levels(levels, true)`로 수행.
- 플레이테스트는 `StageState.replace_levels(levels, false)`로 현재 세션에만 적용하고 `Main.tscn`으로 진입.

### 안전 게이트

- `StageState.validate_level` 계약과 동일한 레벨 스키마 검증.
- 레벨 1 핀 계약 유지: `spawn_interval=3.0`, `max_enemies=4`, `broken_bridges=[17,18]`.
- 레벨 1 삭제/이동 및 핵심 핀 필드 수정 차단.
- 인접 레벨 난이도 역전은 저장 차단이 아닌 경고로 표시.

## 검증

추가/변경된 셀프테스트:

- `levels-runtime-replace`
- `levels-runtime-rejects-invalid`
- `leveleditor-scene-builds`

실행 결과:

```txt
godot --headless --path Game res://Tests.tscn
[selftest] ALL PASS
```

추가 스모크:

```txt
godot --headless --path Game res://LevelEditor.tscn --quit-after 20
godot --headless --path Game res://Title.tscn --quit-after 20
godot --headless --path Game res://StageSelect.tscn --quit-after 20
godot --headless --path Game res://Main.tscn --quit-after 80
```

모두 exit 0.

## 후속 후보

- 인게임 에디터에서 파일 열기/붙여넣기까지 지원.
- 실제 게임 웹 export iframe/서브뷰 임베드형 미리보기.
- 레벨별 플레이테스트 결과(잔여 HP, 익사 횟수, 실패 위치)를 에디터에 기록.
- Phase 3 스키마(`cart_speed_mul`, `species_weights`, `climax`)가 도입되면 폼/검증/미리보기에 추가.
