// 창 하나에만 보내는 키보드. 사용자의 키보드 입력 줄기에는 아무것도 넣지 않는다.
// 글자는 자판 조합이 아니라 완성된 글자로 보내므로 한글 자판이 켜져 있어도 깨지지 않는다.
import Cocoa
import ApplicationServices

enum Keys {
    static let codes: [String: CGKeyCode] = {
        var m: [String: CGKeyCode] = ["enter": 36, "return": 36, "tab": 48, "space": 49, "delete": 51, "backspace": 51, "esc": 53, "escape": 53, "forwarddelete": 117, "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
            "left": 123, "right": 124, "down": 125, "up": 126, "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111]
        for (c, k) in zip("asdfhgzxcvbqweryt123465=97-80]ou[ip", [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35] as [CGKeyCode]) { m[String(c)] = k }
        for (c, k) in zip("lj'k;\\,/nm.`", [37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 50] as [CGKeyCode]) { m[String(c)] = k }
        return m
    }()
    static func label(_ key: String, _ f: CGEventFlags) -> String {
        (f.contains(.maskControl) ? "⌃" : "") + (f.contains(.maskAlternate) ? "⌥" : "") + (f.contains(.maskShift) ? "⇧" : "") + (f.contains(.maskCommand) ? "⌘" : "") + (key.count == 1 ? key.uppercased() : key.capitalized)
    }
}

/// 지금 글자를 받는 자리. 접근성으로 알 수 있는 만큼만 채운다.
struct Focus { let el: AXUIElement, role: String, sub: String, name: String, web: Bool
    var text: Bool { ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role) }
    var secret: Bool { sub == "AXSecureTextField" }
    var search: Bool { let n = name.lowercased(); return sub == "AXSearchField" || role == "AXSearchField" || ["검색", "찾기", "주소", "search", "find", "address", "url", "filter"].contains { n.contains($0) } }
    var terminal: Bool { name.lowercased().hasPrefix("terminal") }
}

extension Access {
    static func focus(of e: AXUIElement) -> Focus {
        func s(_ a: String) -> String { get(e, a) as? String ?? "" }
        let role = s("AXRole"), name = [s("AXTitle"), s("AXDescription"), s("AXPlaceholderValue")].first { !$0.isEmpty } ?? ""
        var web = false, up: AXUIElement? = e
        for _ in 0..<40 { guard let q = up.flatMap({ get($0, "AXParent") }), CFGetTypeID(q) == AXUIElementGetTypeID() else { break }; up = (q as! AXUIElement); if get(up!, "AXRole") as? String == "AXWebArea" { web = true; break } }
        return Focus(el: e, role: role, sub: s("AXSubrole"), name: name, web: web)
    }
    static func focused(_ w: Win) throws -> Focus? {
        let a = AXUIElementCreateApplication(w.pid); AXUIElementSetMessagingTimeout(a, 1.5)
        guard let v = get(a, "AXFocusedUIElement"), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        let e = v as! AXUIElement
        if let id = windowID(e), id != w.id { throw VMError("the keyboard focus of \(w.app) is in another window (\(id)); click a field in window \(w.id) first or pass element") }
        return focus(of: e)
    }
    /// 요소에 글자 커서를 둔다. 됐는지 다시 읽어서 확인한다.
    static func setFocus(_ e: AXUIElement, _ w: Win) -> Bool {
        AXUIElementSetAttributeValue(e, "AXFocused" as CFString, kCFBooleanTrue)
        for _ in 0..<40 { usleep(10_000); if holds(e, w) { return true } }
        return false
    }
    static func holds(_ e: AXUIElement, _ w: Win) -> Bool {
        guard let v = get(AXUIElementCreateApplication(w.pid), "AXFocusedUIElement") else { return false }; return CFEqual(v, e)
    }
    /// 친 글자가 칸에 다 들어올 때까지 기다린 뒤 값을 읽는다. 값이 잠깐 그대로면 다 들어온 것으로 본다.
    static func settled(_ e: AXUIElement, from before: String?) -> String? {
        var v = value(e), same = 0
        for _ in 0..<30 { usleep(15_000); let n = value(e); same = n == v ? same + 1 : 0; v = n; if same >= (v == before ? 12 : 3) { break } }
        return v
    }
    static func value(_ e: AXUIElement) -> String? { get(e, "AXValue") as? String }
    static func selectAll(_ e: AXUIElement) -> Bool {
        let n = (value(e) ?? "").utf16.count; if n == 0 { return true }
        var r = CFRange(location: 0, length: n); guard let v = AXValueCreate(.cfRange, &r) else { return false }
        AXUIElementSetAttributeValue(e, "AXSelectedTextRange" as CFString, v); usleep(60_000)
        var got = CFRange(); guard let b = get(e, "AXSelectedTextRange"), CFGetTypeID(b) == AXValueGetTypeID(), AXValueGetValue(b as! AXValue, .cfRange, &got) else { return false }
        return got.location == 0 && got.length == n
    }
    /// 단축키가 실행할 메뉴 이름. ⌘⇧D 가 메일의 "보내기" 인지 알아내는 데 쓴다.
    static func menuName(_ w: Win, key: String, mods: CGEventFlags) -> String? {
        guard mods.contains(.maskCommand), key.count == 1, let bar = get(AXUIElementCreateApplication(w.pid), "AXMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        let want = (mods.contains(.maskShift) ? 1 : 0) | (mods.contains(.maskAlternate) ? 2 : 0) | (mods.contains(.maskControl) ? 4 : 0), end = Date().addingTimeInterval(2)
        func go(_ e: AXUIElement, _ d: Int) -> String? {
            guard d < 7, Date() < end else { return nil }
            if let c = get(e, "AXMenuItemCmdChar") as? String, c.lowercased() == key, (get(e, "AXMenuItemCmdModifiers") as? NSNumber)?.intValue == want { return get(e, "AXTitle") as? String }
            for k in get(e, "AXChildren") as? [AXUIElement] ?? [] { if let f = go(k, d + 1) { return f } }
            return nil
        }
        return go(bar as! AXUIElement, 0)
    }
    /// 앱 메뉴에 있는 단축키를 한 줄로. 여러 번 눌러야 할 일을 키 하나로 끝낼 수 있게 AI 에게 알려 준다.
    static func shortcuts(_ w: Win) -> String {
        guard w.layer == 0, let bar = get(AXUIElementCreateApplication(w.pid), "AXMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return "" }
        var out: [String] = []; let end = Date().addingTimeInterval(0.4)
        func go(_ e: AXUIElement, _ d: Int) {
            guard d < 5, out.count < 45, Date() < end else { return }
            if d > 1, let c = get(e, "AXMenuItemCmdChar") as? String, let k = c.unicodeScalars.first, c.count == 1, k.value > 32, k.value < 127, let t = get(e, "AXTitle") as? String, !t.isEmpty,
               let m = (get(e, "AXMenuItemCmdModifiers") as? NSNumber)?.intValue, m < 8, (get(e, "AXEnabled") as? NSNumber)?.boolValue != false, !("qh".contains(c.lowercased()) && m & 5 == 0) {
                out.append("\(t) \(m & 4 != 0 ? "ctrl+" : "")\(m & 2 != 0 ? "alt+" : "")\(m & 1 != 0 ? "shift+" : "")cmd+\(c.lowercased())"); return
            }
            for k in get(e, "AXChildren") as? [AXUIElement] ?? [] { go(k, d + 1) }
        }
        // 첫 칸은 애플 메뉴라 건너뛴다
        for k in (get(bar as! AXUIElement, "AXChildren") as? [AXUIElement] ?? []).dropFirst() { go(k, 1) }
        return out.isEmpty ? "" : "shortcuts for key: " + out.joined(separator: ", ")
    }
    /// Enter 를 누르면 눌리는 대화상자 기본 버튼의 이름.
    static func defaultButton(_ w: Win) -> String? {
        guard let win = (get(AXUIElementCreateApplication(w.pid), "AXWindows") as? [AXUIElement])?.first(where: { windowID($0) == w.id }), let b = get(win, "AXDefaultButton"), CFGetTypeID(b) == AXUIElementGetTypeID() else { return nil }
        return get(b as! AXUIElement, "AXTitle") as? String
    }
}

extension VMouse {
    private func wait(_ ms: Double) { usleep(useconds_t(ms * 1000)) }
    private func send(_ code: CGKeyCode, _ text: String?, _ f: CGEventFlags) throws {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: code, keyDown: down) else { throw VMError("키 이벤트 생성 실패") }
            if let text { let u = Array(text.utf16); e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
            e.flags = f; Sky.postToPid!(win.pid, e); wait(2)
        }
    }
    /// 사용자가 같은 앱에서 타이핑 중이면 글자가 섞이므로 멈춘다.
    func userTyping(within s: Double) -> Bool {
        Sky.front()?.pid == win.pid && CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) < s
    }
    func wake() throws {
        // 명령을 치는 곳에는 쓰지 않는다. 글자와 Enter 만으로 무엇이든 실행할 수 있다
        let id = NSRunningApplication(processIdentifier: win.pid)?.bundleIdentifier ?? ""
        if ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "com.stablyai.orca"].contains(id) {
            throw VMError("vmouse does not type into terminal apps (\(win.app)); use a shell tool") }
        if userTyping(within: 2) { throw VMError("the user is typing in \(win.app) right now; nothing was typed. Try again later") }
        Sky.tell(window: win.id, active: true, pid: win.pid); wait(30)
    }
    func key(_ name: String, mods: CGEventFlags) throws {
        guard let code = Keys.codes[name] else { throw VMError("모르는 키 \(name)") }
        // 뒤에서 막 켜진 앱은 창을 한 번 누르기 전까지 메뉴 단축키를 실행하지 않는다(실측: 텍스트 편집기)
        if mods.contains(.maskCommand), win.layer == 0 { try prime() }
        try send(code, nil, mods); wait(20)   // 글자를 덧붙이면 메뉴 단축키가 실행되지 않는다(실측)
    }
    /// 한 글자씩 친다. 도중에 글자 커서가 다른 칸으로 옮겨가면 바로 멈춘다.
    func type(_ text: String, into e: AXUIElement?, stop: () -> Bool) throws {
        var parts: [String] = []
        for c in text.replacingOccurrences(of: "\r\n", with: "\n") {   // 긴 글은 묶어서 보낸다(이벤트 하나에 20칸까지)
            if c != "\n", text.count > 200, let l = parts.last, l != "\n", l.utf16.count + String(c).utf16.count <= 20 { parts[parts.count - 1].append(c) } else { parts.append(String(c)) }
        }
        var done = 0
        for (i, p) in parts.enumerated() {
            if stop() { throw VMError("cancelled after \(done) characters") }
            if userTyping(within: 0.3) { throw VMError("stopped after \(done) characters because the user started typing in \(win.app)") }
            if i % 8 == 0, let e, !Access.holds(e, win) { throw VMError("stopped after \(done) characters because the keyboard focus moved to another field; call read again") }
            // 줄바꿈은 ⇧Enter 로 보낸다. 채팅 앱에서 그냥 Enter 는 전송이다
            if p == "\n" { try send(36, nil, .maskShift) } else { try send(0, p, []) }
            done += p.count; wait(p.count > 1 ? 12 : 2)
        }
        wait(30)
    }
}
