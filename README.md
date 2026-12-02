# Dreamscape REAPER Toolbox

Dreamscape의 REAPER 작업 도구 모음입니다. 도구마다 폴더가 따로 있고, 설치 스크립트 하나로 다른 컴퓨터에 한 번에 설치할 수 있습니다.

**사용법 매뉴얼:** [MANUAL.html](MANUAL.html)을 브라우저로 열면 됩니다.

| 도구 | 버전 | 용도 | 안내 |
|---|---|---|---|
| **Randomize** | 1.6.0 | 선택한 트랙 엔벌로프에 랜덤 Automation Item 생성 | [randomize/README.md](randomize/README.md) |
| **SPAT tools** | 1.1.0 | SPAT Revolution Send 플러그인 Name·색 자동 입력, Automation 레인 일괄 표시, Send 개요·점검 | [spat/README.md](spat/README.md) |

## 설치 (새 컴퓨터)

**필요한 것:** REAPER 7 이상. SPAT tools는 SPAT Revolution Send 플러그인(FLUX)이 필요하고, 라우팅 연동 기능은 ReaVolution이 필요합니다.

1. ZIP을 원하는 위치에 풉니다. 설치가 끝나면 이 폴더는 지워도 됩니다.
2. REAPER에서 **Actions → Show action list → New action → Load ReaScript**로 `Dreamscape_Toolbox_Install.lua`를 불러와 실행합니다.
3. 안내 창에서 **OK**를 누릅니다. 설치 스크립트가 하는 일은 다음과 같습니다.
   - 도구 스크립트를 `REAPER 리소스 폴더/Scripts/Dreamscape REAPER Toolbox/`에 복사하고 Action list에 등록합니다.
   - ReaVolution이 있으면 **"Route selected tracks to Spat Revolution"** 스크립트에 Name·색 자동 입력을 추가합니다. 원본은 같은 폴더에 `.bak`으로 남기고, ReaVolution 버전이 달라 적용할 위치를 찾지 못하면 파일을 바꾸지 않습니다.
   - Dreamscape 툴바 아이콘 4개를 `REAPER 리소스 폴더/Data/toolbar_icons/`(150%·200% 폴더 포함)에 복사합니다. 툴바 버튼을 직접 꾸밀 때 REAPER 아이콘 목록에서도 고를 수 있습니다.
   - ReaVolution의 **M / S 버튼이 있는 툴바**를 찾아 그 뒤에 **Randomize · Spat Overview · Spat Lanes** 버튼을 아이콘과 함께 추가합니다. 이미 있는 버튼에는 아이콘만 붙이고, 사용자가 직접 지정한 아이콘은 바꾸지 않습니다. 그 툴바가 없으면 Main toolbar에 추가합니다. `reaper-menu.ini`는 먼저 `reaper-menu.ini.dreamscape-backup`으로 백업합니다.
4. 결과 창을 확인하고 **REAPER를 재시작**하면 툴바 버튼이 나타납니다. 재시작 전에는 툴바를 직접 편집하지 마세요.

설치 스크립트는 여러 번 실행해도 됩니다. 이미 적용된 패치와 버튼은 건너뜁니다. 새 버전으로 업데이트할 때도 같은 방법으로 실행하면 됩니다.

### REAPER 폴더 쓰기 권한 오류

설치 스크립트가 "REAPER cannot write to its own folder"를 표시하면, 터미널에서 안내 창에 나온 명령을 한 번 실행한 뒤 다시 설치합니다. ReaVolution을 `/Applications`에 설치한 경우 흔히 생기는 문제입니다.

```
sudo chown -R $(whoami) "/Applications/ReaVolution"
```

이 문제를 해결하지 않으면 액션 등록, 단축키, 툴바 설정이 저장되지 않습니다.

## 되돌리기

- 라우팅 스크립트: ReaVolution `Routing` 폴더의 `jlp_Send Track Channels to Spat Revolution.lua.bak`에서 `.bak`을 지우고 원래 파일 이름으로 되돌립니다.
- 툴바: REAPER를 종료한 뒤 리소스 폴더의 `reaper-menu.ini.dreamscape-backup` 이름을 `reaper-menu.ini`로 바꿉니다. 툴바에서 우클릭해 버튼만 지워도 됩니다.
- 스크립트: `Scripts/Dreamscape REAPER Toolbox` 폴더를 지우고 Action list에서 해당 항목을 제거합니다.

## 라이브 플레이백 주의

- 라우팅 연동, Name 입력은 실행할 때 한 번만 동작하므로 플레이백에 영향이 없습니다. Name과 색은 플러그인 상태에 저장돼서 도구가 없는 컴퓨터에서 프로젝트를 열어도 유지됩니다.
- **Spat Overview** 창은 공연 중에 닫아 두세요. 재생 중에는 자동 새로고침과 Fix names가 멈추지만, 창을 닫아 두는 것이 가장 안전합니다.
- 플러그인 상태를 다시 쓰는 기능(Fix names, Set Send names)은 공연 중에 실행하지 마세요.

## 폴더 구성

```
Dreamscape_Toolbox_Install.lua   설치 스크립트
icons/                           툴바 아이콘 (toolbar_icons, 생성 스크립트 make_icons.py, 미리보기)
MANUAL.html                      사용법 매뉴얼
randomize/                       Randomize (소스, 문서, 테스트)
spat/                            SPAT Revolution 도구
```

릴리즈 태그는 `도구명-v버전` 형식입니다. 패키지 전체 릴리즈는 `toolbox-v버전`을 씁니다.

## 검증 상태

- **Randomize 1.6.0:** [randomize/README.md](randomize/README.md)의 검증 상태를 따릅니다.
- **SPAT tools 1.1.0:** 개별 스크립트는 REAPER 7.79 + ReaVolution 환경에서 사용자가 직접 확인했습니다. Send 개요의 Export report와 Spat Lanes 1.1.0 변경(Untick all, Dock 위치 기억)은 모의 테스트로만 확인했습니다.
- **설치 스크립트:** 모의 REAPER 환경에서 확인했고, 실제 REAPER에서는 아직 실행하지 않았습니다. 모의 테스트 항목은 스크립트·아이콘 복사와 등록, CRLF 원본에 대한 ReaVolution 패치 결과 일치, 백업, 툴바 탐지와 버튼·아이콘 추가, 사용자 아이콘 보존, 재실행 시 중복 방지입니다.
