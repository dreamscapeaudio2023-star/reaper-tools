# SPAT tools

Dreamscape · Version 1.1.0

ReaVolution(REAPER)에서 SPAT Revolution Send 플러그인(FLUX) 작업을 줄이는 도구입니다. 설치는 [상위 README](../README.md)의 설치 스크립트로 합니다.

## 라우팅 연동 (ReaVolution 패치)

트랙을 우클릭해 **Route selected tracks to Spat Revolution**을 실행하면 기존 동작에 더해 다음 두 가지가 자동으로 됩니다.

- Send 플러그인 **Name**에 원본 트랙 이름이 들어갑니다. 예를 들어 `claudetest`를 라우팅하면 `claudetest tr1 ToSpat` 트랙이 생기고, 플러그인 Name은 `claudetest`가 됩니다.
- 원본 트랙에 색이 있으면 그 색이 **ToSpat 트랙과 플러그인 Color**에 들어갑니다. 멀티버스 폴더는 자식 트랙 색을 먼저 쓰고, 자식 트랙에 색이 없으면 폴더 색을 씁니다.

Name이나 색을 넣지 못한 트랙이 있으면 마지막에 오류 창으로 알려 줍니다.

> 색은 REAPER 안에서만 맞춰집니다. SPAT Revolution은 소스가 룸에 라우팅된 뒤에 플러그인 화면에서 색을 직접 바꿨을 때만 색을 반영하기 때문입니다. Local Audio Path 작업 흐름에서는 스크립트로 이를 대신할 방법이 없습니다.

## Dreamscape_Spat set Send names

이미 만들어 둔 ToSpat 트랙에 Name을 넣을 때 씁니다. 트랙을 선택하고 실행하면 트랙 이름에서 ` tr<숫자>` 앞부분을 Send 플러그인 Name에 넣습니다. Undo 한 번으로 되돌릴 수 있습니다.

## Spat Lanes — Dreamscape_Spat automation lanes

Send 플러그인 파라미터의 Automation 레인을 여러 트랙에 한 번에 표시하는 창입니다. 일반 창으로 쓰거나 Dock에 붙일 수 있습니다. 창 오른쪽 아래의 작은 **Dock** 버튼은 마지막으로 붙였던 도커로 다시 붙입니다. 처음 붙일 때는 화면 오른쪽에 붙은 도커를 찾아서 씁니다.

1. 트랙을 선택합니다. ToSpat 트랙과 원본 트랙 모두 됩니다.
2. 파라미터를 클릭해 체크합니다. 창에 글자를 입력하면 목록이 걸러지고, Esc를 누르면 필터가 지워집니다.
3. 버튼을 누릅니다.
   - **Show**: 체크한 레인을 만들고 표시합니다. Enter 키로도 실행됩니다.
   - **Hide**: 체크한 레인을 숨깁니다. 오토메이션 데이터는 그대로 남습니다.
   - **Show only**: 체크한 레인만 표시하고 나머지는 숨깁니다.
4. 체크 정리 버튼
   - **Tick all**: 지금 보이는 항목을 모두 체크합니다. 필터가 있으면 이름이 **Tick shown**으로 바뀌고, 걸러진 항목만 체크합니다.
   - **Untick all**: 필터와 관계없이 모든 파라미터의 체크를 해제합니다.

체크한 항목, 창 크기, Dock 상태는 다음 실행 때도 유지됩니다.

## Spat Overview — Dreamscape_Spat Send overview

프로젝트의 모든 Send 플러그인을 표로 보여 주는 창입니다.

| 열 | 내용 |
|---|---|
| 색 · Idx · Track · Name | 플러그인 색, Index, 트랙 이름, 플러그인 Name |
| Azi · Dist · Elev | 현재 위치값 (도, m) |
| LAP · Thru | 켜짐 / 꺼짐 |
| Stream Ch | ReaVolution 오디오 스트림 형식 + 플러그인 채널 수 |
| Out | 하드웨어 출력 첫 채널(`HW5`), 마스터 send(`Mst`) |
| Status | 문제 목록 |

Status 열에는 다음 문제가 표시됩니다: Index dup, No name, Name != source, No source, Source muted, Source solo, Muted, Bypassed, Offline, Ch mismatch, Track ch < plugin, LAP off.

스트림이 홀수 채널이고 플러그인이 그보다 1 많은 경우(예: 9ch → 10)는 REAPER 트랙이 짝수 채널만 가지기 때문에 생기는 정상 상태입니다. 이 경우는 Ch mismatch로 표시하지 않습니다.

- **Fix names**: Name을 원본 트랙 이름으로 맞춥니다. 표에서 선택한 행이 있으면 그 행에만, 없으면 전체에 적용합니다.
- **Export report**: 점검 리포트를 `SpatSend_check_날짜_시간.txt`로 저장하고 엽니다. 저장 위치는 프로젝트 폴더이고, 프로젝트를 저장하지 않았으면 바탕화면입니다. 문제 목록은 `[ ]` 체크리스트 형식입니다.
- **Refresh**: 표를 다시 읽습니다.
- 행을 클릭하면 트랙을 선택하고, Cmd 또는 Shift를 누른 채 클릭하면 추가로 선택합니다. 더블클릭하면 플러그인 창이 열립니다.
- 재생·녹음 중에는 자동 새로고침과 Fix names가 멈춥니다.

## 기술 메모

- Send 플러그인의 Name과 Color는 자동화 파라미터가 아니라 VST 상태 데이터에 저장됩니다. 그래서 `TrackFX_Get/SetNamedConfigParm(..., "vst_chunk")`로 읽고 씁니다.
- 문자열 형식은 `int32 LE 길이 + UTF-16LE`입니다. Name은 상태 데이터 끝에서 68바이트 앞에 있는 `10 00 00 00` 표시 바로 앞에 있습니다.
- Color는 상태 데이터 맨 끝 4바이트이고, 바이트 순서는 B G R A입니다.
