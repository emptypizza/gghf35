# [에이전트 태스크 프롬프트] 길건너용사들 — 캐릭터 비주얼 패리티 패스 (mockup2 후속)

> 사용법: 아래 전문을 AI 에이전트에게 붙여넣고, §사전 결정 3개를 채우고, 타깃 목업 이미지를 첨부한다.

---

## 컨텍스트

- repo 로컬 폴더 = 이 저장소. Godot 프로젝트는 `Game/` (Godot **4.7**, GDScript, 3D, 모바일 세로 9:16).
- 시작 전 필독: `Game/docs/features/260614-grail-escort-prototype/design.md`(단일 진실) + `Game/docs/features/260719-mockup2-graphics-parity/plan.md`(직전 환경 패스).
- 게임: 4방향 그리드에서 자동 전진하는 성배마차를 검 든 용사가 호위(길건너친구들 룩). 공식 타이틀 **길건너용사들 / 메그러스스토리** — 플레이어 노출 텍스트는 공식 타이틀만.
- 260719 환경 패스로 타일/강/나무/소품/DOF는 목업 패리티 완료. **남은 갭 = 캐릭터 비주얼.** 이번 태스크는 캐릭터만 만진다.
- 타깃 레퍼런스: 첨부한 mockup2 이미지(HD 픽셀 치비 + 아웃라인, 고채도). 첨부 없으면 시작 전에 요구하고 멈춰라.

## 사전 결정 (사람이 채운다 — 비어 있으면 질문하고 멈춰라)

1. 캐릭터 표현 방식: [ A. HD 픽셀 4방향 빌보드(목업 그대로) / B. 복셀 glb 통일 ]
2. 슬라임: [ 주먹밥 슬라임 유지(260711 캐논, 도토 컨셉) / 목업 주황 젤리로 recolor ]
3. 범위: [ 주인공만 / 주인공+잡몹 4종 / 전 캐릭터(강한 적·호위 3종 포함) ]

## 코드 계약 (어기면 회귀 — 수정 전 해당 코드 직접 확인)

- `Player._build_visual` 우선순위: ① `Healer 01.glb` ② `gen/hero/` 4방향 빌보드 ③ 영웅 glb. **폴백 사슬 삭제 금지** — 새 에셋은 상위 우선순위로 얹는다.
- 빌보드 = 방향당 텍스처 스왑(front/back/left/right, 공통 픽셀 높이 정규화 — `gen/hero` 440px 선례). glb = yaw 회전(`_face_direction`). **L/R 파일 라벨 뒤바뀜 전과 있음(260628)** — 인게임 캡처로 좌우 필수 확인.
- `Enemy.SPECIES`(goblin/slime/skeleton/bat): `glbs/`에 종 glb 있으면 3D(방향 회전+bob), 없으면 픽셀 시트(2×2 idle 빌보드, 진행 x부호 `flip_h`). 강한 적 = `Boogeyman 01.glb`. 지상=다리 우회/비행(bat)=물 직진 계약 불변.
- 그림자 필수: 빌보드 = `CharacterMesh.make_sprite_shadow`(실루엣·프레임 동기), glb = `make_blob_shadow`.
- glb 신규 반입 시 `CharacterMesh.NATIVE_HEIGHT`에 실측 등록(`Game/scripts/tools/measure_glb.gd`) — 미등록이면 스케일 붕괴.
- glTF 함정: 정점색만 실으면 인게임에서 하얗게 나온다 — 색은 텍스처 베이크(`slime-glb-textured` 선례).
- 전투·타겟팅·이동 로직 / **UI·HUD 전부 불변**(로스터 표기 라비·소희·아론, 포트레이트 포함 — UI는 별도 태스크). 수치 하드코딩 금지.

## 검증 게이트 (전부 통과 전 "완료" 금지)

리눅스 샌드박스면 Godot 확보:
`curl -fsSL -o g.zip https://github.com/godotengine/godot/releases/download/4.7-stable/Godot_v4.7-stable_linux.$(uname -m | sed 's/aarch64/arm64/;s/x86_64/x86_64/').zip && unzip -o g.zip && chmod +x Godot_v4.7*`

1. `godot --headless --path Game --import` (신규 에셋 임포트. 완료 후 프로세스가 안 죽으면 kill)
2. `godot --headless --path Game res://Tests.tscn` → 전체 PASS. **허용 FAIL은 `spine-extension-loaded`/`spine-onigirl-loads` 2개뿐**(arm64 샌드박스에 spine .so 없음 — repo는 x86_64만 번들). 그 외 FAIL 1개라도 있으면 미완.
3. `godot --headless --path Game res://Main.tscn --quit-after 400` → SCRIPT ERROR 0.
4. 플레이 상태 스크린샷(소프트웨어 GL):
   `NORDIC_SHOT_DIR=/tmp/shots xvfb-run -a -s "-screen 0 720x1280x24" godot --path Game --rendering-method gl_compatibility --rendering-driver opengl3 --script res://scripts/tools/screenshot_main.gd`
   — **반드시 포그라운드로 실행**(이 환경은 셸 콜이 끝나면 백그라운드 자식이 죽는다. `pgrep`로 자기 명령줄 자기-매치 주의). 4방향 이동 포즈 검증은 `screenshot_hero.gd`.
5. 캡처를 **직접 눈으로 보고** 좌우 방향/접지/스케일/그림자 확인. 스크린샷 못 보면 완료 선언 금지.

## 산출물

- 코드/에셋 변경 + `Game/docs/features/YYMMDD-character-parity/plan.md`(목표/변경/검증) + design.md 같은 작업에서 동기화.
- 변경 파일 목록과 검증 결과(PASS 수, 스크린샷 경로) 보고. **git 커밋 금지** — 머지·커밋은 사람이 한다.
