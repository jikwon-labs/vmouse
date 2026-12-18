// 새 버전 알림. 하루에 한 번 GitHub 의 최신 릴리스를 보고, 지금보다 높으면 AI 를 통해 사용자에게 한 번 알린다. 받거나 설치하지는 않는다.
// 보내는 것은 vmouse 의 버전뿐이다. `vmouse update off` 로 끈다.
import Foundation

let version = "0.9.0"   // 버전은 여기 한 곳에만 둔다. scripts/release.sh 가 올린다

enum Update {
    static let repo = "jikwon-labs/vmouse", page = "https://github.com/\(repo)/releases/latest", day = 86_400.0
    private static var file: URL { Store.dir.appendingPathComponent("update.json") }
    static func state() -> [String: Any] { (try? Data(contentsOf: file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:] }
    static func save(_ new: [String: Any]) throws { _ = try Store.folder(); try Store.save(state().merging(new) { $1 }, file) }

    /// "v1.2.3" 만 받는다. 이 글은 AI 가 읽으므로 숫자와 점이 아닌 것은 버린다.
    static func parts(_ s: String) -> [Int]? {
        let p = (s.hasPrefix("v") ? String(s.dropFirst()) : s).split(separator: ".", omittingEmptySubsequences: false).map { $0.allSatisfy { ("0"..."9").contains($0) } && $0.count < 6 ? Int($0) : nil }
        return p.count == 3 && !p.contains(nil) ? p.compactMap { $0 } : nil
    }
    static func newer(_ a: String, than b: String) -> Bool { guard let a = parts(a), let b = parts(b) else { return false }; return b.lexicographicallyPrecedes(a) }
    static func parse(_ d: Data) -> String? {
        guard let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], o["draft"] as? Bool != true, o["prerelease"] as? Bool != true, let t = o["tag_name"] as? String else { return nil }
        return parts(t).map { $0.map(String.init).joined(separator: ".") }
    }
    /// 성공하면 하루, 실패하면 한 시간 뒤에 다시 본다. 시계가 뒤로 갔으면 바로 본다.
    static func due(_ s: [String: Any], now: Double = Date().timeIntervalSince1970) -> Bool {
        func passed(_ k: String, _ gap: Double) -> Bool { guard let t = s[k] as? Double else { return true }; return now - t >= gap || now < t }
        return s["off"] as? Bool != true && passed("checked", day) && passed("tried", 3600)
    }
    /// 최신 릴리스의 버전. 저장소가 비공개면 로그인된 gh 로 한 번 더 묻는다.
    static func latest() -> String? {
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!, timeoutInterval: 10)
        req.setValue("vmouse/\(version)", forHTTPHeaderField: "User-Agent"); req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        final class Box: @unchecked Sendable { var data: Data?, code = 0 }
        let box = Box(), sem = DispatchSemaphore(value: 0)
        URLSession(configuration: .ephemeral).dataTask(with: req) { d, r, _ in box.data = d; box.code = (r as? HTTPURLResponse)?.statusCode ?? 0; sem.signal() }.resume()
        guard sem.wait(timeout: .now() + 12) == .success else { return nil }
        if box.code == 200 { return box.data.flatMap(parse) }
        guard box.code == 404, let gh = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"].first(where: FileManager.default.isExecutableFile) else { return nil }
        // 표준 입력을 물려주면 AI 가 보낸 요청을 gh 가 읽어 버린다
        let p = Process(), out = Pipe(); p.executableURL = URL(fileURLWithPath: gh); p.arguments = ["api", "repos/\(repo)/releases/latest"]
        p.standardInput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; p.standardOutput = out
        guard (try? p.run()) != nil else { return nil }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) { if p.isRunning { p.terminate() } }
        let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return p.terminationStatus == 0 ? parse(d) : nil
    }
    @discardableResult static func check() -> String? {
        let now = Date().timeIntervalSince1970, v = latest()
        try? save(v.map { ["latest": $0, "checked": now, "tried": now] } ?? ["tried": now]); return v
    }
    static func checkIfDue() { if due(state()) { check() } }

    /// 앱으로 설치했으면 새 앱을 받게 하고, 소스로 만들었으면 다시 만들게 한다.
    static var how: String {
        let path = Bundle.main.bundlePath
        return path.hasSuffix(".app") ? "download vmouse.dmg from \(page) and replace \(path)" : "run git pull and ./build.sh in \(path), or download vmouse.dmg from \(page)"
    }
    /// 사용자에게 전할 말. 같은 버전은 일주일에 한 번만 알린다.
    static func note(_ s: [String: Any], current: String = version, now: Double = Date().timeIntervalSince1970) -> String? {
        guard s["off"] as? Bool != true, let v = s["latest"] as? String, newer(v, than: current) else { return nil }
        if s["told"] as? String == v, let t = s["toldAt"] as? Double, now >= t, now - t < 7 * day { return nil }
        return "note for the user: vmouse \(v) is available (this is \(current)). Finish the task first, then mention it in one short sentence. To update, they can \(how), then start a new AI session. Do not update it yourself unless they ask."
    }
    static func noteOnce() -> String? {
        guard let n = note(state()) else { return nil }
        guard (try? save(["told": state()["latest"] ?? "", "toldAt": Date().timeIntervalSince1970])) != nil else { return nil }   // 적지 못하면 매번 알리게 되므로 알리지 않는다
        return n
    }
    /// vmouse update [on|off]
    static func command(_ a: String?) throws -> String {
        switch a {
        case "off", "on": try save(["off": a == "off"]); return a == "off" ? "새 버전을 확인하지 않습니다. 다시 켜기: vmouse update on" : "하루에 한 번 새 버전을 확인합니다."
        case nil:
            guard let v = check() else { return "지금 버전 \(version). 최신 버전을 확인하지 못했습니다(연결 문제이거나 아직 릴리스가 없거나 볼 수 없는 저장소)." }
            return newer(v, than: version) ? "새 버전 \(v) 이 있습니다(지금 \(version)).\n\(page)" : "최신 버전입니다(\(version))."
        default: throw VMError("update, update on, update off 중 하나로 쓰세요")
        }
    }
}
