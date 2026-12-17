// 시험 창: 받은 마우스 이벤트를 모두 기록한다. 항상 다른 창들 뒤에 깔린다.
import Cocoa
setvbuf(stdout, nil, _IOLBF, 0)
func log(_ s: String) { print(s) }
class V: NSView {
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { false }
    func l(_ n: String, _ e: NSEvent) { let p = convert(e.locationInWindow, from: nil); log("\(n) x=\(Int(p.x)) y=\(Int(p.y)) btn=\(e.type == .mouseMoved || e.type == .scrollWheel ? 0 : e.buttonNumber) clicks=\(e.type == .scrollWheel || e.type == .mouseMoved ? 0 : e.clickCount) mods=\(e.modifierFlags.intersection([.command,.shift,.option,.control]).rawValue >> 16)") }
    override func mouseDown(with e: NSEvent) { l("leftDown", e) }
    override func mouseUp(with e: NSEvent) { l("leftUp", e) }
    override func mouseDragged(with e: NSEvent) { l("leftDrag", e) }
    override func rightMouseDown(with e: NSEvent) { l("rightDown", e) }
    override func rightMouseUp(with e: NSEvent) { l("rightUp", e) }
    override func rightMouseDragged(with e: NSEvent) { l("rightDrag", e) }
    override func otherMouseDown(with e: NSEvent) { l("middleDown", e) }
    override func otherMouseUp(with e: NSEvent) { l("middleUp", e) }
    override func scrollWheel(with e: NSEvent) { l("scroll dy=\(Int(e.scrollingDeltaY))", e) }
    override func updateTrackingAreas() { super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways], owner: self)) }
    override func mouseMoved(with e: NSEvent) { l("move", e) }
}
class T: NSObject { @objc func hit(_ s: NSButton) { log("button-pressed") }; @objc func up(_ s: NSButton) { log("front-pressed"); NSApp.activate(ignoringOtherApps: true) }; @objc func late(_ s: NSButton) { log("late-pressed"); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { NSApp.activate(ignoringOtherApps: true) } }
    @objc func other(_ s: NSButton) { log("other-pressed"); let c = NSWorkspace.OpenConfiguration(); c.activates = true; NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Calculator.app"), configuration: c) }
    @objc func del(_ s: NSButton) { log("delete-pressed") }; @objc func pick(_ m: NSMenuItem) { log("menu-picked \(m.title)") }; @objc func slide(_ s: NSSlider) { log("slider=\(Int(s.doubleValue))") } }
let t = T(), app = NSApplication.shared
app.setActivationPolicy(.accessory)
let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
w.title = "vmouse-target"; w.acceptsMouseMovedEvents = true
let v = V(frame: NSRect(x: 0, y: 0, width: 500, height: 400)); w.contentView = v
let b = NSButton(title: "Press", target: t, action: #selector(T.hit)); b.frame = NSRect(x: 20, y: 20, width: 120, height: 32); v.addSubview(b)
let x = NSButton(title: "삭제", target: t, action: #selector(T.del)); x.frame = NSRect(x: 160, y: 20, width: 100, height: 32); v.addSubview(x)
let u = NSButton(title: "앞으로", target: t, action: #selector(T.up)); u.frame = NSRect(x: 280, y: 20, width: 100, height: 32); v.addSubview(u)   // 누르면 스스로 맨 앞으로 나오는 앱 흉내
for (i, (n, a)) in [("늦게 나오기", #selector(T.late)), ("다른 앱 열기", #selector(T.other))].enumerated() { let q = NSButton(title: n, target: t, action: a); q.frame = NSRect(x: 340, y: 60 + i * 36, width: 130, height: 32); v.addSubview(q) }   // 1.5초 뒤에 나오는 앱, 다른 앱을 앞으로 부르는 앱 흉내
let menu = NSMenu(); for n in ["One","Two","Three"] { let i = NSMenuItem(title: n, action: #selector(T.pick), keyEquivalent: ""); i.target = t; menu.addItem(i) }; b.menu = menu
let s = NSSlider(value: 0, minValue: 0, maxValue: 100, target: t, action: #selector(T.slide)); s.frame = NSRect(x: 20, y: 70, width: 300, height: 24); v.addSubview(s)
NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved,.mouseEntered,.mouseExited]) { e in log("monitor type=\(e.type.rawValue) win=\(e.windowNumber) loc=\(e.locationInWindow) active=\(NSApp.isActive) key=\(w.isKeyWindow)"); return e }
NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { e in log("stolen-key \(e.characters ?? "")"); return e }   // 사용자의 글자가 여기로 새면 안 된다
if CommandLine.arguments.contains("front") { w.level = .floating; w.orderFrontRegardless() } else { w.orderBack(nil) }
log("window=\(w.windowNumber) pid=\(getpid())")
app.run()
