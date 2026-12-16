// 감시: 시스템 공용 입력 줄기에 프로그램이 넣은 마우스 이벤트가 있는지, 맨 앞 앱이 바뀌는지 기록한다.
import Cocoa
setvbuf(stdout, nil, _IOLBF, 0)
var human = 0, synth = 0, fronts: [String] = [], travel = 0.0
var last = CGEvent(source: nil)!.location
let mask: CGEventMask = [CGEventType.mouseMoved,.leftMouseDown,.leftMouseUp,.leftMouseDragged,.rightMouseDown,.rightMouseUp,.otherMouseDown,.otherMouseUp,.scrollWheel,.keyDown,.keyUp].reduce(0) { $0 | (1 << $1.rawValue) }
let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask, callback: { _, _, e, _ in
    if e.getIntegerValueField(.eventSourceUnixProcessID) == 0 { human += 1 } else { synth += 1 }
    return Unmanaged.passUnretained(e) }, userInfo: nil)
print("tap=\(tap != nil)")
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap!, 0), .commonModes)
Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { _ in
    let p = CGEvent(source: nil)!.location; travel += hypot(p.x - last.x, p.y - last.y); last = p
    let f = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-"; if fronts.last != f { fronts.append(f); print("front", Date().timeIntervalSince1970, f) }
}
let secs = Double(CommandLine.arguments[1])!
print("tapEnabled=\(CGEvent.tapIsEnabled(tap: tap!))"); fflush(stdout)
Timer.scheduledTimer(withTimeInterval: secs, repeats: false) { _ in print("human=\(human) synthetic=\(synth) cursorTravel=\(Int(travel)) front=\(fronts)"); exit(0) }
RunLoop.main.run()
