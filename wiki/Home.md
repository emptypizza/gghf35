# 길건너용사들 (Crossy Heroes) — Magrous Story

> 실시간 그리드 **호위** 게임 — 검 든 용사가 자동 전진하는 성배마차를 4방향 그리드 위에서
> 호위해 빛나는 포탈까지 데려간다. **Godot 4.7 · GDScript · 3D**. 내부 코드명 *Nordic / Grail Escort*.

| | |
|---|---|
| **공식 게임명** | 길건너용사들 (영문: Crossy Heroes) |
| **부제** | 메그러스스토리 (영문: Magrous Story — Android 앱 라벨) |
| **엔진** | Godot 4.7, GDScript, 3D (모바일 세로 1080×1920) |
| **셀프테스트** | 헤드리스 55/55 PASS |
| **기획 매뉴얼 사이트** | https://nordic-design-manual.netlify.app |

## 페이지

- **[게임 설계 요약](Game-Design.md)** — 코어 루프·보드/레인·전투 규칙 (인포그래픽)
- **[시스템 아키텍처](Architecture.md)** — 씬/스크립트 구조와 시그널 흐름 (인포그래픽)
- **[마일스톤 타임라인](Milestones.md)** — 260614 → 현재 (인포그래픽)
- **[개선 백로그](Backlog.md)** — Top 10 우선순위 impact×effort (인포그래픽)

## 단일 진실(Single Source of Truth)

이 위키는 **브라우징용 요약**이다. 규범 문서는 repo의
[`Game/docs/features/260614-grail-escort-prototype/design.md`](../Game/docs/features/260614-grail-escort-prototype/design.md)
이며, 충돌 시 design.md가 우선한다. 전체 기획 문서 열람은
[기획 매뉴얼 사이트](https://nordic-design-manual.netlify.app)가 편하다.

> **GitHub Wiki 게시 안내**: 이 폴더는 GitHub Wiki 형식(파일명=페이지명)으로 작성되어 있다.
> repo 소유자가 Settings → Features → **Wikis 활성화** 후 웹에서 첫 페이지를 한 번 만들면,
> `git clone https://github.com/emptypizzaa/gghf3.wiki.git && cp wiki/*.md <clone>/ && git push`로
> 그대로 게시할 수 있다. (wiki에서는 `.md` 링크가 페이지명 링크로 동작)
