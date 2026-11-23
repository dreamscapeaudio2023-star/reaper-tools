# REAPER Tools

Dreamscape의 REAPER 작업 도구 모음입니다. 각 도구는 별도 폴더에서 관리합니다.

| 도구 | 버전 | 용도 | 안내 |
|---|---|---|---|
| **Randomize** | 1.5.0 | 선택한 트랙 엔벌로프에 랜덤 Automation Item 생성 | [설치 및 사용법](randomize/README.md) |

## Randomize

- FX·Pan·Width·Volume 트랙 엔벌로프 지원
- 선택 범위마다 독립 Automation Item 하나 생성
- 아이템 속성에서 Amplitude·Baseline·Start offset 조절
- Step / Linear / Smooth 이동, Hold, Timing variation
- 프로젝트 BPM·별도 BPM·밀리초 기준 주기
- Min/Max 범위, Seed 재현, 최근 패턴 10개
- Lua 파일 하나로 실행, SWS·ReaImGui 불필요

배포 파일은 [Randomize v1.5.0 릴리즈](https://github.com/dreamscapeaudio2023-star/reaper-tools/releases/tag/randomize-v1.5.0)에서 받습니다.
소스는 [`randomize/Dreamscape_Randomize.lua`](randomize/Dreamscape_Randomize.lua)에 있습니다.

릴리즈 태그는 `도구명-v버전` 형식입니다.

## 검증 상태

1.5.0은 코드 검토와 정적 검사를 수행한 버전입니다. 사용자의 요청에 따라 자동 테스트 및 실제 REAPER 실행 테스트는 수행하지 않았습니다. 1.4.0의 모의 테스트 기록은 해당 버전에만 적용됩니다.
