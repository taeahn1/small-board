#!/bin/bash
# Local (Windows) loop: push code to mac, build+screenshot, pull PNGs into ./shots
cd "$(dirname "$0")/.."
mkdir -p shots
tar czf - Board BoardWidgets BoardUITests project.yml scripts | ssh mac 'mkdir -p ~/work/board && cd ~/work/board && rm -rf Board BoardWidgets BoardUITests && tar xzf - && ONLY='"$1"' bash scripts/shots.sh' 2>&1 | tail -60
rm -f shots/*.png
ssh mac 'cd /tmp/shots && tar czf - *.png 2>/dev/null' | tar xzf - -C shots 2>/dev/null
ls shots
