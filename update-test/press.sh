#!/bin/bash
# press.sh <button name>: presses a button in the app's window the way a screen reader would. Fails when it isn't there.
case "$(uname)" in
Darwin) [ -x ./press-mac ] || xcrun swiftc -O -o press-mac "$(dirname "$0")/press.swift" || exit 1
  ./press-mac "$(pgrep -x comfyui-mcp-desktop | head -1)" "$1" ;;
Linux) /usr/bin/python3 - "$1" <<'P'
import sys, gi
gi.require_version("Atspi", "2.0"); from gi.repository import Atspi
def walk(n, depth=0):
    if n is None or depth > 40: return False
    try:
        if n.get_name() == sys.argv[1] and n.get_role_name() in ("push button", "button", "page tab", "check box"):
            a = n.get_action_iface()
            if a and a.get_n_actions(): return a.do_action(0)
        return any(walk(n.get_child_at_index(i), depth + 1) for i in range(n.get_child_count()))
    except Exception: return False
sys.exit(0 if walk(Atspi.get_desktop(0)) else 1)
P
;;
*) powershell -NoProfile -Command '
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$A=[Windows.Automation.AutomationElement]; $p=(Get-Process comfyui-mcp-desktop -EA Stop | Select -First 1).Id
$w=$A::RootElement.FindAll("Children",(New-Object Windows.Automation.PropertyCondition($A::ProcessIdProperty,$p)))
foreach($x in $w){ $all=$x.FindAll("Descendants",(New-Object Windows.Automation.PropertyCondition($A::NameProperty,"'"$1"'")))
 foreach($e in $all){ $q=$null   # words beside a button can have the same name
  if($e.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern,[ref]$q)){ $q.Invoke(); exit 0 }
  if($e.TryGetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern,[ref]$q)){ $q.Select(); exit 0 }
  if($e.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern,[ref]$q)){ $q.Toggle(); exit 0 } } }
exit 1' ;;
esac
