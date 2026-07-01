실시간 그리드 **호위** 게임 **길건너용사들**(부제: **메그러스스토리**, 내부 코드명 Nordic/Grail Escort)의 게임 기획 매뉴얼입니다. 검 든 용사가 자동 전진하는 성배마차를 4방향 그리드 위에서 호위해 빛나는 포탈까지 데려갑니다. 아래는 인게임 비주얼 목업이며, 좌측 메뉴에서 설계서·기획 문서를 볼 수 있습니다.

<div class="gallery">
<figure><img src="assets/mokup1.jpg" alt="인게임 목업 (mokup1)" loading="lazy"><figcaption>인게임 목업 (mokup1)</figcaption></figure>
<figure><img src="assets/mockup-ingame.png" alt="길건너용사들 인게임 목업" loading="lazy"><figcaption>길건너용사들 인게임 목업</figcaption></figure>
</div>

## 프로젝트 현황

> 수동 유지 블록 — 마일스톤 병합·수치 변경 시 `tools/design-site/overview.md`를 갱신하고 재빌드한다. (2026-07-02 기준)

- **엔진**: Godot 4.7 · GDScript (C# → GDScript 전환 완료)
- **셀프테스트**: 헤드리스 **45/45 PASS** (`godot --headless --path Game res://Tests.tscn`)
- **브랜치**: `migrate/csharp-to-gdscript` — main 대비 23커밋 앞(미머지, origin 동기화됨)
- **Android**: 디버그 APK "Magrous Story" 빌드·에뮬레이터 검증 완료
- **다음 우선순위**: 개선 백로그 Top 10 참조 — 1순위는 승/패 결과 패널(RETRY/STAGE SELECT)
