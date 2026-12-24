// press <pid> <name>: presses the button with that name. Lists what it found when there is none.
import ApplicationServices
import Foundation
let app = AXUIElementCreateApplication(pid_t(CommandLine.arguments[1])!), want = CommandLine.arguments[2]
func get(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, a as CFString, &v); return v }
func text(_ e: AXUIElement) -> String {
  let own = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].compactMap { get(e, $0) as? String }.filter { !$0.isEmpty }
  return own.first ?? ((get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []).map(text).joined()
}
var seen: [String] = []
func walk(_ e: AXUIElement, _ depth: Int) -> Bool {
  let role = get(e, kAXRoleAttribute) as? String ?? "?"
  if ["AXButton", "AXRadioButton", "AXTab", "AXCheckBox"].contains(role) {
    let name = text(e); seen.append("\(role) \(name)")
    if name == want { return AXUIElementPerformAction(e, kAXPressAction as CFString) == .success }
  }
  return depth < 40 && ((get(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []).contains { walk($0, depth + 1) }
}
let windows = (get(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
if windows.contains(where: { walk($0, 0) }) { print("pressed"); exit(0) }
print("trusted \(AXIsProcessTrusted()), windows \(windows.count), saw \(seen)"); exit(1)
