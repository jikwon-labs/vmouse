import Cocoa
setvbuf(stdout, nil, _IOLBF, 0)
if CommandLine.arguments.dropFirst().first == "mcp" { runMCP() }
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
    func n(_ i: Int) throws -> Double { guard i < a.count, let v = Double(a[i]) else { throw VMError("숫자 인자가 부족합니다") }; return v }
    func m() throws -> VMouse { try VMouse(UInt32(try n(0))) }
    if !["windows", "help"].contains(cmd), let id = a.first.flatMap({ UInt32($0) }), let w = try? window(id) {
        let l = try Rules.level(w), looks = ["read", "shot", "release"].contains(cmd)
        if l == .block || (l != .normal && !looks) { throw VMError("\(w.app) 은 규칙이 '\(l.ko)'라서 명령줄에서 하지 않습니다") }
    }
    let guardFront = ["windows", "read", "shot", "help"].contains(cmd) ? nil : try { let w = try window(UInt32(try n(0))); return FrontGuard(target: w.pid, window: w.id) }()
    switch cmd {
    case "windows":
        let d = try JSONSerialization.data(withJSONObject: listWindows(all: flag("all")).filter { a.isEmpty || $0.app.localizedCaseInsensitiveContains(a[0]) }.map(\.json))
        print(String(data: d, encoding: .utf8)!)
    case "move": try m().move(CGPoint(x: try n(1), y: try n(2)))
    case "read":
        let w = try window(UInt32(try n(0))), r = Access.read(w)
        print(Access.describe(r, w, query: a.count > 1 ? a[1] : "", limit: 400)); if let p = r.poor { print("접근성 부실: \(p)") }
        Access.sleepAll()
    case "click":
        let q = CGPoint(x: try n(1), y: try n(2))
        if button == .left, let s = Access.name(at: q, in: try window(UInt32(try n(0)))), Risk.matches(s) { throw VMError("'\(s)' 은 허락이 필요한 동작이라 명령줄에서는 누르지 않습니다. MCP 로 실행하세요") }
        try m().click(CGPoint(x: try n(1), y: try n(2)), button, count: count, mods: mods, primer: !noPrimer)
    case "drag": try m().drag([CGPoint(x: try n(1), y: try n(2)), CGPoint(x: try n(3), y: try n(4))], button, mods: mods, primer: !noPrimer)
    case "scroll": try m().scroll(CGPoint(x: try n(1), y: try n(2)), dx: Int32(try n(3)), dy: Int32(try n(4)), mods: mods)
    case "shot": guard a.count > 1 else { throw VMError("파일 경로가 필요합니다") }; try shot(try window(UInt32(try n(0))), to: a[1])
    case "release": try m().release()
    default: print("windows | read W [QUERY] | move|click W X Y | drag W X Y X2 Y2 | scroll W X Y DX DY | release W | shot W FILE | doctor [--ask] | run [NAME [값이름=내용 ...]] | rules [APP [묻기|보기만|금지|기본]] | log [DAYS] [APP] | version | update [on|off] | mcp")
    }
    // 보내자마자 끝나면 마지막 이벤트가 버려진다. 드래그는 놓은 뒤 앱이 앞으로 나올 수 있어 더 기다린다.
    guardFront?.finish(after: cmd == "drag" ? 700 : 150)
    if let g = guardFront, g.restored > 0 { print("front-restored \(g.restored)") }
} catch { FileHandle.standardError.write("오류: \(error)\n".data(using: .utf8)!); exit(1) }
