// A window with nothing but a web page in it, to compare the app's window with.
import AppKit
import WebKit
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 40, y: 300, width: 400, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
let v = WKWebView(frame: w.contentView!.bounds); w.contentView!.addSubview(v)
v.loadHTMLString("<body style='background:#cfe8ff;font:28px sans-serif'>A plain page</body>", baseURL: nil)
w.makeKeyAndOrderFront(nil); app.activate(ignoringOtherApps: true); app.run()
