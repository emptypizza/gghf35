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

<!-- anchor: level-editor-p1-fixes-260720 -->
## P1 결함 수정 (2026-07-20)

리뷰 트랜치 1에서 확정된 sev4 5건을 수정했다.

1. **기본값 복원의 조용한 파일 유실** — 복원 전 ConfirmationDialog 확인을 거치고, undo 엔트리에 `StageState.persist_snapshot()`(커스텀 활성 여부 + 레벨)을 실어 Undo가 `user://levels_custom.json` 재작성까지 실제로 복구한다. redo도 대칭(다시 삭제).
2. **미저장 종료 무경고 폐기** — `_is_dirty()`(정규화 JSON 비교: int/float 왕복·다리 정렬 흡수)로 더티면 스테이지 선택/타이틀/Android 뒤로가기(에디터 진입 중 `quit_on_go_back=false` + `NOTIFICATION_WM_GO_BACK_REQUEST` 라우팅) 모두 확인 다이얼로그를 거친다.
3. **슬라이더 드래그 undo 홍수** — `drag_started`/`drag_ended`로 제스처를 괄호치고 드래그 시작 스냅샷을 첫 변경 틱에서 1회만 push(제스처당 undo 1엔트리). 클릭 점프·키보드 스텝은 기존대로 즉시 push.
4. **플레이테스트 세션·세이브 누수** — `StageState.begin_editor_playtest()`가 레벨/선택/소스와 SaveManager 상태를 스냅샷하고, root에 Main/LevelEditor 외 씬이 진입하는 순간(그 씬 `_ready` 전, `node_added` 게이트) 자동 복원한다. 플레이 중 커밋된 코인/해금/BEST도 시작 시점으로 되돌린다. 에디터 초안은 `stash_editor_draft`/`take_editor_draft`로 왕복 보존. `is_editor_playtest()`는 GameManager/SaveManager 쪽 추가 가드용 공개 훅. 잔여 한계: 모바일 강제 킬처럼 종료 알림 없는 죽음 시점의 커밋은 복원 불가.
5. **영속 경로 헤드리스 가드** — 읽기 가드와 동일 기준(`_persist_allowed()`)을 쓰기/삭제에 적용: 헤드리스에선 `replace_levels(persist=true)`가 파일을 만들지 않고 커스텀 활성으로 표시하지 않으며(`runtime://headless-nopersist`), `clear_custom_levels()`는 파일을 지우지 않는다.

셀프테스트(`LogicTests.gd`의 `# --- level editor P1 (260720) ---` 블록): `leveleditor-headless-persist-guard`, `leveleditor-headless-clear-guard`, `leveleditor-undo-restores-persist-state`, `leveleditor-undo-entry-inverse`, `leveleditor-slider-undo-coalesce`, `leveleditor-playtest-sandbox-restores`, `leveleditor-draft-stash-roundtrip`, `leveleditor-dirty-canonical`.
<!-- /anchor: level-editor-p1-fixes-260720 -->
