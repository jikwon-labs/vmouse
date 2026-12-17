// 사용자 역할을 하는 앱. 맨 앞에서 글자를 받으며, 받은 글자와 앞자리를 잃은 때를 기록한다.
import Cocoa
setvbuf(stdout, nil, _IOLBF, 0)
func log(_ s: String) { print(String(format: "%.3f", Date().timeIntervalSince1970), s.replacingOccurrences(of: "\n", with: "\\n")) }
class D: NSObject, NSTextViewDelegate { func textDidChange(_ n: Notification) { log("text=" + (n.object as! NSTextView).string) } }
let d = D(), app = NSApplication.shared; app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 860, y: 20, width: 400, height: 140), styleMask: [.titled], backing: .buffered, defer: false); w.title = "vmouse-user"
let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 140)); tv.delegate = d; tv.isAutomaticTextReplacementEnabled = false; tv.isAutomaticSpellingCorrectionEnabled = false; tv.isAutomaticTextCompletionEnabled = false; tv.inlinePredictionType = .no; w.contentView = tv
for (n, s) in [(NSApplication.didBecomeActiveNotification, "active"), (NSApplication.didResignActiveNotification, "inactive"), (NSWindow.didBecomeKeyNotification, "key"), (NSWindow.didResignKeyNotification, "nokey")] {
    NotificationCenter.default.addObserver(forName: n, object: nil, queue: nil) { _ in log(s) } }
w.makeKeyAndOrderFront(nil); w.makeFirstResponder(tv); app.activate(ignoringOtherApps: true); log("pid=\(getpid())"); app.run()
