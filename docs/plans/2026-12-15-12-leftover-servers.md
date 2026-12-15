# 계획 12: 에이전트가 남긴 서버

## 목표

코딩 에이전트(Claude Code, Codex, Hermes)가 띄운 개발 서버는 세션이 끝나도 launchd 밑으로 떨어져 계속 돈다. 사용자는 그 포트가 왜 열려 있는지 모르고, 다음 `npm run dev`가 3001에 뜬다. 메뉴가 이런 서버를 따로 모아 보여 주고 한 번에 정리한다.

```
실행 중 · 4
● 3000  nulli-api · main                 node ▸
● 5173  nulli-admin                      vite ▸
──────────
에이전트가 남긴 서버
● 38411 app · 3일째                       app ▸   (하위 메뉴 맨 위: "Hermes가 띄움 · 세션 끝남")
● 4000  api                              node ▸
정리(2개)                                       (빨간 글자, 확인 창)
──────────
Docker
…
```

## Global Constraints

- 브랜치는 `feat/leftover-servers`, 버전은 0.10.0이다(새 기능, 분류 규칙 추가).
- 포트에 접속하지 않고 외부 명령을 실행하지 않는다. 프로세스 정보는 지금처럼 libproc와 `KERN_PROCARGS2`로만 읽는다.
- 환경 변수는 아래 표의 키가 있는지만 본다. 값은 `CLAUDE_PID`만 읽고, 다른 변수(토큰이 들어 있을 수 있다)의 값은 읽지도 저장하지도 않는다.
- 판단(표식 해석, 주인 에이전트가 살아 있는지)은 순수 함수로 두고 테스트한다.
- 새 설정은 없다. 메뉴 막대 아이콘(숫자, 주황 점)은 바꾸지 않는다.

## 스펙 변경

| 위치 | 변경 |
|---|---|
| 4 | MVP 범위에 18번 |
| 6.5 | `list_servers`에 `startedBy`, `leftover` |
| 7.3 | 에이전트 표식(환경 변수) 읽기 |
| 7.6 | 남은 서버 판정과 `ServerEntry.launchedBy` |
| 8 | 시안에 구역 |
| 8.4(새 절) | 남은 서버 구역, 정리, 정보 줄 |
| 8.2 | 하위 메뉴 정보 줄 "<에이전트>가 띄움" |
| 9 | 정리 확인 창(9번) |

## 결정과 이유

| 결정 | 이유 |
|---|---|
| 에이전트가 띄웠는지는 환경 변수 표식으로 안다 | 세션이 끝나 부모가 launchd로 바뀌면 계보가 사라진다. 환경 변수는 프로세스가 시작될 때 정해져 그대로 남는다. 계보만 보면 `brew services`나 사용자가 `nohup`으로 띄운 서버와 구별할 수 없다 |
| 표식: `CLAUDECODE`·`CLAUDE_CODE_SESSION_ID` → Claude Code, `CODEX_SESSION_ID`·`CODEX_THREAD_ID` → Codex, `HERMES_SESSION_ID` → Hermes. 여럿이면 이 순서 | 2026-12-15 이 기기에서 각 에이전트가 실행한 셸의 환경으로 확인한 키다. Claude Code를 Hermes가 띄우면 둘 다 있으므로 안쪽 에이전트(먼저 적은 쪽)를 쓴다. 확인하지 않은 에이전트(Gemini CLI, OpenCode)는 넣지 않는다 |
| 주인이 살아 있다: 조상 중에 코딩 에이전트 프로세스(계획 10의 규칙)가 있거나, `CLAUDE_PID`의 프로세스가 코딩 에이전트다 | 세션 안에서 `nohup`으로 띄운 서버도 Claude Code는 `CLAUDE_PID`로 주인을 찾는다. pid가 재사용됐을 수 있으므로 그 프로세스가 에이전트인지도 본다 |
| 남은 서버 = 표식이 있고 주인이 살아 있지 않은 앱 구역 서버 | 개발 도구·다른 앱·시스템·컨테이너는 대상이 아니다 |
| Core는 `ServerEntry.launchedBy`(에이전트 이름, 주인 생존)만 채우고, 남은 서버는 `apps`에 그대로 둔다. 구역을 나누는 것은 메뉴다 | Snapshot 모양과 메뉴바 숫자가 그대로이고, 이전 fixture와 골든이 바뀌지 않는다(선택 필드라 nil이면 인코딩에 나오지 않는다) |
| 메뉴: 앱 구역 아래 "에이전트가 남긴 서버" 구역, 행은 묶지 않고 포트 순, 끝에 빨간 "정리(N개)" | 사용자 선택(따로 모음). 확인 창은 묶음 전부 종료와 같다 |
| 주인이 살아 있는 서버는 하위 메뉴 정보 줄에만 "Claude Code가 띄움" | 사용자 선택. 행 폭을 흔들지 않는다 |
| 메뉴 막대 아이콘은 그대로 | 사용자 선택 |
| MCP `list_servers`에 `startedBy`, `leftover` | 에이전트도 다른 세션이 남긴 서버를 알고 사용자에게 정리를 권할 수 있다. 끄는 규칙(자기 자손만)은 그대로라 남은 서버는 에이전트가 끌 수 없다 |
| 계보 판정(`AgentLineage`)을 Core로 옮긴다 | MCP와 메뉴가 같은 규칙을 쓴다 |

## 파일

- Core: `Model/Records.swift`(`ProcessRecord.agent`, `agentPID`), `Model/Entry.swift`(`AgentLaunch`, `launchedBy`), `System/ProcessArguments.swift`(표식), `System/LibprocProcessSource.swift`, `Classify/AgentLineage.swift`(MCP에서 옮김), `Snapshot/AgentOwnership.swift`(새), `Snapshot/Scanner.swift`
- Core 테스트: `ProcessArgumentsTests`/`SystemSourceTests`, `AgentOwnershipTests`, 시나리오 `agent-leftover.json`과 골든
- MCP: `ServerTools.swift`와 테스트
- Menu: `MenuBuilder.swift`, `MenuCommand.swift`, `StopCoordinator.swift`, `L10n.swift`, 네 언어 문구, 테스트
- App: `ActionPerformer.swift`, `AlertStopPrompter.swift`
- README 네 개, 사이트 문구, 수동 점검표

## 작업

1. 이 계획과 스펙을 먼저 커밋한다(문서 PR).
2. `AgentLineage`를 Core로 옮긴다(동작 변화 없음).
3. 표식 해석: `KERN_PROCARGS2`의 인자 뒤 환경 문자열에서 표의 키만 본다. 테스트는 만든 버퍼로 한다(토큰 값이 결과에 들어가지 않는지 포함).
4. `AgentOwnership`: 기록과 부모 표로 `launchedBy`를 채운다. 살아 있는 조상, `CLAUDE_PID`, 둘 다 없음, 부모 순환, 앱 구역 밖을 테스트한다. Scanner에 연결하고 시나리오 fixture를 추가한다.
5. MCP 필드.
6. 메뉴 구역, 정보 줄, 정리 명령과 확인 창, 네 언어.
7. 문서와 실제 확인: 지금 남아 있는 38411(Hermes 세션이 남긴 서버)이 구역에 나오는지 스캔으로 본다. 직접 띄운 테스트 서버(8796, 부모를 launchd로 떼어 냄, `HERMES_SESSION_ID` 있음)로 정리 흐름을 확인한다.

## 확인

- `swift test`(Core, Menu), `swift format lint --strict`, `check-core-imports.sh`, Debug 빌드
- `doorplate-scan`: 38411의 `launchedBy`가 `Hermes`, 주인 없음. 3000(Hermes 게이트웨이 아래)은 주인 있음
- 메뉴 화면은 사용자가 쓰고 있을 수 있어 직접 조작하지 않을 수 있다. 그 경우 미확인으로 적는다

## Review Focus

- 환경 변수 값이 어디에도 저장·출력되지 않는가(`CLAUDE_PID` 숫자 제외)
- 사용자가 직접 띄운 서버가 남은 서버로 잘못 들어갈 경로가 있는가(표식이 상속된 터미널 등)
- 정리 확인 창의 대상이 종료할 수 있는 행만인가
