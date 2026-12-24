#!/bin/bash
# parts.sh: runs the public Apple silicon app through a reply and lists every program and library it has
# loaded, then asks macOS which Intel programs it recorded. The Intel app's Node comes last, to show what
# a real Intel part looks like in that record.
set -u; FAILED=0; HERE=$(cd "$(dirname "$0")" && pwd)
check(){ if "${@:2}"; then echo "PASS $1"; else echo "FAIL $1"; FAILED=1; fi; }
until_ok(){ local n=$1; shift; for _ in $(seq "$n"); do "$@" >/dev/null 2>&1 && return 0; sleep 2; done; return 1; }
bridge(){ curl -s -m 3 -o /dev/null -w '%{http_code}' http://127.0.0.1:9199/ | grep -q 426; }
noted(){ grep -q "$1" work.log; }
record(){ system_profiler SPLegacySoftwareDataType 2>/dev/null; }
ours(){ record | grep -iE 'comfyui|better-sqlite3'; }
export ANTHROPIC_API_KEY=not-a-real-key ANTHROPIC_AUTH_TOKEN=made-up ANTHROPIC_BASE_URL=http://127.0.0.1:47491 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
sw_vers; uname -m
sudo softwareupdate --install-rosetta --agree-to-license 2>&1 | tail -2; arch -x86_64 /usr/bin/true && echo "Intel programs run here"
DATA="$HOME/Library/Application Support/io.artokun.comfyui-mcp"; APP="/Applications/ComfyUI MCP.app"
hdiutil attach -nobrowse -quiet -mountpoint /tmp/arm old/*mac-apple-silicon.dmg; cp -R "/tmp/arm/ComfyUI MCP.app" /Applications/
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -keyout tls.key -out tls.pem -subj "/CN=localhost" 2>/dev/null
sudo "$(command -v node)" "$HERE/serve.mjs" old tls.pem tls.key > serve.out 2>&1 &
open -a "$APP" --env ANTHROPIC_API_KEY=$ANTHROPIC_API_KEY --env ANTHROPIC_AUTH_TOKEN=$ANTHROPIC_AUTH_TOKEN --env ANTHROPIC_BASE_URL=$ANTHROPIC_BASE_URL --env CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
check "the bridge runs" until_ok 200 bridge
node "$HERE/work.mjs" & WORK=$!; sleep 8; echo "offer 40" > work.ask
# Is the window drawn? Next to a plain page, at once and later, and after its buttons are pressed.
xcrun swiftc -O -o plain "$HERE/plain.swift" && ./plain & sleep 25; screencapture -x shot-window-1.png
bash "$HERE/press.sh" Settings; echo "Settings pressed: $?"; sleep 3; screencapture -x shot-window-2.png
/usr/bin/log show --last 6m --style compact --predicate 'process == "comfyui-mcp-desktop" OR process BEGINSWITH "com.apple.WebKit"' 2>/dev/null | grep -iE "error|fail|crash|terminat|unrespons|denied|Metal" | cut -c1-260 | tail -25
check "the agent is writing a reply" until_ok 45 noted "offer: the reply began"
tree(){ local p; for p in $1; do echo "$p"; tree "$(pgrep -P "$p" | tr '\n' ' ')"; done; }
PIDS=$(tree "$(pgrep -x comfyui-mcp-desktop)"); echo "--- running"; ps -o pid=,comm= -p "$(echo $PIDS | tr ' ' ',')"
for p in $PIDS; do lsof -a -p "$p" -d txt -Fn 2>/dev/null; done | sed -n 's/^n//p' | sort -u | while IFS= read -r f; do a=$(lipo -archs "$f" 2>/dev/null) && echo "$a | $f"; done > parts-loaded.txt
echo "--- loaded"; cat parts-loaded.txt
check "something was loaded" [ "$(wc -l < parts-loaded.txt)" -gt 3 ]
check "every loaded part is for Apple silicon" eval '! grep -vE "^[^|]*arm64" parts-loaded.txt'
echo "--- on disk, not for Apple silicon"; find "$APP" "$DATA" -type f -print0 | xargs -0 file | grep Mach-O | grep -v 'for architecture' | grep -v arm64
check "the whole reply arrived" until_ok 45 noted "offer: the whole reply arrived"
X=$(find "$DATA" -name darwin-x64.node | head -1); N="$APP/Contents/MacOS/comfyui-mcp-node"
"$N" -e 'try{require(process.argv[1]);console.log("loaded")}catch(e){console.log("Apple silicon Node and the Intel file:",e.message.slice(0,300))}' "$X"
sleep 60; echo "--- macOS record after the app, with the Intel file there, and tried"; record > parts-record-1.txt; ours
check "macOS recorded no Intel part of the app" eval '! ours'
screencapture -x shot-app.png
hdiutil attach -nobrowse -quiet -mountpoint /tmp/intel old/*mac-intel.dmg; mkdir -p intel; cp -R "/tmp/intel/ComfyUI MCP.app" intel/
"$PWD/intel/ComfyUI MCP.app/Contents/MacOS/comfyui-mcp-node" -p '"the Intel app’s Node runs as " + process.arch'
sleep 60; echo "--- macOS record after the Intel app's Node"; record > parts-record-2.txt; record | grep -iE 'comfyui|Path:'
check "macOS recorded the Intel app's Node" eval 'ours | grep -q "intel/ComfyUI MCP.app/Contents/MacOS/comfyui-mcp-node"'
screencapture -x shot-intel.png
sudo /usr/bin/log show --last 10m --info --style compact --predicate 'process == "ecosystemagent" AND eventMessage CONTAINS "notification request"' | tail -5
kill $WORK; pkill -x plain; exit $FAILED
