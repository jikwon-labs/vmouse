import Cocoa
setvbuf(stdout, nil, _IOLBF, 0)
if CommandLine.arguments.dropFirst().first == "mcp" { runMCP() }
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
    let guardFront = cmd == "windows" ? nil : FrontGuard(target: try window(UInt32(try n(0))).pid)
    switch cmd {
    case "windows":
        let d = try JSONSerialization.data(withJSONObject: listWindows(all: flag("all")).filter { a.isEmpty || $0.app.localizedCaseInsensitiveContains(a[0]) }.map(\.json))
        print(String(data: d, encoding: .utf8)!)
    case "move": try m().move(CGPoint(x: try n(1), y: try n(2)))
    case "click": try m().click(CGPoint(x: try n(1), y: try n(2)), button, count: count, mods: mods, primer: !noPrimer)
    case "drag": try m().drag([CGPoint(x: try n(1), y: try n(2)), CGPoint(x: try n(3), y: try n(4))], button, mods: mods, primer: !noPrimer)
    case "scroll": try m().scroll(CGPoint(x: try n(1), y: try n(2)), dx: Int32(try n(3)), dy: Int32(try n(4)), mods: mods)
    case "shot": guard a.count > 1 else { throw VMError("파일 경로가 필요합니다") }; try shot(try window(UInt32(try n(0))), to: a[1])
    case "release": try m().release()
    default: print("windows | move|click W X Y | drag W X Y X2 Y2 | scroll W X Y DX DY | release W | shot W FILE | mcp")
    }
    // 보내자마자 끝나면 마지막 이벤트가 버려진다. 드래그는 놓은 뒤 앱이 앞으로 나올 수 있어 더 기다린다.
    guardFront?.finish(after: cmd == "drag" ? 700 : 150)
    if let g = guardFront, g.restored > 0 { print("front-restored \(g.restored)") }
} catch { FileHandle.standardError.write("오류: \(error)\n".data(using: .utf8)!); exit(1) }
