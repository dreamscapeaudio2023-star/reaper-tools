# Randomize

Dreamscape · Version 1.4.0

선택한 REAPER 트랙의 FX·Pan·Width·Volume 엔벌로프에 랜덤 자동화를 생성하는 Lua ReaScript입니다. SWS·ReaPack·ReaImGui 없이 Lua 파일 하나로 실행합니다.

배경색은 내장 로고의 바탕색과 동일한 **#23211A / RGB 35, 33, 26**입니다.

## 설치 및 업데이트

1. 실행 중인 기존 Random Motion 창을 닫습니다.
2. ZIP을 풀고 `Dreamscape_Randomize.lua`를 REAPER의 Scripts 폴더에 복사합니다.
3. **Actions → Show action list → New action → Load ReaScript**에서 해당 파일을 등록합니다.
4. 등록한 스크립트를 실행합니다.

기존 단축키·툴바 연결을 그대로 쓰려면, 새 Lua 파일의 이름을 `Dreamscape_Random_Motion.lua`로 바꿔 기존 설치 경로의 파일을 교체해도 됩니다. 화면과 창 제목은 Randomize로 표시됩니다. 기존 설정과 최근 패턴은 같은 저장 영역을 사용하므로 유지됩니다. 두 버전을 동시에 실행하지 마세요.

## 사용

1. 대상 엔벌로프의 선 또는 패널을 클릭해 **엔벌로프를 선택**합니다. 트랙 선택만으로는 부족합니다.
2. Time selection을 지정합니다. 선택이 없으면 프로젝트 0초부터 마지막 미디어 아이템 끝까지 사용합니다. 활성 테이크가 없는 빈 아이템은 범위 계산에서 제외합니다.
3. 창 위쪽의 트랙명·파라미터명·시간 범위를 확인합니다.
4. 모드·주기·범위를 설정하고 미리보기를 확인합니다.
5. 재생을 정지한 뒤 **Generate automation**을 누릅니다.

Generate는 선택 범위의 기존 포인트를 교체하고, 적용한 설정을 최근 패턴에 보관한 다음 다음 패턴을 준비합니다. 한 번 생성한 결과는 REAPER **Undo 한 단계**로 되돌립니다.

**New pattern**은 미리보기만 바꿉니다. 오른쪽 **Recent patterns**도 설정을 불러오기만 하며 Generate를 눌러야 반영됩니다. 최대 10개의 서로 다른 설정을 저장하고 트랙명으로 표시합니다. 불러온 설정은 현재 선택한 엔벌로프·시간 범위·템포 맵에 적용됩니다.

## 조절 항목

| 항목 | 동작 |
|---|---|
| Step + hold | 다음 주기까지 현재 값을 유지한 뒤 즉시 변경 |
| Linear + hold | Hold 이후 다음 값까지 직선 이동 |
| Smooth + hold | Hold 이후 부드럽게 출발·도착하는 이동 |
| Project BPM | 프로젝트 템포 맵과 선택한 음표 길이를 따름 |
| Custom BPM | 별도 BPM과 음표 길이를 사용 |
| Milliseconds | 1~100,000ms 간격을 직접 지정 |
| Hold | 한 주기 중 값을 유지하는 비율. Step에서는 주기 전체 유지 |
| Timing variation | 주기 변동 폭, 0~90%. ms 모드의 실제 간격은 1~100,000ms로 제한 |
| Min / Max | 엔벌로프 화면 높이의 0~100%. Min ≤ Max |
| Seed | 같은 조건에서 패턴을 재현하는 정수, 1~2,147,483,646 |

첫 주기는 적용 범위의 시작점에서 출발합니다. 박자·마디 경계에 자동 정렬하지 않습니다. Project BPM의 Hold는 각 주기의 실제 경과 시간 비율입니다.

Min/Max는 화면 높이 기준이며 항상 양 끝값에 도달한다는 뜻은 아닙니다. Volume의 0%는 무음, 100%는 REAPER의 현재 볼륨 엔벌로프 최대값입니다. 최대값과 Fader/Amplitude scaling을 반영합니다. FX는 플러그인이 REAPER에 보고한 범위를 사용하므로 화면상의 물리 단위와 선형 비례하지 않을 수 있습니다.

숫자 필드를 클릭해 직접 입력합니다. **Enter**는 적용, **Esc**는 입력 취소, **Tab / Shift+Tab**은 다음·이전 필드로 이동합니다. 입력 중이 아닐 때 Esc는 창을 닫습니다. Ctrl+A, 방향키, Home/End, Backspace/Delete를 지원합니다. 잘못된 입력값은 기존 값을 유지하며 적용을 차단합니다.

## 운영 범위

- 선택한 트랙 엔벌로프 한 개에 적용합니다. Take/Item·Tempo·Playrate·Mute 엔벌로프는 지원하지 않습니다.
- 재생·녹음·일시정지 중에는 생성하지 않습니다. 정지한 뒤 적용합니다.
- 비활성화된 엔벌로프는 활성화한 뒤 사용합니다.
- Automation Item이 적용 범위와 겹치거나 경계에 닿으면 생성하지 않습니다. 겹치지 않는 범위를 선택하거나 `Glue automation items to underlying envelope`를 사용합니다.
- 최대 150,000개의 생성 포인트로 제한합니다. 초과하면 시간 범위를 줄이거나 주기를 늘립니다. Smooth는 한 이동을 16개 선분으로 근사하므로 포인트 수가 많습니다.
- 생성 전에 경계값·입력값·스케일링·대상을 확인합니다. 쓰기 도중 실패하면 원본 엔벌로프 복원을 시도하고 Undo 및 UI 갱신 잠금을 정리합니다. 복원도 실패하면 오류 메시지에 따라 REAPER Undo로 복원합니다.
- 선택 범위 밖의 기존 포인트는 삭제하거나 이동하지 않습니다. **경계를 가로지르는 기존 곡선은 경계 포인트가 추가되면서 범위 밖 인접 구간의 보간이 달라질 수 있습니다.** 원래 곡선을 정확히 유지해야 하면 별도 엔벌로프 또는 기존 포인트 경계에서 작업합니다.
- 각도 래핑, 물리적인 최대 이동 속도·가속도, 플러그인의 단계형 파라미터는 별도로 처리하지 않습니다.

## 검증 및 직접 확인

코드 수정 후 Lua 5.4 모의 호스트에서 **43개 자동 테스트와 GUI 시나리오가 통과**했습니다. 실제 REAPER 호스트에서의 실행·청취 검증은 완료하지 않았으며 실제 운용 환경에서 확인해야 합니다.

직접 확인할 핵심 항목:

1. Randomize 제목, 로고와 배경색, 숫자 입력과 최근 패턴 불러오기.
2. 짧은 Time selection에서 Step / Linear / Smooth 생성 및 Undo.
3. 실제 사용할 FX와 Volume 엔벌로프에서 Min/Max 및 경계 동작.
4. 창을 닫고 다시 실행했을 때 설정·최근 패턴 유지.

`tests`는 개발 검증용이며 실행에 필요하지 않습니다. 테스트 재실행은 tests 폴더에서 `npm install --no-save wasmoon` 후 `node run_tests.cjs`로 진행합니다.

참고: [REAPER ReaScript API](https://www.reaper.fm/sdk/reascript/reascripthelp.html)
