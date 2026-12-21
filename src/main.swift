import Cocoa
setvbuf(stdout, nil, _IOLBF, 0)
if CommandLine.arguments.dropFirst().first == "mcp" { runMCP() }
if CommandLine.arguments.dropFirst().first == "region-top" { Hover.printNewest() }   // 호버가 쓰는 내부 명령
if CommandLine.arguments.count == 1, Bundle.main.bundlePath.hasSuffix(".app"), getppid() == 1 { runSetup() }   // Finder 에서 열었다
// 권한이 있는지 알려 주고, --ask 를 주면 없는 권한의 맥 창을 띄운다
if CommandLine.arguments.dropFirst().first == "doctor" {
    let keys = CGPreflightPostEventAccess(), screen = CGPreflightScreenCaptureAccess()
    print("손쉬운 사용 \(keys ? "있음" : "없음"), 화면 기록 \(screen ? "있음" : "없음"), 시스템 함수 \(Sky.ready ? "찾음" : "못 찾음")")
    if CommandLine.arguments.contains("--ask") {
        if !keys { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
        if !screen { CGRequestScreenCaptureAccess() }
    }
    exit(keys && screen && Sky.ready ? 0 : 1)
}
// 저장한 작업, 앱 규칙, 기록. 허락이 필요하면 MCP 로 쓸 때와 똑같이 화면에서 묻는다
switch CommandLine.arguments.dropFirst().first {
case "run":
    let l = Array(CommandLine.arguments.dropFirst(2)); guard let name = l.first else { print(Routine.list()); exit(0) }
    var inputs: [String: String] = [:]
    for p in l.dropFirst() { guard let i = p.firstIndex(of: "=") else { print("값은 이름=내용 으로 주세요: \(p)"); exit(1) }; inputs[String(p[..<i])] = String(p[p.index(after: i)...]) }
    runMCP { g, v in try routine(["do": "run", "name": name, "inputs": inputs], g, v).compactMap { $0["text"] as? String }.joined(separator: "\n") }
case "rules":
    let l = Array(CommandLine.arguments.dropFirst(2)); runMCP { g, v in try rules(l.first, l.dropFirst().first, g, v) }
case "log":
    let l = Array(CommandLine.arguments.dropFirst(2)), d = l.first.flatMap(Int.init); print(Journal.text(days: min(30, d ?? 1), app: (d == nil ? l : Array(l.dropFirst())).first ?? "")); exit(0)
case "version", "--version": print(version); exit(0)
case "update":
    do { print(try Update.command(CommandLine.arguments.dropFirst(2).first)); exit(0) } catch { print("오류: \(error)"); exit(1) }
default: break
}
var a = Array(CommandLine.arguments.dropFirst())
func opt(_ n: String) -> String? { guard let i = a.firstIndex(of: "--" + n), i + 1 < a.count else { return nil }; let v = a[i + 1]; a.removeSubrange(i...i + 1); return v }
func flag(_ n: String) -> Bool { guard let i = a.firstIndex(of: "--" + n) else { return false }; a.remove(at: i); return true }
do {
    let cmd = a.isEmpty ? "help" : a.removeFirst()
    let mods = try flags((opt("mods") ?? "").split(separator: "+").map(String.init))
    let button = Button(rawValue: opt("button") ?? "left") ?? .left
    let count = Int(opt("count") ?? "1") ?? 1
    let noPrimer = flag("no-primer")
    guard cmd == "help" || cmd == "--help" || cmd == "-h" || ["windows", "read", "shot", "move", "hover", "click", "drag", "scroll", "release"].contains(cmd) else { throw VMError("\"\(cmd)\" 라는 명령은 없습니다. vmouse help 로 쓸 수 있는 명령을 볼 수 있습니다") }
    func n(_ i: Int) throws -> Double {
        guard i < a.count else { throw VMError(i == 0 ? "창 번호가 필요합니다. vmouse windows 로 찾으세요" : "\(cmd) 에는 숫자가 더 필요합니다. vmouse help 를 보세요") }
        guard let v = Double(a[i]), v.isFinite, abs(v) <= Double(UInt32.max) else { throw VMError("\"\(a[i])\" 은 쓸 수 있는 숫자가 아닙니다") }; return v
    }
    func id() throws -> UInt32 { guard let v = UInt32(exactly: try n(0)) else { throw VMError("\"\(a[0])\" 은 창 번호가 아닙니다. vmouse windows 로 찾으세요") }; return v }
    func wheel(_ i: Int) throws -> Int32 { Int32(max(-20_000, min(20_000, try n(i)))) }
    func m() throws -> VMouse { try VMouse(try id()) }
    if !["windows", "help"].contains(cmd), let id = a.first.flatMap({ UInt32($0) }), let w = try? window(id) {
        let l = try Rules.level(w), looks = ["read", "shot", "release"].contains(cmd)
        if l == .block || (l != .normal && !looks) { throw VMError("\(w.app) 은 규칙이 '\(l.ko)'라서 명령줄에서 하지 않습니다") }
    }
    let guardFront = ["windows", "read", "shot", "help", "--help", "-h"].contains(cmd) ? nil : try { let w = try window(try id()); return FrontGuard(target: w.pid, window: w.id) }()
    switch cmd {
    case "windows":
        let d = try JSONSerialization.data(withJSONObject: listWindows(all: flag("all")).filter { a.first?.isEmpty ?? true || $0.app.localizedCaseInsensitiveContains(a[0]) }.map(\.json))
        print(String(data: d, encoding: .utf8)!)
    case "move": try m().move(CGPoint(x: try n(1), y: try n(2)))
    case "hover":
        // 호버를 걸고 잠시 잡아 둔다. 명령이 끝나면 탭도 사라지므로 그동안 기다린 뒤 푼다
        let secs = max(0.5, min(30, Double(opt("hold") ?? "3") ?? 3))
        try Hover.start(m(), at: CGPoint(x: try n(1), y: try n(2))) { FileHandle.standardError.write(($0 + "\n").data(using: .utf8)!) }
        RunLoop.main.run(until: Date().addingTimeInterval(secs))
        // 탭은 메인 런루프에서 돈다. 풀기는 다른 스레드에서 하고 그동안 메인을 돌려야 탭이 사용자 이동을 계속 막는다
        var done = false; DispatchQueue.global().async { Hover.release(); DispatchQueue.main.async { done = true } }
        while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    case "read":
        let w = try window(try id()), r = Access.read(w)
        print(Access.describe(r, w, query: a.count > 1 ? a[1] : "", limit: 400)); if let p = r.poor { print("접근성 부실: \(p)") }
        Access.sleepAll()
    case "click":
        let q = CGPoint(x: try n(1), y: try n(2))
        if button == .left, let c = Access.control(at: q, in: try window(try id())), let s = Access.danger(c.name, c.role, c.el) { throw VMError("'\(s)' 은 허락이 필요한 동작이라 명령줄에서는 누르지 않습니다. MCP 로 실행하세요") }
        try m().click(CGPoint(x: try n(1), y: try n(2)), button, count: count, mods: mods, primer: !noPrimer)
    case "drag": try m().drag([CGPoint(x: try n(1), y: try n(2)), CGPoint(x: try n(3), y: try n(4))], button, mods: mods, primer: !noPrimer)
    case "scroll": try m().scroll(CGPoint(x: try n(1), y: try n(2)), dx: try wheel(3), dy: try wheel(4), mods: mods)
    case "shot": guard a.count > 1 else { throw VMError("파일 경로가 필요합니다") }; try shot(try window(try id()), to: a[1])
    case "release": try m().release()
    default: print("windows | read W [QUERY] | move|click W X Y | hover W X Y [--hold S] | drag W X Y X2 Y2 | scroll W X Y DX DY | release W | shot W FILE | doctor [--ask] | run [NAME [값이름=내용 ...]] | rules [APP [묻기|보기만|금지|기본]] | log [DAYS] [APP] | version | update [on|off] | mcp")
    }
    // 보내자마자 끝나면 마지막 이벤트가 버려진다. 드래그는 놓은 뒤 앱이 앞으로 나올 수 있어 더 기다린다.
    guardFront?.finish(after: cmd == "drag" ? 700 : 150)
    if let g = guardFront, g.restored > 0 { print("front-restored \(g.restored)") }
} catch { FileHandle.standardError.write("오류: \((error as? VMError)?.ko ?? "\(error)")\n".data(using: .utf8)!); exit(1) }
