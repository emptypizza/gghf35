# 레벨 디자인 툴 — JSON 레벨 + HTML 에디터/제너레이터

2026-07-02. 스테이지(레벨) 데이터를 코드 상수에서 **JSON 단일 진실**로 옮기고,
기획 사이트(tools/design-site) 기반의 **HTML 레벨 에디터 + 레벨 제너레이터**로
편집·생성할 수 있게 한다. 가상 레벨 2~10을 채워 총 10레벨을 제공한다.

## 1. 목표

- 레벨(몹 스폰 난이도 + 파괴 다리)을 **`Game/levels/levels.json`** 한 파일로 정의한다.
  게임(StageState)과 에디터(levels.html)가 같은 파일을 읽는다.
- 브라우저만으로 레벨을 **편집**(폼/슬라이더)하고 **생성**(난이도 곡선 제너레이터)한다.
- 결과 JSON을 다운로드/복사해 `Game/levels/levels.json`에 덮어쓰면 게임에 반영된다.
- 보드 레이아웃(LaneConfig 레인 밴드)은 기존 결정론을 유지 — 레벨이 바꾸는 것은
  스폰 파라미터와 `broken_bridges`뿐(기존 StageState 계약 그대로).

## 2. JSON 스키마 (`Game/levels/levels.json`)

```json
{
  "version": 1,
  "levels": [
    {
      "name": "평원의 길",        // 스테이지 선택 카드에 표시
      "spawn_interval": 3.0,      // 적 스폰 간격(초) — 작을수록 어려움
      "max_enemies": 4,           // 동시 적 수 상한
      "strong_chance": 0.10,      // 강적(Boogeyman) 비율 0~1
      "enemy_speed_mul": 1.0,     // 적 이동 속도 배수
      "broken_bridges": [17, 18]  // 다리가 파괴된 강 행. 유효값 ⊆ {6,7,17,18}
    }
  ]
}
```

- 필드는 기존 `StageState.STAGES` dict와 1:1 — `EnemySpawner.configure()`와
  `GameManager._apply_stage_config()`(→ `LaneConfig.broken_bridge_rows`)가 그대로 소비한다.
- `broken_bridges` 유효값은 강 행(`LaneConfig.RIVER_BANDS` = 6,7,17,18)의 부분집합.
  JSON 숫자는 float로 파싱되므로 StageState가 **int로 정규화**한다(`has(cz)` 판정 안정).
- 레벨 순서 = 배열 순서 = 해금 순서(SaveManager.unlocked_stage 인덱스와 호환).
  **기존 레벨 1~3의 이름·수치는 보존**해 세이브 호환을 유지한다.

## 3. 게임 연동 (StageState)

- autoload `StageState`가 `_ready()`에서 `res://levels/levels.json`을 로드·검증한다.
  - 성공: 이후 `count()/config()/stage_name()`이 JSON 레벨을 반환.
  - 실패(파일 없음/파싱 불량/스키마 불량): **기존 3스테이지 상수로 폴백**
    (`FALLBACK_STAGES`) — 셀프테스트·헤드리스 결정론과 하위 호환 보장.
- 스키마 검증: 루트가 dict + `levels`가 비어 있지 않은 배열 + 각 항목이 `name`을 가진
  dict. 하나라도 불량이면 전체 폴백(부분 적용으로 인한 어중간한 상태 방지).
- **export 주의**: `.json`은 리소스가 아니라 `export_filter=all_resources`에 포함되지
  않는다 → `export_presets.cfg`의 `include_filter="*.json"`으로 APK/데스크톱 export에
  동봉한다.
- `StageSelect`는 `StageState.count()`를 그대로 순회하되, 10레벨 수용을 위해
  카드를 **2열 그리드**로 배치한다(1080×1920 안에 5행).

## 4. HTML 에디터 (`tools/design-site/levels.html`)

빌드 불필요한 단일 정적 페이지(vanilla JS). `build.sh`가 산출물 폴더에
`levels.html`과 현재 `levels.json`을 복사하고 사이드바에 링크를 단다.
로컬에서는 `Game/build/design-site/levels.html`을 브라우저로 열면 된다.

- **불러오기**: 같은 폴더의 `levels.json` fetch(사이트/로컬 서버) → 실패 시 내장
  기본값. `파일 열기`/`JSON 붙여넣기`로도 로드 가능(file:// 실행 대비).
- **편집**: 좌측 레벨 목록, 우측 선택 레벨 폼 — name 텍스트, 수치 4종
  슬라이더+숫자 입력(범위 클램프), broken_bridges는 강 행 4개 체크박스.
- **보드 미리보기**: 19×30 그리드를 LaneConfig 규칙(잔디/강 6-7·17-18/길 12·24/중앙
  다리 8-10, 파괴 다리는 물+잔해 표기)대로 렌더 — 다리를 부수면 즉시 반영.
- **난이도 곡선 차트**: 레벨 인덱스별 4개 파라미터를 정규화해 겹쳐 그린 SVG 라인 —
  곡선의 급락/역전(뒤 레벨이 더 쉬움)을 눈으로 검수한다.
- **제너레이터**: 파라미터(레벨 수 N, 각 수치의 시작→끝 값, 곡선 지수 ease,
  다리 파괴 규칙: 없음/후반가중/교차, 기존 1~3 보존 토글) → N개 레벨 배열 생성.
  생성 후에도 개별 편집 가능.
- **내보내기**: `levels.json 다운로드` + `클립보드 복사`. 저장 위치는
  `Game/levels/levels.json`(안내 문구 표시). 유효성 위반(빈 이름, 범위 밖 수치,
  잘못된 broken_bridges)은 내보내기 전에 표시.

## 5. 레벨 1~10 (가상 데이터, 초기값)

| # | 이름 | spawn | max | strong | speed | broken_bridges |
|---|------|-------|-----|--------|-------|----------------|
| 1 | 평원의 길 | 3.0 | 4 | .10 | 1.00 | 17,18 |
| 2 | 협곡 추격 | 2.3 | 6 | .18 | 1.10 | — |
| 3 | 마룡의 행렬 | 1.7 | 8 | .28 | 1.20 | — |
| 4 | 안개 낀 여울 | 2.0 | 7 | .22 | 1.15 | 6 |
| 5 | 무너진 관문 | 1.9 | 8 | .26 | 1.20 | 6,7 |
| 6 | 밤의 습격 | 1.7 | 9 | .30 | 1.25 | 17 |
| 7 | 쌍강의 시련 | 1.55 | 9 | .33 | 1.30 | 6,17 |
| 8 | 폭풍 전야 | 1.45 | 10 | .36 | 1.35 | 7,18 |
| 9 | 마룡의 둥지 | 1.3 | 11 | .40 | 1.40 | 6,7,17 |
| 10 | 최후의 다리 | 1.2 | 12 | .45 | 1.45 | 6,7,17,18 |

- 1~3은 기존 상수 그대로(세이브 해금 호환). 4~10은 제너레이터 곡선으로 뽑은 가상값.
- 다리 파괴는 지상 적의 도하만 막고(물가 배회) 성배 전진·비행 몹·통나무 횡단은
  그대로다(스테이지 1의 기존 규칙과 동일). 세부 밸런스는 에디터에서 조정한다.

## 6. 테스트 (LogicTests 추가)

- `levels-json-loads`: `res://levels/levels.json` 존재 + StageState가 폴백이 아닌
  JSON 레벨을 로드했는지(`count() >= 10`).
- `levels-schema`: 각 레벨에 name(비어 있지 않음)·수치 필드 존재, 수치 범위
  (spawn_interval>0, max_enemies≥1, 0≤strong_chance≤1, speed_mul>0),
  broken_bridges ⊆ {6,7,17,18} (int 정규화 확인 포함).
- `levels-stage1-compat`: 레벨1 config가 기존과 동일(spawn 3.0 / max 4 /
  broken [17,18]) — 기존 `stage0-breaks-second-bridge` 테스트를 JSON 경유로 대체.
- 기존 대비 회귀 없음: 나머지 테스트는 무수정 통과해야 한다.

## 7. 범위 밖 (후속)

- 레인 밴드(강/길 위치) 자체의 레벨별 커스터마이즈 — LaneConfig 결정론 개편 필요.
- 에디터에서 게임 실행 미리보기(WebGL export 임베드).
- 레벨별 보상/등장 몹 종 구성.
