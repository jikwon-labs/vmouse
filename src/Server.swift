// MCP 서버(stdio). 포트는 열지 않는다.
import Cocoa
import ScreenCaptureKit

/// 창 하나만(딸린 메뉴·시트 제외) 찍는다. 이미지 1픽셀 = 창 좌표 1포인트.
func shot(_ w: Win, to path: String) throws {
    final class Box: @unchecked Sendable { var r: Result<CGImage, Error> = .failure(VMError("창 캡처 시간 초과")) }
    let box = Box(), sem = DispatchSemaphore(value: 0)
    Task.detached {
        do {
            let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let sw = c.windows.first(where: { $0.windowID == w.id }) else { throw VMError("창 \(w.id) 을 찍을 수 없습니다") }
            let cfg = SCStreamConfiguration()
            cfg.width = Int(w.frame.width); cfg.height = Int(w.frame.height)
            cfg.showsCursor = false; cfg.ignoreShadowsSingleWindow = true; cfg.includeChildWindows = false
            box.r = .success(try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: sw), configuration: cfg))
        } catch { box.r = .failure(error) }
        sem.signal()
    }
    _ = sem.wait(timeout: .now() + 10)
    guard let png = NSBitmapImageRep(cgImage: try box.r.get()).representation(using: .png, properties: [:]) else { throw VMError("PNG 변환 실패") }
    try png.write(to: URL(fileURLWithPath: path))
}

private func tool(_ name: String, _ desc: String, _ props: [String: Any], _ req: [String]) -> [String: Any] {
    ["name": name, "description": desc, "inputSchema": ["type": "object", "properties": props, "required": req] as [String: Any]]
}
private let num: [String: Any] = ["type": "number"], str: [String: Any] = ["type": "string"]
private let wid: [String: Any] = ["type": "integer", "description": "window_id from windows"]
private let btn: [String: Any] = ["type": "string", "enum": ["left", "right", "middle"]]
private let modsP: [String: Any] = ["type": "array", "items": ["type": "string", "enum": ["cmd", "shift", "alt", "ctrl"]]]
private let tools = [
    tool("windows", "List windows. Menus opened by a click are listed as new windows of the same app. Call first.", ["app": str], []),
    tool("screenshot", "Capture one window even when covered. Image pixels equal the x/y used by every other tool.", ["window_id": wid], ["window_id"]),
    tool("click", "Click inside a window without moving the user's pointer. Posted does not mean it worked: check with screenshot.", ["window_id": wid, "x": num, "y": num, "button": btn, "count": ["type": "integer", "minimum": 1, "maximum": 3], "modifiers": modsP], ["window_id", "x", "y"]),
    tool("drag", "Press, move through every point of path, release.", ["window_id": wid, "path": ["type": "array", "minItems": 2, "items": ["type": "array", "items": num, "minItems": 2, "maxItems": 2]] as [String: Any], "button": btn, "modifiers": modsP, "duration_ms": num], ["window_id", "path"]),
    tool("scroll", "Wheel at a point, in pixels. Negative dy scrolls down.", ["window_id": wid, "x": num, "y": num, "dx": num, "dy": num], ["window_id", "x", "y"]),
    tool("move", "Send a mouse-move. Hover styles and tooltips usually do not react in background apps.", ["window_id": wid, "x": num, "y": num], ["window_id", "x", "y"]),
    tool("release", "Tell the target app it is inactive again when finished.", ["window_id": wid], ["window_id"]),
]

private func call(_ name: String, _ a: [String: Any], _ ghost: Ghost) throws -> [[String: Any]] {
    func text(_ s: String) -> [[String: Any]] { [["type": "text", "text": s]] }
    func d(_ k: String) throws -> Double { guard let v = (a[k] as? NSNumber)?.doubleValue, v.isFinite else { throw VMError("\(k) 가 필요합니다") }; return v }
    if name == "windows" {
        let q = a["app"] as? String ?? ""
        let ws = listWindows().filter { $0.pid != getpid() && (q.isEmpty || $0.app.localizedCaseInsensitiveContains(q)) }
        return text(String(data: try JSONSerialization.data(withJSONObject: ws.map(\.json), options: [.sortedKeys]), encoding: .utf8)!)
    }
    guard let id = UInt32(exactly: try d("window_id")) else { throw VMError("window_id 가 잘못됐습니다") }
    if name == "screenshot" {
        let f = NSTemporaryDirectory() + "vmouse-\(UUID().uuidString).png"; defer { try? FileManager.default.removeItem(atPath: f) }
        try shot(try window(id), to: f)
        return [["type": "image", "mimeType": "image/png", "data": try Data(contentsOf: URL(fileURLWithPath: f)).base64EncodedString()]]
    }
    let m = try VMouse(id); m.onMark = ghost.mark
    let g = FrontGuard(target: m.win.pid); var wait = 150.0
    defer { g.finish(after: wait); ghost.end() }
    let b = Button(rawValue: a["button"] as? String ?? "left") ?? .left, mods = try flags(a["modifiers"] as? [String] ?? [])
    func p() throws -> CGPoint { CGPoint(x: try d("x"), y: try d("y")) }
    func show(_ q: CGPoint, _ label: String) throws { try m.check(q); ghost.begin(label, at: m.screen(q)) }
    switch name {
    case "click":
        let n = (a["count"] as? NSNumber)?.intValue ?? 1
        try show(try p(), b == .right ? "우클릭" : b == .middle ? "가운데 클릭" : n > 1 ? "더블클릭" : "클릭")
        try m.click(try p(), b, count: n, mods: mods, primer: m.win.layer == 0)
    case "drag":
        guard let raw = a["path"] as? [[NSNumber]], raw.allSatisfy({ $0.count == 2 }) else { throw VMError("path 는 [[x,y],...] 형식입니다") }
        wait = 700
        if let f = raw.first { try show(CGPoint(x: f[0].doubleValue, y: f[1].doubleValue), "드래그") }
        try m.drag(raw.map { CGPoint(x: $0[0].doubleValue, y: $0[1].doubleValue) }, b, ms: min(10_000, max(50, (a["duration_ms"] as? NSNumber)?.doubleValue ?? 400)), mods: mods, primer: m.win.layer == 0)
    case "scroll":
        func wheel(_ k: String) -> Int32 { Int32(max(-20_000, min(20_000, (a[k] as? NSNumber)?.doubleValue ?? 0))) }
        try show(try p(), "스크롤")
        try m.scroll(try p(), dx: wheel("dx"), dy: wheel("dy"), mods: mods)
    case "move": try show(try p(), "AI"); try m.move(try p())
    case "release": m.release()
    default: throw VMError("모르는 도구 \(name)")
    }
    return text("posted \(name) to \(m.win.app) window \(id); verify with screenshot")
}

func runMCP() -> Never {
    let app = NSApplication.shared; app.setActivationPolicy(.accessory)
    let ghost = Ghost()
    Thread.detachNewThread {
        while let line = readLine() {
            guard let r = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let id = r["id"] else { continue }
            let params = r["params"] as? [String: Any] ?? [:]
            var out: [String: Any] = ["jsonrpc": "2.0", "id": id]
            switch r["method"] as? String {
            case "initialize": out["result"] = ["protocolVersion": params["protocolVersion"] ?? "2025-06-18", "capabilities": ["tools": [:] as [String: Any]], "serverInfo": ["name": "vmouse", "version": "0.1.0"],
                "instructions": "A second mouse that acts inside one window without moving the user's pointer. Call windows, then screenshot, act, and screenshot again to verify."] as [String: Any]
            case "ping": out["result"] = [:] as [String: Any]
            case "tools/list": out["result"] = ["tools": tools]
            case "tools/call":
                do { out["result"] = ["content": try call(params["name"] as? String ?? "", params["arguments"] as? [String: Any] ?? [:], ghost)] }
                catch { out["result"] = ["isError": true, "content": [["type": "text", "text": "\(error)"]]] as [String: Any] }
            default: out["error"] = ["code": -32601, "message": "method not found"] as [String: Any]
            }
            if let d = try? JSONSerialization.data(withJSONObject: out) { FileHandle.standardOutput.write(d + Data("\n".utf8)) }
        }
        exit(0)
    }
    app.run(); exit(0)
}
