#!/bin/bash
# Mac에서 실행: tutorial/script.json의 장면 테스트를 하나씩 돌리며 시뮬레이터 화면을 녹화한다.
#   결과: /tmp/tut/<test>.mp4 (녹화) + <test>.jsonl (시작·끝·터치 시각) + <test>.recstart (녹화 시작 시각)
#   사용: bash scripts/tutorial-record.sh [testName ...]   (이름을 주면 그 장면만 다시 녹화)
set -uo pipefail
cd "$(dirname "$0")/.."
DEST="platform=iOS Simulator,name=iPhone 16 Pro"
UDID=$(xcrun simctl list devices booted -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print(next(x['udid'] for k in d for x in d[k] if x['state']=='Booted'))")
TESTS=${*:-$(python3 -c "import json;print(' '.join(s['test'] for s in json.load(open('tutorial/script.json'))['scenes'] if s.get('test')))")}

# 깔끔한 상태 표시줄 (9:41, 배터리 가득) · 라이트 모드
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100
xcrun simctl ui "$UDID" appearance light

xcodegen generate -q
xcodebuild build-for-testing -project Board.xcodeproj -scheme Board -destination "$DEST" CODE_SIGNING_ALLOWED=NO -quiet 2>&1 | grep -E "error:" && exit 1

mkdir -p /tmp/tut
for T in $TESTS; do
  echo "▶ $T"
  rm -f /tmp/tut/$T.*
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force /tmp/tut/$T.mp4 2>/tmp/tut/$T.reclog &
  REC=$!
  for i in $(seq 1 50); do grep -q "Recording started" /tmp/tut/$T.reclog 2>/dev/null && break; sleep 0.1; done
  python3 -c "import time;print(time.time())" > /tmp/tut/$T.recstart
  TEST_RUNNER_TUTORIAL_DIR=/tmp/tut xcodebuild test-without-building -project Board.xcodeproj -scheme Board -destination "$DEST" \
    -only-testing:BoardUITests/TutorialTests/$T CODE_SIGNING_ALLOWED=NO -quiet 2>&1 | grep -E "error|failed|Fail" | head -5
  kill -INT $REC; wait $REC 2>/dev/null
  ls -la /tmp/tut/$T.mp4 | awk '{print "  ", $5, "bytes"}'
done
xcrun simctl status_bar "$UDID" clear
echo DONE
