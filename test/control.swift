import Cocoa
let p = CGEvent(source: nil)!.location
let src = CGEventSource(stateID: .hidSystemState)
// 같은 자리 이동 1개 + 1픽셀 갔다가 되돌아오기
for d in [0.0, 1.0, 0.0] { CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: p.x + d, y: p.y), mouseButton: .left)!.post(tap: .cghidEventTap); usleep(100_000) }
print("control pid", getpid(), "from", p, "to", CGEvent(source: nil)!.location)
