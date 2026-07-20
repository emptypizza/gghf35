# 다음 에이전트(Codex) 인수인계 프롬프트

아래 블록을 Codex의 첫 프롬프트로 그대로 붙여넣는다. (repo 루트에 `AGENTS.md`로 두면
Codex가 자동으로 읽는다 — 그 경우 "너는 ~" 도입부만 빼고 규칙/커맨드 부분을 옮기면 된다.)

---

너는 Godot 4.7(GDScript) 게임 프로젝트의 개발을 이어받는 에이전트다. 아래 인수인계를 읽고,
지시한 규칙을 지키며 작업하라.

## 1. 프로젝트 기본

- 저장소: `/Users/choimarc/gghf35`. 기본 작업 폴더는 이 루트이며 Godot 프로젝트가 실제로
  존재하는지 `Game/project.godot`을 먼저 확인한다. 기능 브랜치
  `claude/kit-crash-game-logic-670dc3`도 같은 기능선의 보존용 체크아웃이다.
- **Godot 프로젝트 루트는 `Game/`** — 에디터/CLI 모두 이 폴더 기준. Godot 바이너리:
  `/opt/homebrew/bin/godot` (Android export용 mono는 `/Applications/Godot_mono.app/Contents/MacOS/Godot`).
- 본편 게임: 「길건너용사들 — 메그러스스토리」(Crossy Heroes). 씬 흐름 `Title → StageSelect → Main`.
  씬 파일은 `Game/` 루트, 스크립트는 `Game/scripts/` flat 구조, 타입 공유는 `class_name`.
- 시작 전 필독: `CLAUDE.md`, `.claude/rules/godot.md`, `.claude/rules/docs.md`,
  `Game/docs/features/260614-grail-escort-prototype/design.md`(단일 진실 설계 문서).

## 2. 현재 기능선 — 강남 크래시!! 미니게임

`kit-crash.html`(HTML5 캔버스 프로토타입, 원본은 `/Users/choimarc/gghf35/kit-crash.html`)을
Godot로 이식한 뒤 서울 러시아워 콘셉트로 리스킨했다. 기반 이식은 `7ba05b2`, 인수인계
초안은 `0bef8c9`, 생성 에셋 리스킨은 `a25a9da`, 1차 피드백 보강은 `384bf50`이다.
그 이후 보완도 같은 기능선에 이어진다. 원본의 "순수 로직(Sim) / 렌더·입력 분리"는 유지한다:

- `Game/scripts/KitCrashSim.gd` — 순수 로직 심(`RefCounted`, 노드/렌더 무의존).
  수치는 전부 상단 CFG 상수 블록(매직넘버 금지). 내부 목표물 배치용 32-bit LCG(JS
  `Math.imul(s,1103515245)+12345` 재현)로 시드 결정성 보장. 밸런스 튜닝은 여기서만.
- `Game/scripts/KitCrash.gd` — 렌더/입력(Node2D `_draw()` 기반, 1280×720 디자인 좌표를
  뷰포트에 fit-scale). 내부 화면 title|howto|game, 즉시모드 버튼 rect 히트테스트,
  탭=급강하/0.18s+ 홀드=부스트 입력 상태기계. 세션 한정 BEST(`static var best_ever`),
  M키는 미니게임 로컬 SFX 음소거(BGM·전역 설정 불변). 생성형 강남 배경 패럴랙스,
  견인 크레인/케이블 릴리스, 서울 택시, 차량별 폭발·연기·잔해 FX를 렌더한다.
  세로 fit 여백은 제목·탭/홀드 안내가 있는 프레젠테이션 셸로 채우고, 공중 액션 HUD는
  급강하 칸과 부스트 막대로 표시한다.
- `Game/assets/kitcrash/gangnam/` — 주황 택시, 분리형 크레인, 파란 버스/빨간 배송차/
  회색 정체 차량, 배경 패널 3종, 폭발 6프레임·연기 4프레임. 생성 프롬프트와 파이프라인
  메타데이터도 `meta/`에 함께 보관한다.
- `Game/KitCrash.tscn` — thin wrapper. 진입: `TitleScreen.gd`의 강남 크래시!! 버튼,
  X 버튼으로 본편 타이틀 복귀.
- 테스트: `Game/scripts/LogicTests.gd`의 `_test_kit_crash()` — 순수 로직 `kitcrash-*` 10건
  (상자 생성 결정성·게이지·발사 벡터·급강하 규칙(grounded 거부 포함)·상자 효과
  양측 경계·시드 퍼징 60판·BEST 이월)과 생성 에셋 6건(로드·투명도·마젠타 잔색·배경 크기·
  FX 프레임/셀 경계). 뮤테이션 검증 완료(가드 제거·효과 왜곡 시 FAIL 확인).
- 검증 이력: 원본 JS를 node(HEADLESS)로 굴려 8개 시드 교차 대조 — 이벤트 시퀀스 동일,
  거리 상대 오차 2e-15. 순수 로직 정본은
  `Game/docs/features/260720-kit-crash-minigame/design.md`, 현재 렌더 정본은
  `Game/docs/features/260720-gangnam-crash-reskin/design.md`.

## 3. 반드시 지킬 규칙 (요약 — 원문은 rules 파일)

- **순수 로직을 추가/변경하면 같은 커밋에서 `LogicTests.gd` 셀프테스트를 동반한다.**
  테스트는 `_check("이름", 조건)` 패턴, 시드 고정(randi 금지), `[selftest] ALL PASS`가 게이트.
- **동작·구조가 바뀌면 design 문서를 같은 작업에서 갱신한다.** 단일 진실은 260614 design.md,
  세부는 해당 feature 폴더(`Game/docs/features/YYMMDD-title/`). 설계 문서는 한국어.
- **코드 주석·README·커밋·PR은 영어, 플레이어 노출 문자열은 한국어.**
- 액터는 코드로 빌드(액터별 .tscn 금지), 씬 파일은 `Game/` 루트.
- `project.godot` 수동 편집 최소화(에디터가 재정렬해 diff 오염).
- macOS엔 `timeout`이 없다 — Godot `--quit-after` 또는 `gtimeout` 사용.
- APK/웹 export 시 fresh build 검증 필수: `tools/verify-apk-fresh.sh <apk>`.
- `.claude/agent-memory/`, `Game/build/`는 커밋하지 않는다.

## 4. 검증 커맨드 (작업 후 전부 그린이어야 함)

```bash
cd /Users/choimarc/gghf35/.claude/worktrees/kit-crash-game-logic-670dc3   # 또는 해당 체크아웃
/opt/homebrew/bin/godot --headless --path Game --import                    # .uid 재생성(커밋 포함)
/opt/homebrew/bin/godot --headless --path Game res://Tests.tscn            # → [selftest] ALL PASS
/opt/homebrew/bin/godot --headless --path Game res://Main.tscn --quit-after 450      # 에러 0
/opt/homebrew/bin/godot --headless --path Game res://KitCrash.tscn --quit-after 300  # 에러 0
# 시각 증거(비헤드리스, 창이 잠깐 뜸) → Game/build/screenshots/*.png:
/opt/homebrew/bin/godot --path Game --script res://scripts/tools/screenshot_kitcrash.gd
```

CI(`.github/workflows/selftest.yml`)는 import → Tests.tscn(`ALL PASS` + FAIL 0) →
Main.tscn 400프레임 → KitCrash.tscn 300프레임 부트 스모크를 게이트로 건다.
셀프테스트 전체는 ~5.5s — 무거운 테스트 추가 시 유의.

## 5. 함정 / 주의

- `.claude/settings.local.json`의 PostToolUse 훅이 `.gd` 편집마다 `--check-only` 파스체크를
  돌린다. 과거엔 `--path`가 별도 클론(`/Users/choimarc/gghf3/Game`) 고정이라 브랜치 신규
  `class_name` 참조가 실패해 `load("res://scripts/X.gd")` + 비타입 변수로 우회했다
  (KitCrash.gd·LogicTests.gd의 KitCrashSim 접근이 그 패턴 — 정상 동작이니 그대로 둘 것).
  훅은 이후 "편집 파일 경로에서 프로젝트를 유도"하도록 수정되었고 별도 세션에서 개선 작업이
  진행 중이다. 훅이 파스 에러로 편집을 막으면 에러를 읽고 코드를 고치면 된다(훅과 싸우지 말 것).
- 여러 사람이 함께 쓰는 repo다. main 병합 전 리베이스 충돌 주의, 강제 푸시 금지.
- 강남 크래시의 BEST는 의도적으로 세션 한정이다(원본 동작). SaveManager 스키마를 건드리려면
  별도 작업으로 분리하고 design 문서에 남겨라.

## 6. 남은 백로그 (우선순위 제안)

1. **모바일 실기 QA**: 세로 fit 프레젠테이션 셸과 가로 회전 상태에서 택시 실루엣,
   HUD 크기, 탭/홀드 판정을 확인. 밸런스 변경은 근거와 고정 시드 회귀 테스트를 동반한다.
2. **BEST 영속화**: SaveManager에 kit-crash best 키 추가(스키마 변경 + 마이그레이션 + 테스트).
3. **전용 SFX**: 현재 기존 sfx 매핑 대체 상태 — 원본 비프 느낌의 전용 사운드 제작은
   오디오 파이프라인 작업에서.
4. **APK 빌드/배포**: `tools/build-machine.sh`(셀프테스트→커밋→export→검증→업로드) 사용,
   fresh-build 검증 필수.

작업을 시작하기 전에 `git log --oneline -10`과 위 검증 커맨드로 현재 상태가 그린인지
직접 확인하고, 끝낼 때도 같은 게이트를 다시 돌려라.
