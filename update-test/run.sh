#!/bin/bash
# run.sh <mac|windows|appimage|deb> <old version> <new version> <pass|refuse>
# Installs the public app, presses Update, and checks what is installed and running afterwards.
# "refuse": the files carry another version's signature, so the app must keep the old version.
set -u; K=$1 OLD=$2 NEW=$3 WANT=$4; HERE=$(cd "$(dirname "$0")" && pwd); FAILED=0
export ANTHROPIC_API_KEY=not-a-real-key ANTHROPIC_AUTH_TOKEN=made-up   # so that the bridge starts
export ANTHROPIC_BASE_URL=http://127.0.0.1:47491 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1   # messages go to work.mjs, never out
until_ok(){ local n=$1; shift; for _ in $(seq "$n"); do "$@" >/dev/null 2>&1 && return 0; sleep 2; done; return 1; }
check(){ if "${@:2}"; then echo "PASS $1"; else echo "FAIL $1"; FAILED=1; fi; }
bridge(){ curl -s -m 3 -o /dev/null -w '%{http_code}' http://127.0.0.1:9199/ | grep -q 426; }
shot(){ case $K in mac) screencapture -x "shot-$1.png";; appimage|deb) import -window root "shot-$1.png";;
  windows) powershell -NoProfile -Command "Add-Type -AssemblyName System.Drawing,UIAutomationClient,UIAutomationTypes; \$A=[Windows.Automation.AutomationElement]; \$p=(Get-Process comfyui-mcp-desktop | Select -First 1).Id
    \$w=\$A::RootElement.FindFirst('Children',(New-Object Windows.Automation.PropertyCondition(\$A::ProcessIdProperty,\$p))).Current.BoundingRectangle
    \$i=New-Object Drawing.Bitmap ([int]\$w.Width),([int]\$w.Height); [Drawing.Graphics]::FromImage(\$i).CopyFromScreen([int]\$w.X,[int]\$w.Y,0,0,\$i.Size); \$i.Save((Join-Path (Get-Location) 'shot-$1.png'))";; esac; true; }
# The Windows installer starts the app through the desktop, which only knows the person's own settings.
[ $K = windows ] && powershell -NoProfile -Command '"ANTHROPIC_API_KEY","ANTHROPIC_AUTH_TOKEN","ANTHROPIC_BASE_URL","CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC" | % { [Environment]::SetEnvironmentVariable($_, [Environment]::GetEnvironmentVariable($_), "User") }'
case $K in
mac) DATA="$HOME/Library/Application Support/io.artokun.comfyui-mcp"; APP="/Applications/ComfyUI MCP.app"
  hdiutil attach -nobrowse -quiet -mountpoint /tmp/dmg old/*mac-apple-silicon.dmg; cp -R "/tmp/dmg/ComfyUI MCP.app" /Applications/; hdiutil detach -quiet /tmp/dmg
  start(){ "$APP/Contents/MacOS/comfyui-mcp-desktop" > app.log 2>&1 & }
  version(){ plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist"; }
  genuine(){ codesign --verify --deep --strict "$APP" && spctl -a "$APP"; } ;;
windows) DATA="$LOCALAPPDATA/io.artokun.comfyui-mcp"; APP="$LOCALAPPDATA/ComfyUI MCP"
  powershell -NoProfile -Command 'Start-Process (Get-Item old/*windows-setup.exe).FullName -ArgumentList /S -Wait'
  start(){ "$APP/comfyui-mcp-desktop.exe" > app.log 2>&1 & }
  version(){ powershell -NoProfile -Command '(Get-Item "$env:LOCALAPPDATA/ComfyUI MCP/comfyui-mcp-desktop.exe").VersionInfo.ProductVersion' | tr -d '\r'; }
  genuine(){ [ "$(powershell -NoProfile -Command '(Get-AuthenticodeSignature "$env:LOCALAPPDATA/ComfyUI MCP/comfyui-mcp-desktop.exe").Status' | tr -d '\r')" = Valid ]; } ;;
appimage) DATA="$HOME/.local/share/io.artokun.comfyui-mcp"; APP="$PWD/ComfyUI-MCP.AppImage"; cp old/*linux.AppImage "$APP"; chmod +x "$APP"
  start(){ "$APP" > app.log 2>&1 & }
  sum(){ sha256sum "$1" | cut -d' ' -f1; }
  version(){ for v in "$OLD:old" "$NEW:files"; do [ "$(sum "$APP")" = "$(sum ${v#*:}/*linux.AppImage)" ] && echo "${v%:*}"; done; }
  genuine(){ [ -x "$APP" ]; } ;;
deb) DATA="$HOME/.local/share/io.artokun.comfyui-mcp"; sudo apt-get install -y "$PWD"/old/*ubuntu.deb >/dev/null
  start(){ comfyui-mcp-desktop > app.log 2>&1 & }
  version(){ dpkg-query -W -f '${Version}' "$(dpkg-deb -f old/*ubuntu.deb Package)"; }
  genuine(){ dpkg --verify "$(dpkg-deb -f old/*ubuntu.deb Package)"; } ;;
esac
# What starts at login: the whole entry, and the program it names. With an administrator's rights, as
# here, Windows keeps it for the whole computer, otherwise for the person.
login_item(){ case $K in
  mac) plutil -extract ProgramArguments json -o - "$(grep -l comfyui-mcp-desktop "$HOME"/Library/LaunchAgents/*.plist | head -1)";;
  windows) powershell -NoProfile -Command '("HKLM","HKCU" | % { Get-ItemProperty ($_ + ":\Software\Microsoft\Windows\CurrentVersion\Run") }).PSObject.Properties | ? { $_.Value -like "*comfyui-mcp-desktop*" } | % { $_.Value }' | tr -d '\r';;
  *) grep -h '^Exec=' "$HOME"/.config/autostart/*.desktop | head -1;; esac; } 2>/dev/null
login_program(){ case $K in mac) login_item | python3 -c 'import json,sys;print(json.load(sys.stdin)[0])';; windows) login_item | sed -E 's/^"?(.*\.exe).*/\1/';; *) login_item | sed -E 's/^Exec=//; s/ --hidden$//; s/^"(.*)"$/\1/';; esac; }
has_login(){ [ -n "$(login_item)" ] && [ -e "$(login_program)" ]; }
apps(){ case $K in windows) powershell -NoProfile -Command '@(Get-Process comfyui-mcp-desktop -EA SilentlyContinue).Count' | tr -d '\r';; mac) pgrep -x comfyui-mcp-desktop | wc -l | tr -d ' ';; *) ps -eo stat=,comm= | grep -v '^Z' | grep -c 'comfyui-mcp-des';; esac; }
one_app(){ [ "$(apps)" = 1 ]; }; no_app(){ [ "$(apps)" = 0 ]; }
OTHER=http://192.0.2.7:8188   # an address nobody has, added by hand: does it survive?
mkdir -p "$DATA"; echo "{\"places\":[\"$OTHER\"]}" > "$DATA/settings.json"
check "the public $OLD is installed" [ "$(version)" = "$OLD" ]
start
check "the bridge runs" until_ok 200 bridge
before=$(cat "$DATA/agent.pid"); sleep 5
check "the app asked for an update" until_ok 60 grep -q '200 .*/desktop-latest/latest.json' served.log
press(){ until_ok 30 bash "$HERE/press.sh" "$1" || { bash "$HERE/press.sh" "$1"; return 1; }; }
noted(){ grep -q "$1" work.log; }
node "$HERE/work.mjs" & WORK=$!
sleep 8; echo "offer 40" > work.ask
check "the agent is writing a reply" until_ok 45 noted "offer: the reply began"
check "Settings opens" press Settings; sleep 1
check "Start when I log in is switched on" press "Start when I log in"; sleep 2; shot before
check "the login item is there" has_login; login_before=$(login_item); echo "login item: $login_before"
cp "$DATA/settings.json" settings-before.json; check "the added address is in the settings" grep -q "$OTHER" settings-before.json
check "one app runs" one_app
check "a reply isn't cut off while an update is offered" until_ok 45 noted "offer: the whole reply arrived"
check "the bridge wasn't restarted meanwhile" [ "$(cat "$DATA/agent.pid")" = "$before" ]
echo "press 40" > work.ask
check "the agent is writing another reply" until_ok 45 noted "press: the reply began"
update(){ bash "$HERE/press.sh" Update || { bash "$HERE/press.sh" Settings; sleep 1; bash "$HERE/press.sh" Update; }; }
check "Update is pressed" until_ok 15 update; shot pressed
if [ "$WANT" = pass ]; then
  is_new(){ [ "$(version)" = "$NEW" ]; }; back(){ bridge && [ "$(cat "$DATA/agent.pid")" != "$before" ]; }
  check "$NEW is installed" until_ok 120 is_new
  check "the app started again with a new bridge process" until_ok 90 back
  sleep 100 # a bad start would be undone by now
  check "$NEW is still there" is_new; check "the bridge still runs" bridge; check "the installed app is intact and signed" genuine
  check "one app runs after the update" one_app
  check "the login item is unchanged" [ "$(login_item)" = "$login_before" ]; check "the login item's program exists" has_login
  echo "settings before and after:"; cat settings-before.json; echo; cat "$DATA/settings.json"; echo
  check "the added address survived" grep -q "$OTHER" "$DATA/settings.json"
  start; sleep 8; check "opening it again starts no second app" one_app
  check "Home opens in $NEW" press Home; sleep 1; shot home-after
  check "Settings opens in $NEW" press Settings; sleep 2; shot settings-after
  check "ComfyUI opens in $NEW" press ComfyUI; sleep 2; shot places-after
  press Settings; check "Quit is pressed" press Quit
  check "the app is gone" until_ok 15 no_app; check "the bridge is gone" until_ok 15 eval '! bridge'
  # As at login: the program and arguments the entry names.
  "$(login_program)" --hidden > app-login.log 2>&1 &
  check "the login item starts the app and the bridge" until_ok 90 bridge; check "one app runs after login" one_app; check "it is $NEW" is_new
else
  check "the app says the update didn't install" until_ok 90 grep -q "The app update didn't install" "$DATA/agent.log"
  check "$OLD is still installed" [ "$(version)" = "$OLD" ]; check "the bridge still runs" bridge
fi
if [ "$WANT" = pass ]; then # 0.1.0 stops the agent at once to install, so this can't make the job fail
  if noted "press: the whole reply arrived"; then echo "NOTE the reply arrived whole when Update was pressed"; else echo "KNOWN LIMIT the reply was cut off when Update was pressed"; fi
else check "a reply isn't cut off when Update is pressed" until_ok 45 noted "press: the whole reply arrived"; fi
shot after; kill $WORK; cat served.log work.log; grep '^\[app\]' "$DATA/agent.log" | grep -viE 'token|pair' || true; cmp settings-before.json "$DATA/settings.json" && echo "settings unchanged"
exit $FAILED
