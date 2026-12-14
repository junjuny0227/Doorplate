# 계획 9: 에디터에서 열기

## 목표

포트에서 그 서버의 코드로 바로 간다. 서버 행과 묶음 머리 행의 하위 메뉴에 "Cursor에서 열기"(설정에서 고른 에디터 이름)를 둔다. 지금은 Finder나 터미널을 거쳐 에디터를 다시 열어야 한다.

```
메모리 412 MB
──────────
브라우저에서 열기          localhost:5173
Finder에서 보기
터미널에서 열기
Cursor에서 열기                              ← 새 항목
주소 복사
```

## Global Constraints

- 브랜치는 `feat/open-in-editor`, 버전은 0.7.0이다(새 기능).
- 에디터를 여는 일은 App(`NSWorkspace`)이 한다. Core는 바뀌지 않는다. 외부 명령(`code`, `cursor` CLI)을 실행하지 않고, 폴더를 그 앱으로 여는 요청만 보낸다.
- 에디터 목록과 고르는 규칙은 `DoorplateMenu`의 순수 코드(`EditorApps`)로 두고 테스트한다. 터미널 앱(`TerminalApps`)과 같은 모양이다.
- 새 문구는 `L10n`을 거쳐 네 언어에 같은 키를 둔다. 외부 의존성을 추가하지 않는다.

## 스펙 변경

| 위치 | 변경 |
|---|---|
| 4 | MVP 범위와 동작 목록에 에디터에서 열기 |
| 8.2 | 하위 메뉴 예시와 규칙 |
| 8.3 | 묶음 머리 행의 하위 메뉴 |
| 11 | "에디터" 설정 |

## 결정과 이유

| 결정 | 이유 |
|---|---|
| 기본값은 "자동": 알려진 목록에서 설치된 첫 에디터 | 처음 쓰는 사람도 설정 없이 바로 쓴다. 목록 순서는 VS Code, Cursor, Zed, Windsurf, Sublime Text, JetBrains IDE |
| 설치된 에디터가 없으면 항목을 두지 않는다 | 누를 수 없는 항목은 메뉴만 길게 한다 |
| 고른 에디터가 지워지면 자동으로 돌아간다 | 터미널 앱 설정과 같다 |
| 여는 폴더는 저장소 루트, 없으면 표식 폴더 | 모노레포에서 에디터는 보통 저장소 전체를 연다. 터미널은 명령을 그 패키지에서 치므로 지금처럼 표식 폴더다 |
| 항목 이름에 에디터 이름을 넣는다 | 무엇이 열릴지 누르기 전에 안다 |
| 위치는 "터미널에서 열기" 바로 아래 | 폴더를 여는 항목끼리 모은다 |
| Docker 행에는 두지 않는다 | 컨테이너의 코드는 Compose 폴더와 다를 수 있다. 묶음 머리 행도 앱 묶음만 |
| Xcode는 목록에 넣지 않는다 | 폴더를 열면 프로젝트가 아니라 폴더 창이 되어 웹 서버 저장소에는 맞지 않는다 |

## 파일

- `Packages/DoorplateMenu/Sources/DoorplateMenu/EditorApps.swift`(새 파일), `MenuCommand.swift`(`.openInEditor`), `MenuBuilder.swift`(`editorName`), `SettingsStore.swift`(`editorBundleID`, 기본 빈 문자열 = 자동), `L10n.swift`와 네 언어 문구
- `App/ActionPerformer.swift`, `App/AppDelegate.swift`, `App/SettingsView.swift`
- 테스트: `EditorAppsTests`, `MenuBuilderTests`, `SettingsStoreTests`, `L10nTests`
- README 네 개, 사이트 문구, 수동 점검표

## 작업

1. 이 계획과 스펙을 먼저 커밋한다(문서 PR).
2. `EditorApps`와 테스트: 설치된 것만 순서대로, 자동 선택, 지워진 선택의 대체, 없을 때 nil.
3. 설정: `editorBundleID`와 설정 창의 선택 상자(자동 + 설치된 에디터, 없으면 설명 한 줄).
4. 메뉴: 서버 행과 앱 묶음 머리 행의 항목, `.openInEditor`, 네 언어 문구.
5. App: `ActionPerformer`가 폴더를 에디터로 연다. 폴더가 없으면 지금처럼 알림.
6. README·사이트·수동 점검표.
7. 로컬 검사, Debug 빌드, PR 검사 통과 후 병합, 0.7.0 릴리스.

## 확인

- `swift test --package-path Packages/DoorplateMenu`, `swift test --package-path Packages/DoorplateCore`(변경 없음 확인)
- `swift format lint --strict --recursive Packages App`, `scripts/check-core-imports.sh`
- Debug 빌드
- 실제로 여는 동작: `ActionPerformer`와 같은 `NSWorkspace.open(_:withApplicationAt:)` 호출로 scratch 폴더를 설치된 에디터에 열어 본다(사용자가 화면을 쓰고 있지 않을 때만)

## Review Focus

- Core에 변경이 들어오거나 외부 명령을 실행하면 막는다.
- 에디터가 없을 때 빈 항목이나 누를 수 없는 항목이 생기면 안 된다.
- 터미널에서 열기의 폴더(표식 폴더)가 바뀌면 안 된다.
