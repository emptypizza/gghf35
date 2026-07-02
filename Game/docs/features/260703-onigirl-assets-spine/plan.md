---
tags: [Nordic, plan, assets, spine]
type: plan
created: 2026-07-03
---

# ONIGIRL00 어셋 전량 반입 + Spine 런타임 세팅

사용자 지시: "ONIGRIL00(실제 폴더명 `~/ONIGIRL00`)의 그래픽 어셋·리소스를 모두 gghf3로 가져오고,
Spine도 쓸 수 있게 세팅." ONIGIRL00은 "Lightning Rider Lana" — Phaser 4 + Spine 브라우저 게임
프로토타입(git: gitlab.com/gghf2/prjonigirl). 정본은 `public/`이고 `dist/`는 빌드 사본이라 제외.

## 반입 내용 (`Game/assets/onigirl/`, 680파일 ~31MB)

| 출처 | 내용 |
|---|---|
| `public/assets/` | Spine 4.2.43 캐릭터 12종 — 적 11(wraith 원소스킨/boss_wolf_b(+[cn])/demonwarrior(150+애니 범용팩)/ghost_evilguard/lava_slime/bat_a/슬라임 5종) + 플레이어 onigirl 3방향. UI 일러스트(webp/png), 폭발 이펙트, PSD 소스 14개(17MB, LFS), .spine 프로젝트 8개, GIF 프리뷰 |
| `public/audio/` | WAV 15개 (BGM 2 + SFX 13, 일부 톤합성 플레이스홀더) |

- 복사만(원본 불변). md5 전수 대조 680/680 일치.
- 제외: `dist/`(빌드 사본), `src/assets/`(Vite 잔재), `vendor/`·`sound-settings/`(코드).

## Spine 런타임 (Godot 4.7 동작 확인)

- **spine-godot GDExtension 4.2** (`4.2/4.6.1-stable` 빌드, S3 공식 배포) → **`Game/bin/`**.
  `compatibility_minimum "4.1"`이라 Godot 4.7에서 로드됨(실측: ClassDB에 SpineSprite 존재).
  Android arm64/x86_64·macOS·Windows·Linux·iOS·Web 바이너리 포함 — APK에 자동 번들.
- **파일 규약(핵심 발견)**: GDExtension의 로더는 모듈 버전 문서(.skel/.atlas/.spine-json)와 달리
  **`.spskel` / `.spatlas` / `.spjson`**을 인식(`ResourceLoader.get_recognized_extensions_for_type` 실측).
  반입 시 `*.skel.bytes→*.spskel`, `*.atlas.txt→*.spatlas`, 스켈레톤 `*.json→*.spjson` 일괄 리네임.
- **headless 함정**: `load("*.spatlas")`는 텍스처를 채우지 않음 → 명시 API
  `load_from_atlas_file()`/`load_from_file()` + `SpineSkeletonDataResource.update_skeleton_data()` 사용.
  사용 예시는 `Game/assets/onigirl/README.md`.
- `Game/.gitignore`의 .NET 잔재 `bin/` 규칙 제거(순수 GDScript 프로젝트라 .NET 산출물 없음).
- LFS 신규 규칙(`.gitattributes`): `Game/assets/onigirl/**/*.psd`, `Game/bin/**`의 so/dll/wasm/framework 바이너리.

## ⚠ 라이선스

- **Spine Runtimes License**: 런타임을 포함한 소프트웨어 배포에는 통합 시점의 유효한 Spine 에디터
  라이선스가 필요. 팀 보유 여부 확인 후 공개 배포할 것.
- 어셋 출처 문서 부재(원본 리포 LICENSE/CREDITS 없음, 마켓플레이스 Spine 팩 정황 + ChatGPT 생성
  이미지 1장) — 공개 배포 전 권리 확인 필요.

## 검증

- 셀프테스트 **57/57 ALL PASS** (신규: `spine-extension-loaded`, `spine-onigirl-loads` —
  onigirl_front 스켈레톤 데이터 로드 + 애니메이션 목록 비어있지 않음).
- 반입 완전성 md5 680/680, 원본 무변경. LFS 포인터 확인(psd 14 + 확장 바이너리).
- `Main.tscn` 헤드리스 스모크 + APK 재빌드(spine .so 번들 확인)는 커밋 후 수행.

## 후속(범위 밖)

- SpineSprite는 Node2D — 3D 보드에 올리려면 SubViewport 빌보드 패턴 필요(Enemy 픽셀시트와 동일 접근).
- 적/영웅에 Spine 캐릭터 실제 배선, 오디오 교체 여부는 별도 작업.
