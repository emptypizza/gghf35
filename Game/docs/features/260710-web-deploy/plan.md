# 웹버전 Netlify 배포 (2026-07-10)

아이폰만 있는 게임 디자이너가 Safari에서 바로 플레이할 수 있도록 Godot Web(HTML5)
빌드를 Netlify에 배포했다.

## 배포 정보

- **플레이 URL: https://magrous-story.netlify.app**
- Netlify 프로젝트: `magrous-story` (팀 `starofdark`, site id `06539568-b907-481c-8532-780e48acb681`)
- Admin: https://app.netlify.com/projects/magrous-story
- 수동 배포 전용 — git 연동 없음. 루트 `netlify.toml`은 design-site 전용이므로 건드리지 않는다.

## 재배포 방법 (원커맨드)

```bash
bash tools/deploy-web.sh          # export + prod 배포
bash tools/deploy-web.sh --draft  # export + draft(미리보기 URL) 배포
```

스크립트가 하는 일: `Game/build/web/` 비우고 → non-mono Godot로 `--export-release "Web"`
→ 산출물 검증 → `_headers`(noindex) 생성 → `build/web` 안에서 `netlify deploy`.
`--export-release`라 APK 자동 업로드 hook(`--export-debug` 매칭)은 발동하지 않는다.

## 이번 작업에서 바꾼 것과 이유

1. **`Game/export_presets.cfg` Web 프리셋**
   - `variant/extensions_support=false → true`: **웹에서 필수.** false면 프로젝트에 있는
     Spine GDExtension 때문에 부팅 자체가 실패한다("GDExtension libraries are not
     supported by this engine version" 에러 다이얼로그). 참고: 07-07 itch 빌드
     (`build/itch/`)는 false 레이아웃(단일 wasm)이라 **브라우저에서 부팅 불가였던 것으로
     확인** — 검증된 적 없는 빌드였다. true면 dlink 레이아웃(stub `index.wasm` 1.5MB +
     `index.side.wasm` 44MB)으로 정상 부팅.
   - `vram_texture_compression/for_desktop=true → false`: 프로젝트는 ETC2/ASTC만
     import(`import_etc2_astc=true`)하므로 S3TC 요구는 경고 소지만 있고 실익 없음.
     WebGL2는 ETC2 코어 지원이라 데스크톱 브라우저에서도 문제없음(실검증 완료).
2. **한글 폰트 번들**: `Game/assets/fonts/Pretendard-Regular.otf` (1.5MB, SIL OFL —
   LICENSE 동봉) + `project.godot`에 `gui/theme/custom_font` 지정.
   - 이유: 웹 빌드는 시스템 폰트 폴백이 없어 **한글 UI 전체가 두부(□)로 깨졌다**
     (Android는 시스템 Noto 폴백이 있어 그동안 드러나지 않았던 문제).
   - 효과: 모든 플랫폼에서 동일 서체 — Android도 이제 시스템 폰트 대신 Pretendard.

## 검증 (2026-07-10, chrome-devtools 모바일 에뮬레이션 390×844 + prod URL)

- 셀프테스트 87/87 ALL PASS (폰트 추가 후 재확인)
- Title → StageSelect → 스테이지1 게임플레이 → 게임오버 다이얼로그 전 구간 정상,
  한글 렌더링 완벽, **콘솔 error/warn 0건**, 리소스 전부 200
- 스와이프 hop·버튼 탭 동작 확인 (HudGestureInput 터치 경로)
- 전송량(브로틀리 압축 후): side.wasm 44MB→9.0MB, pck 26.9MB(비압축), 스텁+Spine 0.9MB
  ≈ **총 37MB** — Wi-Fi 첫 로드 수 초, 이후 ETag 304로 빠름

## 알려진 관찰 (비블로커)

- **CDP(Chrome DevTools 자동화) 환경에서 간헐적으로 부팅 직후 스테이지에 자동 진입**하는
  현상을 3/9회 관찰. DOM 입력 리스너를 심은 계측 로드에서는 한 번도 재현되지 않았고
  (이벤트 0건), 코드에는 자동 진입 경로가 없으며, 서로 다른 위치 탭 2회가 필요한
  전환이라 **브라우저 자동화 아티팩트로 판단**. 실기기(iPhone)에서 발생 시 보고 요청 —
  발생해도 일시정지/게임오버 메뉴에서 스테이지 선택으로 복귀 가능.

## 디자이너(iPhone) 안내

- Safari에서 https://magrous-story.netlify.app 접속 (첫 로드는 Wi-Fi 권장)
- **무음 스위치를 해제**해야 소리가 남 (iOS WebAudio 정책)
- 세로로 플레이 (가로도 동작하지만 세로 설계)
- 자주 쓰면 **공유 → 홈 화면에 추가** 권장 — 아이콘 포함, 주소창 없는 전체화면 실행
- 조작: 탭=전진 hop, 스와이프=4방향 hop, 하단 카드=동료 소환/해제

## 롤백

- 잘못된 버전 prod 배포 시: Netlify Admin → Deploys → 이전 배포 "Publish deploy"
- 프리셋/폰트 변경 철회: `git checkout -- Game/export_presets.cfg Game/project.godot`
  + `Game/assets/fonts/` 삭제 (단, extensions_support=true는 웹 부팅 필수라 되돌리면 안 됨)
