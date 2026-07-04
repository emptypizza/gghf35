---
tags: [Nordic, plan, docs-site]
type: plan
created: 2026-07-02
---

# 기획 매뉴얼 정적 사이트 재정비 (design-site refresh)

`Game/build/design-site/`의 내부용 "게임 기획 매뉴얼" 정적 사이트를 보완한 작업 기록.
06-29에 pandoc으로 일회성 수동 생성된 뒤 방치되어 — 문서 3건 누락(260630 픽셀아트 /
260701 백로그 / 260702 밀도 패스), 낡은 progress 섹션, 생성 스크립트 부재, 2.3MB
미압축 이미지, Godot `.import` 이물질, 미배포 — 상태였던 것을 재생성 가능한
파이프라인으로 재구축했다.

## 결정 사항

| 쟁점 | 결정 |
|---|---|
| 위치/추적 | 산출물은 `Game/build/design-site/`(gitignore) 유지, **생성 소스만 `tools/design-site/`에 추적** |
| 빌드 | `tools/design-site/build.sh` (bash 3.2 호환, pandoc + sips, 의존성 무설치) |
| 문서 목록 | `manifest.tsv`(slug·그룹·nav 제목·경로) + **드리프트 검사**: manifest에 없는 `Game/docs/features/*/*.md`·`wiki/*.md` 발견 시 WARN → 신규 문서 누락 재발 방지 (`wiki/Home.md`만 예외 — overview에 병합) |
| 위키 통합 (07-03) | `wiki/*.md` 요약 4종(설계·아키텍처·타임라인·백로그)을 "요약" 그룹으로 등재. ` ```mermaid ` 블록은 빌드 시 사전 렌더된 `diagrams/*.svg`로 치환(`svgs_for_slug` 매핑, 블록/SVG 수 불일치 시 빌드 실패). 순수 중복이던 `infographics.md`는 제거 |
| 문서 간 링크 | manifest에 있는 md를 가리키는 모든 href를 해당 섹션 앵커(`#slug`)로 재작성 → 단일 페이지 내 이동, 404 방지 |
| heading 충돌 | 문서별 `pandoc --id-prefix="<slug>-"` |
| 이미지 | 사이트 사본만 JPEG q80 재인코딩(`mokup1.png` 2.3MB → ~0.4MB), 원본 불변 |
| progress 문서 | 원본 불변, 사이트에서 "아카이브" 그룹 + 자동 배너("작성 시점 기록") + 최신 현황은 overview에 신설 |
| 배포 | Netlify, `netlify.toml`로 publish 폴더 고정(`Game/build/` 전체 오배포 방지), noindex(meta + `X-Robots-Tag`) |

## 재생성 방법

```bash
bash tools/design-site/build.sh   # → Game/build/design-site/ 재생성
```

- 새 기획 문서를 추가하면 `tools/design-site/manifest.tsv`에 한 줄 등재 후 재빌드.
- **수동 유지 항목**: `tools/design-site/overview.md`의 "프로젝트 현황" 수치(셀프테스트
  수, main 대비 커밋 수 등)는 마일스톤 병합·수치 변경 시 갱신한다.
- **위키 다이어그램 갱신**: `wiki/*.md`의 mermaid를 고치면 해당 SVG를 재렌더 후 재빌드 —
  `npx -y @mermaid-js/mermaid-cli -i block.mmd -o tools/design-site/diagrams/<이름>.svg -t dark -b transparent`
  (slug↔SVG 매핑은 `build.sh`의 `svgs_for_slug`).

## 배포

- Netlify 사이트: **https://nordic-design-manual.netlify.app** (팀 `plusalpha-top`/gghf,
  프로젝트 `nordic-design-manual`, siteId `963d3d6f-85d9-4b0c-a6cb-1da9834fafbb`)
- 재배포: 재빌드 후 Netlify MCP `deploy-site` 또는
  `npx -y netlify-cli deploy --dir Game/build/design-site --prod`

## 검증

- `build.sh` 실행 → `OK:` 출력 + 드리프트 WARN 0건, 같은 날 2회 실행 diff 동일(멱등).
- 섹션 16개(overview + 문서 15 — 위키 요약 4 포함), nav 그룹 헤더 6종(도구/문서/요약/
  설계/마일스톤/아카이브), 원시 mermaid·`.md` href 잔재 0건, SVG 6종 각 1회 참조,
  `.import` 이물질 0건, `assets/mokup1.jpg` ≈ 0.4MB.
- 로컬 `python3 -m http.server -d Game/build/design-site` 및 Netlify URL에서
  이미지·앵커 정상, 응답 헤더에 nosniff/no-referrer/noindex.
