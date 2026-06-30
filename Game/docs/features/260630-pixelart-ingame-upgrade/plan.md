# 인게임 비주얼 픽셀아트 업그레이드 (mokup1.png 매칭) — 실행 스테이징

작성 2026-06-30. 목표: **인게임 화면을 `mokup1.png`(16비트 RPG 픽셀아트)와 유사하게** 끌어올린다.
주인공 기사(`gen/hero/knight_*.png`)는 이미 목표 스타일과 일치한다. 문제는 **성배마차·적·포탈·나무
등 빌보드가 매끈한 3D 로우폴리 렌더**라 픽셀아트 룩을 깨는 것. 이들을 픽셀아트로 재생성해 일치시킨다.

## ⚠️ 블로커 (사용자 조치 필요)

- 연결된 higgsfield 계정 = **free 플랜 / 잔액 0.15 크레딧** (`balance` 확인). z_image 1회분(0.15)뿐.
- `remove_background`(약 1크레딧)·`recraft`(basic+ 플랜)·다회 생성 모두 **불가**.
- 전체 픽셀아트 패스엔 **최소 ~10회 생성**(아래 인벤토리)이 필요 → 현 잔액으론 불가능.
- 사용자가 지목한 `@hallucinatingslug1304`가 **별도 펀딩 계정**이면, 현재 MCP 커넥터는 그 로그인에
  도달하지 못한다(연결된 세션 계정만 사용). → **이 계정을 충전**하거나 **펀딩 계정으로 재연결** 필요.
- 그 전까지 **크레딧은 쓰지 않는다**(0.15 1회 one-shot은 QC·재시도·배경제거 불가라 센터피스에 베팅하면
  손해. 충전되면 동일 0.15가 그대로 남아 제대로 QC하며 쓸 수 있어 "지금 쓰기"가 어떤 시나리오에서도
  유리하지 않음). 단, 사용자가 "0.15가 전부"라고 확정하면 그때 **스타일 프로브 1회**에만 쓴다.

## 파이프라인 (검증 완료 — 크레딧만 있으면 즉시 가동)

각 에셋 = 2스텝. **(1) higgsfield 생성 → (2) 로컬 chroma-key 후처리**. higgsfield 배경제거를 쓰지 않고
로컬 마젠타 키잉만으로 drop-in 투명 PNG가 나오는 것을 합성 시트로 end-to-end 검증함(코너 alpha=0,
바디 alpha=255, 마젠타 잔류 0, edge_touch 0).

- 생성 도구: `generate_image` MCP. **affordable=`z_image`**(0.15, aspect: 1:1/4:3/3:4/16:9/9:16).
  계정이 basic+로 업그레이드되면 **`recraft_v4_1`(model_type=`utility`, `background_color`=`#FF00FF`)**
  를 권장 — 평면 마젠타 배경을 강제할 수 있어 키잉 품질이 훨씬 안정적.
- 후처리: `.claude/skills/.venv/bin/python .../generate2dsprite.py process ...` (아래 per-asset 명령).
- 프롬프트 공통 규칙(스킬 준수): `solid flat magenta (#FF00FF) background, no gradients, no text,
  no drop shadow`, 셀 격자 정확히, 프레임 전체가 셀 중앙 안전영역 안, **무엇도 셀 경계를 넘지 않게**,
  프레임 간 스케일·바닥선 일정.
- 공통 아트 디렉션: `16-bit RPG pixel art, chunky readable pixels, warm saturated palette,
  crisp dark outline, 3/4 top-down view, matches the white-haired knight sprite style`.

---

## 에셋 인벤토리 (우선순위 순)

소비 경로는 모두 기존 코드 그대로 — 파일만 교체되면 게임이 자동으로 새 스프라이트를 쓴다.

### Tier 1 — 센터스테이지 (가장 큰 시각 임팩트)

#### 1. 성배마차 = 포장마차 `Game/scripts/gen/props/cart.png`  ★주제 수정
- 현재: 3D 금색 성배컵 수레. **목업은 흰 천막 포장마차(Conestoga)** — 주제부터 틀림.
- 소비: `Grail.gd` → `CharacterMesh.build_billboard("res://scripts/gen/props/cart.png", 1.7)` (height-fit, 밑면 접지).
- 모델/비율: `z_image`, `3:4`.
- 프롬프트:
  > 16-bit RPG pixel art sprite of a covered wagon (Conestoga cart) seen in 3/4 top-down view.
  > White/cream canvas canopy with curved wooden hoops, wooden plank body, four spoked wooden
  > wheels, a small glowing golden chalice/grail mounted on a pedestal on top emitting soft holy
  > light. Chunky readable pixels, crisp dark outline, warm saturated palette, matches a white-haired
  > knight pixel sprite. Single centered subject, full body inside central 70% safe area, nothing
  > crossing edges. solid flat magenta (#FF00FF) background, no gradients, no text, no drop shadow.
- 후처리(단일 prop):
  ```bash
  process --target asset --mode single --rows 1 --cols 1 --align bottom \
    --component-mode largest --output-dir <run>/cart
  ```
  → 결과 `sheet-transparent.png`를 `Game/scripts/gen/props/cart.png`로 복사.

#### 2. 고블린 `Game/scripts/gen/goblin/sheet-transparent.png`  (2x2 idle)
- 소비: `Enemy.gd` `GEN_SHEETS[0]`, 2x2 프레임 순환 빌보드. (※코드가 고블린 시트를 셀별 좌우반전해 좌향 처리)
- 모델/비율: `z_image`, `1:1`.
- 프롬프트:
  > 16-bit RPG pixel art 2x2 sprite sheet, 4 idle frames of the SAME green goblin, 3/4 view.
  > Small hunched goblin, green skin, big pointed ears, angry face, brown loincloth, gripping a
  > crude wooden club. Gentle idle bob across the 4 frames, identical character and identical body
  > scale in every cell, feet on the same baseline. Each frame centered in its cell within the
  > central 60% safe area, nothing crossing cell edges. solid flat magenta (#FF00FF) background,
  > no gradients, no text, no drop shadow.
- 후처리:
  ```bash
  process --target creature --mode idle --rows 2 --cols 2 --shared-scale --align center \
    --component-mode largest --output-dir Game/scripts/gen/goblin
  ```

#### 3. 슬라임 `Game/scripts/gen/slime/sheet-transparent.png`  (2x2 idle)
- 소비: `Enemy.gd` `GEN_SHEETS[1]`.
- 모델/비율: `z_image`, `1:1`.
- 프롬프트:
  > 16-bit RPG pixel art 2x2 sprite sheet, 4 idle frames of the SAME blue-green slime blob, 3/4 view.
  > Glossy translucent jelly body, two simple white eyes, squash-and-stretch idle wobble across the
  > 4 frames, identical creature and scale in every cell, base on the same baseline. Centered in each
  > cell, central 60% safe area, nothing crossing edges. solid flat magenta (#FF00FF) background,
  > no gradients, no text, no drop shadow.
- 후처리: goblin과 동일(`--output-dir Game/scripts/gen/slime`).

#### 4. 스켈레톤 `Game/scripts/gen/skeleton/sheet-transparent.png`  (2x2 idle)
- 소비: `Enemy.gd` `GEN_SHEETS[2]`.
- 모델/비율: `z_image`, `1:1`.
- 프롬프트:
  > 16-bit RPG pixel art 2x2 sprite sheet, 4 idle frames of the SAME skeleton warrior, 3/4 view.
  > Bony skeleton holding a chipped rusty short sword and a small round wooden shield, hollow eye
  > sockets, slight idle sway across the 4 frames, identical character and scale in every cell, feet
  > on the same baseline. Centered, central 60% safe area, nothing crossing edges. solid flat magenta
  > (#FF00FF) background, no gradients, no text, no drop shadow.
- 후처리: goblin과 동일(`--output-dir Game/scripts/gen/skeleton`).

#### 5. 박쥐 `Game/scripts/gen/bat/sheet-transparent.png`  (2x2 hover)
- 소비: `Enemy.gd` `GEN_SHEETS[3]`. **비행 적**(물 위 직진) — 호버 느낌.
- 모델/비율: `z_image`, `1:1`.
- 프롬프트:
  > 16-bit RPG pixel art 2x2 sprite sheet, 4 hover frames of the SAME purple bat, front 3/4 view.
  > Small dark-purple bat with membranous wings, glowing red eyes, fangs. Wings flap (open→mid→
  > closed→mid) across the 4 frames, body stays centered and same scale in every cell. Central 60%
  > safe area, nothing crossing edges. solid flat magenta (#FF00FF) background, no gradients, no
  > text, no drop shadow.
- 후처리:
  ```bash
  process --target creature --mode hover --rows 2 --cols 2 --shared-scale --align center \
    --component-mode largest --output-dir Game/scripts/gen/bat
  ```

### Tier 2 — 환경 랜드마크

#### 6. 포탈 `Game/scripts/gen/props/portal.png`
- 소비: `Board.gd` `build_billboard("...portal.png", 3.2)` (포탈 골). 현재 3D 석조아치 렌더.
- 모델/비율: `z_image`, `3:4`.
- 프롬프트:
  > 16-bit RPG pixel art sprite of a magic portal gate, 3/4 view. Grey carved stone arch made of
  > stacked blocks, a swirling glowing cyan-blue portal inside, sparkles and rising light motes,
  > small stone dais base. Chunky pixels, crisp dark outline. Single centered subject, full inside
  > central 70% safe area, nothing crossing edges. solid flat magenta (#FF00FF) background, no
  > gradients, no text, no drop shadow.
- 후처리: cart와 동일(단일 prop, `--align bottom`, `--output-dir <run>/portal`) → `gen/props/portal.png`.

#### 7. 나무 `Game/scripts/gen/props/tree.png`
- 소비: `Board.gd` `build_billboard("...tree.png", 1.8)` (가장자리 숲, 다수 인스턴스). 현재 3D 침엽수.
- 모델/비율: `z_image`, `3:4`.
- 프롬프트:
  > 16-bit RPG pixel art sprite of a single round broadleaf tree, 3/4 view. Chunky rounded green
  > canopy in 2-3 foliage clumps, short brown trunk, a few darker leaf clusters for depth. Crisp
  > dark outline, matches a cozy pixel village. Single centered subject, trunk base at bottom, full
  > inside central 70% safe area, nothing crossing edges. solid flat magenta (#FF00FF) background,
  > no gradients, no text, no drop shadow.
- 후처리: cart와 동일(`--output-dir <run>/tree`) → `gen/props/tree.png`.

#### 8. 통나무 `Game/scripts/gen/props/log.png`
- 소비: `Log.gd` `build_billboard("...log.png", length, "width")` (강 위 떠다니는 발판). 현재 3D 통나무.
- 모델/비율: `z_image`, `16:9` (가로 prop).
- 프롬프트:
  > 16-bit RPG pixel art sprite of a floating wooden log raft, side view, horizontal. Stripped tree
  > trunk with bark texture and visible round end-grain rings on both ends, lying flat. Chunky pixels,
  > crisp dark outline. Single centered subject, full inside central 80% width safe area, nothing
  > crossing edges. solid flat magenta (#FF00FF) background, no gradients, no text, no drop shadow.
- 후처리:
  ```bash
  process --target asset --mode single --rows 1 --cols 1 --align center \
    --component-mode largest --output-dir <run>/log
  ```
  → `gen/props/log.png`.

### Tier 3 — 타일 (선택, 난이도 높음)

타일은 **seamless tileable**이 필요해 z_image로 한 번에 깔끔히 나오기 어렵다. 현재 painterly 타일도
무난하니 후순위. 시도 시 1:1, 프롬프트에 `seamless tileable top-down 16-bit pixel terrain texture,
edges wrap on all four sides`를 명시하고, 후처리는 키잉 없이 그대로 `gen/map/tiles/<name>.png` 교체
(배경 불투명이라 chroma-key 불요). 대상: `grass.png` / `path.png` / `water.png` / `plank.png`.

### Tier 4 — 건물/소품 (코드 변경 동반)

목업의 디테일한 픽셀 건물(대장간/집/상점)을 맞추려면, 생성한 빌보드 스프라이트 + **`Board.gd`의
프리미티브 건물 빌더(`_make_smithy`/`_make_house`/`_make_shop`/`_make_fence`)를 빌보드 소비로 재배선**
해야 한다. 별도 작업으로 분리(생성 자원 확보 후). 스프라이트 대상: smithy/house/shop/fence/crate/barrel.

---

## 실행 체크리스트 (크레딧 확보 시)

1. `balance`로 잔액 확인(전체엔 ~1.5크레딧+ 권장 / 안전하게 basic+로 recraft 사용).
2. Tier 1부터 per-asset 생성 → `job_status`로 결과 URL 확보 → raw PNG를 `<run>/<asset>/raw-sheet.png`로 저장.
3. 해당 per-asset `process` 명령 실행(헬퍼: `process_all.sh`).
4. 산출 `sheet-transparent.png`를 위 destination 경로로 복사.
5. 셀프테스트: `godot --headless --path Game res://Tests.tscn` → `enemy-sprites-load`/`knight-sprites-load`/
   `water-shader-loads` 등 PASS 유지 확인(시트 4종 존재·로드 테스트가 이미 있음).
6. 게임 본체 헤드리스 스모크: `godot --headless --path Game res://Main.tscn --quit-after 450` → exit 0.
7. 에디터 F5로 룩 확인 → design.md 동기화.
</content>
</invoke>
