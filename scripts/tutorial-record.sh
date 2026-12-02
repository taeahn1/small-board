#!/bin/bash
# Mac에서 실행: 튜토리얼 장면 테스트를 한 번에 돌리고, 장면마다 시뮬레이터 화면을 녹화한다.
#   테스트가 <test>.ready 를 쓰면 → 녹화 시작 → <test>.go 를 만들어 신호 → 테스트가 <test>.done 을 쓰면 녹화 종료.
#   결과: /tmp/tut/<test>.mp4 + <test>.jsonl(시작·끝·터치 시각) + <test>.recstart(녹화 시작 시각)
#   사용: bash scripts/tutorial-record.sh [testName ...]   (이름을 주면 그 장면만 다시 녹화)
set -uo pipefail
cd "$(dirname "$0")/.."
UDID=$(xcrun simctl list devices booted -j | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print(next(x['udid'] for k in d for x in d[k] if x['state']=='Booted'))")
DEST="id=$UDID"
TESTS=${*:-$(python3 -c "import json;print(' '.join(s['test'] for s in json.load(open('tutorial/script.json'))['scenes'] if s.get('test')))")}

xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100
xcrun simctl ui "$UDID" appearance light
# 키보드 '밀어서 입력' 안내 팝업이 화면을 가리지 않게
xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences KeyboardContinuousPathEnabled -bool false
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true

xcodegen generate -q
xcodebuild build-for-testing -project Board.xcodeproj -scheme Board -destination "$DEST" CODE_SIGNING_ALLOWED=NO -quiet 2>&1 | grep -E "error:" && exit 1

mkdir -p /tmp/tut; for T in $TESTS; do rm -f /tmp/tut/$T.*; done
ONLY=""; for T in $TESTS; do ONLY="$ONLY -only-testing:BoardUITests/TutorialTests/$T"; done
TEST_RUNNER_TUTORIAL_DIR=/tmp/tut xcodebuild test-without-building -project Board.xcodeproj -scheme Board -destination "$DEST" \
  $ONLY CODE_SIGNING_ALLOWED=NO -quiet > /tmp/tut/xcodebuild.log 2>&1 &
XB=$!

# 녹화 담당: ready가 생긴 장면부터 차례로
python3 - "$UDID" $TESTS <<'PY'
import os, subprocess, sys, time
udid, tests = sys.argv[1], set(sys.argv[2:])
d = "/tmp/tut"; done = set()
while len(done) < len(tests):
    ready = [t for t in tests - done if os.path.exists(f"{d}/{t}.ready")]
    if not ready:
        if subprocess.run(["pgrep", "-f", "test-without-building"], capture_output=True).returncode != 0: break
        time.sleep(0.1); continue
    t = ready[0]
    log = open(f"{d}/{t}.reclog", "w")
    rec = subprocess.Popen(["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--force", f"{d}/{t}.mp4"], stderr=log, stdout=log)
    for _ in range(100):
        if "Recording started" in open(f"{d}/{t}.reclog").read(): break
        time.sleep(0.05)
    open(f"{d}/{t}.recstart", "w").write(str(time.time()))
    open(f"{d}/{t}.go", "w").close()
    for _ in range(1200):
        if os.path.exists(f"{d}/{t}.done"): break
        time.sleep(0.1)
    time.sleep(0.3)
    rec.send_signal(2)
    try: rec.wait(timeout=20)
    except subprocess.TimeoutExpired: rec.kill()
    done.add(t)
    print(f"  ✓ {t}  {os.path.getsize(f'{d}/{t}.mp4')} bytes", flush=True)
PY
wait $XB
grep -E "error|failed" /tmp/tut/xcodebuild.log | head -20
xcrun simctl status_bar "$UDID" clear
echo DONE
