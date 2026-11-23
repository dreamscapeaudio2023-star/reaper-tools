# Randomize

Dreamscape · Version 1.5.0

선택한 REAPER 트랙의 FX·Pan·Width·Volume 엔벌로프에 랜덤 Automation Item을 생성하는 Lua ReaScript입니다. SWS·ReaPack·ReaImGui 없이 Lua 파일 하나로 실행합니다.

배경색은 내장 로고의 바탕색과 동일한 **#23211A / RGB 35, 33, 26**입니다.

## 설치 및 업데이트

1. 실행 중인 기존 Randomize 또는 Random Motion 창을 닫습니다.
2. ZIP을 풀고 `Dreamscape_Randomize.lua`를 REAPER의 Scripts 폴더에 복사합니다.
3. **Actions → Show action list → New action → Load ReaScript**에서 해당 파일을 등록합니다.
4. 등록한 스크립트를 실행합니다.

기존 단축키·툴바 연결을 그대로 쓰려면, 새 Lua 파일의 이름을 `Dreamscape_Random_Motion.lua`로 바꿔 기존 설치 경로의 파일을 교체해도 됩니다. 화면과 창 제목은 Randomize로 표시됩니다. 기존 설정과 최근 패턴은 같은 저장 영역을 사용하므로 유지됩니다. 두 버전을 동시에 실행하지 마세요.

## 사용

1. 대상 엔벌로프의 선 또는 패널을 클릭해 **엔벌로프를 선택**합니다. 트랙 선택만으로는 부족합니다.
2. Time selection을 지정합니다. 선택이 없으면 프로젝트 0초부터 마지막 미디어 아이템 끝까지 사용합니다. 활성 테이크가 없는 빈 아이템은 범위 계산에서 제외합니다.
3. 창 위쪽의 트랙명·파라미터명·시간 범위를 확인합니다.
4. 모드·주기·범위를 설정하고 미리보기를 확인합니다.
5. 재생을 정지한 뒤 **Generate automation item**을 누릅니다.

Generate는 선택 범위의 시작 위치와 길이에 맞춰 **독립 Automation Item 하나**를 만듭니다. 범위 안의 기존 일반 엔벌로프 포인트는 REAPER의 아이템 변환 기능으로 수집한 뒤 랜덤 패턴으로 교체합니다. 생성된 아이템은 선택된 상태가 되며 전체 작업을 **Undo 한 번**으로 되돌릴 수 있습니다.

### Amplitude와 패턴 위상 조절

생성된 Automation Item의 아래쪽 이름 영역을 더블클릭해 **Automation Item Properties**를 엽니다.

| 속성 | 용도 | 생성 직후 |
|---|---|---|
| Amplitude | 패턴의 변화 폭 조절 | 100% |
| Baseline | 패턴의 기준 높이 조절 | 0 |
| Start offset | 아이템 위치를 유지하면서 내부 랜덤 패턴의 시작점을 이동 | 0초 |
| Play rate | 패턴 재생 속도 조절 | 1.0 |
| Loop | 시작 오프셋을 이동하거나 아이템 길이를 늘릴 때 패턴 반복 | 켜짐 |

랜덤 패턴의 시간 방향 위상을 바꾸려면 **Start offset**을 조절합니다. 예를 들어 길이가 8초인 패턴을 2초 오프셋으로 바꾸면 패턴의 1/4 지점부터 시작합니다. Properties의 **LFO Phase**는 LFO 생성 설정이므로 기존 랜덤 패턴의 오프셋과 구분합니다. 랜덤 패턴을 유지하려면 LFO를 새로 생성하지 않고 Start offset을 사용하세요.

각 Generate는 새 소스를 사용하므로 이전에 생성한 다른 아이템의 패턴을 공유하거나 수정하지 않습니다. REAPER에서 나중에 pooled copy를 만들면 그 복사본 사이에는 REAPER의 풀링 규칙이 적용됩니다.

같은 범위에 이미 Automation Item이 있으면 Generate가 비활성화됩니다. **Undo로 방금 만든 아이템을 되돌린 뒤 다시 생성**하거나, 기존 아이템을 이동·삭제하거나, 빈 범위를 선택하세요. 기존 아이템의 Amplitude·오프셋 편집을 임의로 덮어쓰지 않습니다. 서로 겹치지 않고 경계만 맞닿는 아이템은 생성할 수 있습니다.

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
- 기존 Automation Item과 시간이 겹치면 생성하지 않습니다. 경계만 맞닿는 범위는 허용합니다. 미리보기와 최근 패턴 불러오기는 계속 사용할 수 있습니다.
- 최대 150,000개의 생성 포인트로 제한합니다. 초과하면 시간 범위를 줄이거나 주기를 늘립니다. Smooth는 한 이동을 16개 선분으로 근사하므로 포인트 수가 많습니다.
- 생성 전에 입력값·스케일링·대상·겹치는 아이템을 확인합니다. 쓰기 도중 실패하면 원본 엔벌로프 복원을 시도하고 Undo 및 UI 갱신 잠금을 정리합니다. 복원도 실패하면 오류 메시지에 따라 REAPER Undo로 복원합니다.
- 범위 밖 포인트를 스크립트가 직접 삭제하거나 이동하지 않습니다. 아이템과 바탕 엔벌로프의 경계 연결은 REAPER의 Automation Item 연결 설정을 따릅니다. 범위 안 기존 일반 포인트는 생성 결과로 교체되므로 필요하면 Undo로 복원하세요.
- 각도 래핑, 물리적인 최대 이동 속도·가속도, 플러그인의 단계형 파라미터는 별도로 처리하지 않습니다.

## 검증 및 사용자 확인

1.5.0은 API 문서 대조, 코드 검토, 문법·패키지 정적 검사를 수행했습니다. 요청에 따라 **자동 테스트와 실제 REAPER 실행 테스트는 수행하지 않았습니다.** `tests/test_result.json`은 미실행 상태를 기록합니다. `test_result_v1.4.0.json`은 이전 버전의 기록이며 1.5.0 통과 결과가 아닙니다.

직접 확인할 항목:

1. 프로젝트 0초가 아닌 곳에서 시간 선택 → Generate → 같은 위치·길이의 Automation Item 하나 생성.
2. Step / Linear / Smooth의 미리보기와 아이템 포인트 일치.
3. 아이템 속성의 Amplitude·Baseline·Start offset 조절 및 Loop 동작.
4. 생성 Undo 후 기존 일반 포인트와 주변 아이템 복원.
5. 기존 아이템과 겹치는 생성 차단, 경계가 맞닿는 생성 허용.
6. FX·Pan·Width·Volume, 템포 변경 구간에서 생성과 오프셋 동작.

`tests`는 개발용이며 실행에 필요하지 않습니다. 모의 테스트를 실행하려면 tests 폴더에서 `npm install --no-save wasmoon` 후 `node run_tests.cjs`를 실행합니다.

참고: [REAPER ReaScript API](https://www.reaper.fm/sdk/reascript/reascripthelp.html), [REAPER User Guide](https://www.reaper.fm/userguide.php)
