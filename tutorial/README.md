# Crew 튜토리얼 영상

실제 앱을 UI 테스트로 조작해 녹화하고, Gemini 목소리로 내레이션을 입혀 자동으로 만드는 영상이다.
**앱이 바뀌면 바뀐 장면만 다시 만들면 된다.**

결과: `tutorial/out/crew-tutorial.mp4` (1920×1080, 30fps) + `tutorial/out/chapters.txt` (유튜브 챕터)

## 구성

| 파일 | 역할 |
|---|---|
| `script.json` | **대본.** 장면 순서 · 제목 · 내레이션 · 어떤 테스트가 화면을 움직이는지. 목소리(`voice`)와 말투(`style`)도 여기서 |
| `BoardUITests/TutorialTests.swift` | 장면마다 앱을 실제로 조작하는 테스트 (`testTutorial…`). 탭 위치와 시각을 기록해 영상에 터치 표시를 그린다 |
| `scripts/tutorial-record.sh` | (Mac) 테스트를 돌리며 장면마다 시뮬레이터 화면 녹화 |
| `tutorial/tts.py` | Gemini TTS (키는 바탕화면 `gemini_api_key.txt`, 저장소에 없음) |
| `tutorial/make.py` | 내레이션 생성 · 녹화 가져오기 · 합성 |

## 앱이 바뀌었을 때

```bash
# 1) 클라우드 맥 켜기 (PLAYBOOK.md 참고) 후, 바뀐 장면만 다시 녹화
ssh mac 'cd ~/work/board && git pull && bash scripts/tutorial-record.sh testTutorialTracks testTutorialLounge'

# 2) PC에서: 녹화 가져오고, 그 장면만 다시 합성해서 전체 영상 갱신
python tutorial/make.py fetch
python tutorial/make.py build tracks lounge
```

- **내레이션만 고칠 때**: `script.json`의 문장을 고치고 `python tutorial/make.py voice` → `build <장면id>`.
  바뀐 문장만 다시 생성된다(나머지는 캐시).
- **새 기능 장면 추가**: `script.json`에 장면을 넣고(`test` 이름 지정), `TutorialTests.swift`에 같은 이름의 메서드를 만든다.
  메서드는 `start()`로 시작해 `end()`로 끝내고, 조작은 `tap` · `tapCircle` · `longPress` · `swipe` · `scroll` · `type` 도우미를 쓴다
  (그래야 터치 표시가 그려진다).
- **목소리 바꾸기**: `script.json`의 `voice` (예: `Kore`, `Aoede`, `Leda`, `Charon`) → `voice` → `build`.
- **디자인**: `make.py` 맨 위 `디자인` 구역 (배경색 · 폰 크기 · 글꼴 크기 · 강조색).

## 알아 둘 점

- 녹화는 데모 데이터(`-demo`)로 하므로 실제 사용자 데이터가 영상에 나오지 않는다.
- 상태 표시줄은 9:41 · 배터리 가득으로 고정, 키보드 ‘밀어서 입력’ 안내는 꺼서 녹화한다.
- 장면 하나 합성은 대략 실제 길이의 2배 시간, 장면들은 동시에 합성된다.
