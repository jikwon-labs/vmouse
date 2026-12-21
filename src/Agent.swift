// 이 vmouse 를 띄운 AI 의 이름과 색. AI 하나가 vmouse 하나를 띄우므로, 여러 AI 가 함께 일하면 커서마다 누구인지 보이게 한다.
// 색은 지금 켜져 있는 vmouse 끼리 겹치지 않게 고른다. 자리마다 잠금 파일을 하나 두고, 켜져 있는 동안 쥐고 있는다.
import Cocoa

enum Agent {
    /// 첫 자리는 원래 쓰던 파랑이다. 흰 테두리 위에서 잘 보이고 서로 헷갈리지 않는 색만 둔다.
    static let palette: [CGColor] = [
        CGColor(srgbRed: 0x0a / 255, green: 0x5f / 255, blue: 0xe0 / 255, alpha: 1),   // 파랑
        CGColor(srgbRed: 0xd9 / 255, green: 0x48 / 255, blue: 0x0f / 255, alpha: 1),   // 주황
        CGColor(srgbRed: 0x2b / 255, green: 0x8a / 255, blue: 0x3e / 255, alpha: 1),   // 초록
        CGColor(srgbRed: 0x70 / 255, green: 0x48 / 255, blue: 0xe8 / 255, alpha: 1),   // 보라
        CGColor(srgbRed: 0xc2 / 255, green: 0x25 / 255, blue: 0x5c / 255, alpha: 1),   // 분홍
        CGColor(srgbRed: 0x0b / 255, green: 0x72 / 255, blue: 0x85 / 255, alpha: 1),   // 청록
    ]
    private static let lock = NSLock()
    private static var _color = palette[0], _name = "AI", held: Int32 = -1
    /// 커서와 허락 버튼에 쓰는 색.
    static var color: CGColor { lock.withLock { _color } }
    /// 커서 이름표에 쓰는 짧은 이름. 같은 AI 가 둘이면 "Claude 2" 처럼 번호가 붙는다.
    static var name: String { lock.withLock { _name } }

    /// AI 프로그램이 알려 준 이름을 이름표에 맞게 줄인다. 사용자가 VMOUSE_NAME 으로 정해 두면 그것을 쓴다.
    static func short(_ client: String, own: String? = ProcessInfo.processInfo.environment["VMOUSE_NAME"]) -> String {
        if let own = own?.trimmingCharacters(in: .whitespacesAndNewlines), !own.isEmpty { return String(own.prefix(16)) }
        let s = client.lowercased()
        for (k, v) in [("claude", "Claude"), ("codex", "Codex"), ("cursor", "Cursor"), ("gemini", "Gemini"), ("visual studio code", "VS Code"), ("vscode", "VS Code"), ("copilot", "Copilot"),
                       ("chatgpt", "ChatGPT"), ("openai", "ChatGPT"), ("windsurf", "Windsurf"), ("opencode", "opencode"), ("zed", "Zed"), ("goose", "Goose"), ("aside", "Aside"), ("cline", "Cline")] where s.contains(k) { return v }
        let word = client.replacingOccurrences(of: "mcp", with: " ", options: .caseInsensitive).replacingOccurrences(of: "client", with: " ", options: .caseInsensitive)
            .split { " -_./".contains($0) }.first.map(String.init) ?? ""
        return word.isEmpty ? "AI" : String((word.prefix(1).uppercased() + word.dropFirst()).prefix(12))
    }

    /// 빈 자리를 하나 잡는다. 자리 번호와, 같은 이름을 먼저 쓰고 있는 AI 수를 반영한 이름표를 돌려준다. fd 는 끝날 때까지 쥐고 있어야 한다.
    static func pick(_ name: String, in dir: String, slots: Int = palette.count) -> (slot: Int, label: String, fd: Int32) {
        var others: [String] = []
        for i in 0..<slots {
            let path = dir + "vmouse-agent-\(i).lock", fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600); guard fd >= 0 else { continue }
            if flock(fd, LOCK_EX | LOCK_NB) == 0 {
                let s = "\(getpid()) \(name)"; ftruncate(fd, 0); _ = s.withCString { pwrite(fd, $0, strlen($0), 0) }
                let n = others.filter { $0 == name }.count + 1
                return (i, n > 1 ? "\(name) \(n)" : name, fd)
            }
            // 다른 vmouse 가 쥐고 있는 자리. 그 AI 의 이름만 읽는다
            var b = [UInt8](repeating: 0, count: 64); let got = pread(fd, &b, 64, 0); close(fd)
            if got > 0, let sp = b.prefix(got).firstIndex(of: 32) { others.append(String(decoding: b[(sp + 1)..<got], as: UTF8.self)) }
        }
        // 자리가 다 찼다. 번호로 색을 돌려 쓴다
        let n = others.filter { $0 == name }.count + 1
        return (Int(getpid()) % slots, n > 1 ? "\(name) \(n)" : name, -1)
    }

    /// MCP 연결이 열리면 한 번 부른다.
    static func claim(client: String) {
        let (slot, label, fd) = pick(short(client), in: Turn.dir)
        lock.withLock { if held >= 0 { close(held) }; held = fd; _color = palette[slot % palette.count]; _name = label }
    }

    /// 지금 vmouse 를 쓰는 다른 AI 가 있는지. 있으면 질문 말풍선에 누가 묻는지 적는다.
    static func crowded(in dir: String = Turn.dir) -> Bool {
        let mine = lock.withLock { held }; guard mine >= 0 else { return false }
        for i in 0..<palette.count {
            let fd = open(dir + "vmouse-agent-\(i).lock", O_RDONLY | O_CLOEXEC); guard fd >= 0 else { continue }
            // 같은 파일을 이 프로세스가 쥐고 있어도 새로 연 것은 따로 친다. 그래서 내 자리도 잠겨 보이므로 내 것인지 따로 본다
            var b = [UInt8](repeating: 0, count: 64); let got = pread(fd, &b, 64, 0)
            let theirs = got > 0 && !String(decoding: b.prefix(got), as: UTF8.self).hasPrefix("\(getpid()) ")
            let busy = flock(fd, LOCK_SH | LOCK_NB) != 0; close(fd)
            if theirs && busy { return true }
        }
        return false
    }
}
