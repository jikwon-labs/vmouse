// 입력 시험 창: 글자 칸, 비밀번호 칸, 여러 줄 칸. 바뀐 값과 받은 키를 기록한다. 항상 다른 창들 뒤에 깔린다.
import Cocoa
import Carbon
setvbuf(stdout, nil, _IOLBF, 0)
func log(_ s: String) { print(s.replacingOccurrences(of: "\n", with: "\\n")) }
class D: NSObject, NSTextFieldDelegate, NSTextViewDelegate {
    func controlTextDidChange(_ n: Notification) { let f = n.object as! NSTextField; log("field \(f.identifier!.rawValue)=\(f.stringValue)") }
    func textDidChange(_ n: Notification) { log("area=\((n.object as! NSTextView).string)") }
    @objc func enter(_ s: NSTextField) { log("enter \(s.identifier!.rawValue)") }
    @objc func save() { log("menu-save") }
}
let d = D(), app = NSApplication.shared; app.setActivationPolicy(.accessory)
let bar = NSMenu(), top = NSMenuItem(), file = NSMenu(title: "File"); bar.addItem(top); top.submenu = file
let sv = NSMenuItem(title: "Save", action: #selector(D.save), keyEquivalent: "s"); sv.target = d; file.addItem(sv)
file.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
// 복사와 붙여넣기 시험용. 클립보드는 AI 전용으로 써야 한다
let et = NSMenuItem(), edit = NSMenu(title: "Edit"); bar.addItem(et); et.submenu = edit
for (t, s, k) in [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v")] { edit.addItem(NSMenuItem(title: t, action: s, keyEquivalent: k)) }
app.mainMenu = bar
let w = NSWindow(contentRect: NSRect(x: 240, y: 240, width: 420, height: 260), styleMask: [.titled], backing: .buffered, defer: false); w.title = "vmouse-fields"
func field(_ f: NSTextField, _ id: String, _ y: CGFloat) { f.frame = NSRect(x: 20, y: y, width: 380, height: 24); f.identifier = .init(id); f.setAccessibilityLabel(id); f.delegate = d; f.target = d; f.action = #selector(D.enter); (f.cell as! NSTextFieldCell).sendsActionOnEndEditing = false; w.contentView!.addSubview(f) }
field(NSTextField(), "name", 215); field(NSSecureTextField(), "secret", 180)
let sc = NSScrollView(frame: NSRect(x: 20, y: 20, width: 380, height: 145)), tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 380, height: 145)); tv.delegate = d; tv.setAccessibilityLabel("memo"); sc.documentView = tv; w.contentView!.addSubview(sc)
NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { e in log("key code=\(e.keyCode) chars=\(e.characters ?? "") base=\(e.charactersIgnoringModifiers ?? "") mods=\(e.modifierFlags.rawValue >> 16) active=\(NSApp.isActive) key=\(w.isKeyWindow)"); return e }
w.orderBack(nil); log("window=\(w.windowNumber) pid=\(getpid())"); app.run()
