---
tags: [Nordic, plan, level-tool, design-site]
type: plan
created: 2026-07-03
---

# 레벨 디자인 툴 개선안 (levels.html · build.sh · 레벨 계약)

`tools/design-site/levels.html`(475줄 단일 파일 에디터, `260702-level-design-tool/design.md`로 구축)의
개선안. Explore 3렌즈(툴 자체 / 게임 파이프라인 / 사이트 인프라) 감사 + 설계 검토로 도출.

- 원칙: vanilla JS 단일 파일 유지 · bash 3.2 · 정적 Netlify · 한국어 UI ·
  LogicTests 그린 유지(`levels-stage1-compat`이 레벨 1 수치를 고정).
- **Phase 1(툴 전용 퀵윈)과 Phase 2(계약 경화)는 본 문서와 같은 날 구현** — 아래 각 항목에 상태 표기.
  (Phase 1: 커밋 `8364259` / Phase 2: 커밋 `b15454a`. 남은 것은 Phase 3뿐.)

## 감사에서 확인된 문제 (근거 요약)

- **왕복 마찰**: 내보내기 = 다운로드/클립보드뿐, `Game/levels/levels.json` 수동 덮어쓰기 (levels.html:432-459).
  배포본 levels.json은 빌드 시점 스냅샷(build.sh:39-42) — 재빌드 전까지 stale.
- **드리프트 취약**: LaneConfig/GridUtil 규칙이 JS 리터럴로 중복(levels.html:182-193, 현재는 일치).
  GDScript 변경 시 미전파 → 미리보기·검증이 조용히 틀어짐. DEFAULT_DATA(212-223)도 수동 사본.
- **검증 3원화**: StageState 런타임(구조만, all-or-nothing 폴백) / levels-schema 테스트(범위 규칙,
  LogicTests.gd:118-129에만 존재) / 툴 validate()가 제각각. 다운로드는 invalid여도 진행(경고 토스트만).
- **레벨1 핀 함정**: `levels-stage1-compat`(LogicTests.gd:130-132)이 레벨1 수치를 고정하는데
  에디터에서 알 수 없음 — 수정하면 셀프테스트에서야 터짐.
- **스키마 확장 트랩**: 제너레이터(levels.html:408-419)와 StageState._load_levels(StageState.gd:67-78)가
  알려진 6키만 재조립 → 미지 필드 조용히 소실.
- **UX**: undo 없음(리셋=전체 폐기), 제너레이터 무확인 전체 교체, 보드 SVG 이벤트 0(클릭 편집 불가),
  난이도 점수는 4파라미터 비가중 평균(스폰 압력 무시), NAME_POOL 10개 고갈.

## 개선 항목 랭킹 (impact/effort)

| # | 항목 | Phase | effort | 상태 |
|---|------|-------|--------|------|
| ① | 로컬 저장 write-back — File System Access API + 다운로드 폴백 | 1 | 低 | 구현 |
| ② | 내보내기 하드 게이트(ERROR/WARNING) + 레벨1 핀 가드(🔒) | 1 | 低 | 구현 |
| ③ | undo/redo(스택 50) + 제너레이터 confirm | 1 | 低 | 구현 |
| ④ | build.sh 드리프트 하드 게이트 + DEFAULT_DATA 빌드타임 주입 | 1 | 中 | 구현 |
| ⑤ | 보드 클릭으로 파괴 다리 토글 | 1 | 低 | 구현 |
| ⑥ | 미지 필드 보존(제너레이터 + StageState passthrough) — ⑨⑩의 전제 | 2 | 低 | 구현 |
| ⑦ | 검증 단일화 — `StageState.validate_level()` 신설, 테스트·툴이 미러 | 2 | 中 | 구현 |
| ⑧ | 정직한 난이도 모델(스폰압력 가중) + 단조성 린트 | 1 | 低 | 구현 |
| ⑨ | 레벨별 레인 밴드(river_bands/path_rows/bridge_half) — active_* 주입 | 3 | 高 | 계획 |
| ⑩ | 레벨별 몹 종 가중/통나무 수/보상 | 3 | 中 | 계획 |
| ⑪ | NAME_POOL 20개 + 데이터 소스 배지 | 1 | 低 | 구현 |

## Phase 구성

- **Phase 1 — 툴 전용 퀵윈** (①②③④⑤⑧⑪, 게임 코드 0줄): 디자이너 루프가 "편집→저장→Godot F5"
  초 단위로 단축, 계약 위반 JSON이 툴 밖으로 못 나감, 상수/데이터 사본이 빌드에서 검증됨.
- **Phase 2 — 계약 경화** (⑥⑦): 검증 진실이 StageState 한 곳으로 수렴(런타임 폴백이 범위 불량도
  잡도록 — 의도된 동작 변화), 스키마 전방 호환. **Phase 3의 전제 조건.**
- **Phase 3 — 기능 확장** (⑨→⑩): 백로그 #7(스폰 압박 이상의 스테이지 차별화)의 구조적 해법.
  LaneConfig에 `active_river_bands` 등 static var 신설(기본값=기존 상수 → 기존 레인 테스트 무수정 그린),
  `GameManager._apply_stage_config`의 broken_bridge_rows 주입 전례(:205)를 복제.
  테스트는 LogicTests.gd:106-111의 "주입→검증→원복" 패턴 재사용.

## 핵심 설계 결정

- **(a) JS/GDScript 규칙 중복**: 진실은 GDScript 상수 유지. build.sh가 sed로 COLS/ROWS/밴드 상수를
  추출해 levels.html 리터럴과 대조, **불일치·추출실패 시 exit 1**(조용한 드리프트 → 시끄러운 빌드 실패).
  공유 rules.json은 기각 — LaneConfig const→var 전환이 결정론 서사를 훼손하고 제3의 사본만 늘림.
  DEFAULT_DATA는 산출물 사본에만 현재 levels.json을 마커 스플라이스(소스 무수정 = 멱등 유지).
- **(b) write-back**: File System Access API(Chrome) 채택 — 정적 사이트와 완전 호환(쓰기 권한은
  브라우저가 중재, 서버 무관여). 파일 핸들은 IndexedDB에 보관해 재방문 시 재사용(requestPermission).
  미지원 브라우저·비보안 컨텍스트는 다운로드 버튼 폴백 병존. Netlify Functions/Git 토큰 커밋은 기각(보안 표면).
- **(c) 검증 정렬**: 규범을 `StageState.validate_level(l) -> String` 한 곳에 — 런타임 `_load_levels`가
  호출(전량 폴백 유지), levels-schema 테스트는 같은 검증자 소비 + 부정 케이스로 검증자 자체를 가드,
  툴 validate() ERROR 집합은 수기 미러(상호 참조 주석). 코드 생성은 필드 6개 규모에 과설계라 기각.
  툴의 슬라이더 범위 등 에디터 권고는 WARNING 채널로 분리.
- **(d) 레인 밴드 시기**: Phase 3 유예. ⑥ 미지 키 보존 없이 필드를 넣으면 왕복 한 번에 소실되므로
  순서가 강제됨. 레인 테스트의 z=6/17/10 고정은 장애물이 아닌 자산(기본값 유지 시 무수정 그린).
  v1 범위는 밴드 수치 입력 + 미리보기(자유 페인팅 제외), 레벨 1 레이아웃은 핀과 일관되게 고정.

## 명시적 cut

- **WebGL 인에디터 게임 미리보기**: spine-godot GDExtension wasm 빌드 선행 필요(현재 네이티브만),
  수십 MB를 정적 사이트에 얹는 비용 대비 ①이 "저장→F5"를 초 단위로 만들면 실효 가치 소멸.
- **Netlify Functions/서버사이드 write-back**: 정적 제약 위반 + Git 토큰 보안 표면. 영속 계층은 git 커밋.
- **에디터 프레임워크/파일 분할**: ~700줄도 단일 파일 관리 가능 범위.
- **version 필드 마이그레이션 체계**: 선행 수요 없는 과설계 — 보존만 보장(⑥), 확장은 선택 키 방식으로 충분.

## 신규 per-level 필드 추가 체크리스트 (공식화)

1. `StageState._load_levels` dict 리터럴에 파싱·정규화 추가 (StageState.gd:67-78 — 빠뜨리면 조용히 소실)
2. `GameConfig`에 `DEFAULT_*` 추가
3. 소비자 배선 (`EnemySpawner.configure` 확장 또는 `_apply_stage_config` 주입)
4. `levels.json` 10개 엔트리 반영(또는 디폴트 의존)
5. `levels-schema` 테스트에 검증 추가 — 단 `levels-stage1-compat`의 레벨1 고정값은 불변
6. (선택) `FALLBACK_STAGES` 미러
7. 에디터: 폼 + 제너레이터 + validate + (미지 키 보존 확인)

## 검증

- `bash tools/design-site/build.sh` 정상 종료 + 멱등(2회 실행 diff 동일) + 게이트 오작동 테스트
  (JS 상수 임시 훼손 → exit 1 확인 → 원복).
- 산출물 levels.html 브라우저: 로드(소스 배지)/편집/undo/보드 클릭/레벨1 ERROR 게이트/저장·다운로드.
- 게임 무변경(Phase 1): `git diff --stat`에 Game/scripts 없음, 셀프테스트 59/59 기존과 동일.
- Phase 2·3 착수 시: 신규 테스트 포함 `Tests.tscn` ALL PASS + `Main.tscn --quit-after 450` exit 0.

> 감사·설계 방법: Explore 3렌즈 병렬(툴 475줄 전수 / StageState·LaneConfig·소비자 추적 / build.sh·Netlify 제약)
> → Plan 에이전트 설계(11항목·결정 4건) → 메인 검토 채택. 원 근거는 모두 path:line 확인됨.
