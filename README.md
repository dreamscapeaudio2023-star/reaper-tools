# REAPER Tools

Dreamscape의 REAPER 작업 도구 모음입니다. 각 도구는 별도 폴더에서 관리합니다.

| 도구 | 버전 | 용도 | 안내 |
|---|---|---|---|
| **Randomize** | 1.4.0 | 선택한 트랙 엔벌로프에 랜덤 자동화 생성 | [설치 및 사용법](randomize/README.md) |

## Randomize

- FX·Pan·Width·Volume 트랙 엔벌로프 지원
- Step / Linear / Smooth 이동과 Hold 설정
- 프로젝트 BPM·별도 BPM·밀리초 기준 주기
- Min/Max 범위, Seed 재현, 최근 패턴 10개
- Lua 파일 하나로 실행, SWS·ReaImGui 불필요

배포 파일은 GitHub **Releases**의 `Randomize v1.4.0`에서 받습니다.
소스는 [`randomize/Dreamscape_Randomize.lua`](randomize/Dreamscape_Randomize.lua)에 있습니다.

각 도구의 릴리즈 태그는 `도구명-v버전` 형식입니다. Randomize의 현재 태그는 `randomize-v1.4.0`입니다.

## 검증 상태

Randomize 1.4.0은 모의 REAPER/gfx 환경에서 43개 자동 테스트와 GUI 시나리오를 통과했습니다. 실제 REAPER·플러그인 실행 및 청취 검증은 별도로 필요합니다.
