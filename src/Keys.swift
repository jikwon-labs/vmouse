// 창 하나에만 보내는 키보드. 사용자의 키보드 입력 줄기에는 아무것도 넣지 않는다.
// 글자는 자판 조합이 아니라 완성된 글자로 보내므로 한글 자판이 켜져 있어도 깨지지 않는다.
import Cocoa
import ApplicationServices
import Carbon.HIToolbox

enum Keys {
    /// AI 의 글자를 마지막으로 보낸 때.
    static var sent = Date.distantPast
    /// 사용자가 지금 글자 키를 누르고 있는지. 마지막으로 친 시각은 0.1~0.5초 늦게 바뀌지만 이것은 1ms 만에 바뀐다(실측). 보조키는 뺀다.
    static func down() -> Bool { (0..<128).contains { !(54...63).contains($0) && CGEventSource.keyState(.hidSystemState, key: CGKeyCode($0)) } }
    static let codes: [String: CGKeyCode] = {
        var m: [String: CGKeyCode] = ["enter": 36, "return": 36, "tab": 48, "space": 49, "delete": 51, "backspace": 51, "esc": 53, "escape": 53, "forwarddelete": 117, "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
            "left": 123, "right": 124, "down": 125, "up": 126, "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111]
        for (c, k) in zip("asdfhgzxcvbqweryt123465=97-80]ou[ip", [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35] as [CGKeyCode]) { m[String(c)] = k }
        for (c, k) in zip("lj'k;\\,/nm.`", [37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 50] as [CGKeyCode]) { m[String(c)] = k }
        return m
    }()
    /// 지금 켜진 자판에서 이 글자가 있는 자리. 앱은 자리 번호를 그 자판의 글자로 읽으므로, 프랑스어 자판에서 z 자리를 그대로 누르면 ⌘Z 가 창을 닫는 ⌘W 가 된다.
    static func place(_ k: String, shift: Bool) throws -> (code: CGKeyCode, shift: Bool) {
        guard k.count == 1, let base = codes[k] else { guard let c = codes[k] else { throw VMError("unknown key \"\(k)\"; nothing was done") }; return (c, shift) }
        // 입력 소스 함수는 메인 스레드에서만 불러야 한다
        let data = Thread.isMainThread ? layout() : DispatchQueue.main.sync(execute: layout)
        return try data.map { try place(k, shift: shift, base: base, in: $0) } ?? (base, shift)
    }
    private static func layout() -> Data? {
        guard let s = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(), let p = TISGetInputSourceProperty(s, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data
    }
    /// 자판 정보 하나에서 글자의 자리를 찾는다.
    static func place(_ k: String, shift: Bool, base: CGKeyCode, in data: Data) throws -> (code: CGKeyCode, shift: Bool) {
        func char(_ c: CGKeyCode, _ mods: Int) -> String {
            var dead: UInt32 = 0, n = 0, out = [UniChar](repeating: 0, count: 4)
            let e = data.withUnsafeBytes { UCKeyTranslate($0.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self), c, UInt16(kUCKeyActionDown), UInt32(mods >> 8), UInt32(LMGetKbdType()), OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &dead, 4, &n, &out) }
            return e == noErr ? String(utf16CodeUnits: out, count: n).lowercased() : ""
        }
        // ⇧ 로 나오는 글자는 ⇧ 를 누른 자판에서 먼저 찾는다(⌘? 는 자판마다 자리가 다르다)
        if shift, let up = shifted.first(where: { $0.value == k })?.key, char(base, shiftKey) != up, let c = all.first(where: { char($0, shiftKey) == up }) { return (c, true) }
        // ⌘ 를 누르면 글자가 달라지는 자판도 있다(Dvorak - QWERTY ⌘, 러시아어). 그래서 ⌘ 를 누른 것을 먼저 본다
        for m in [cmdKey, 0] { if char(base, m) == k { return (base, shift) }; if let c = all.first(where: { char($0, m) == k }) { return (c, shift) } }
        if let c = all.first(where: { char($0, shiftKey) == k }) { return (c, true) }   // 프랑스어 자판의 숫자와 마침표
        // 로마자가 없는 자판은 앱이 자리로 알아듣는다. 다른 로마자가 나오는 자리면 엉뚱한 명령이 되므로 누르지 않는다
        let got = char(base, cmdKey); guard !(got.count == 1 && got.first!.isASCII && got.first!.isLetter) else { throw VMError("the user's keyboard layout has no \"\(k)\" key, so this shortcut would run another command; nothing was done. Use click with menu instead") }
        return (base, shift)
    }
    private static let all: [CGKeyCode] = (0...50).filter { ![36, 48, 49].contains($0) }
    static func label(_ key: String, _ f: CGEventFlags) -> String {
        (f.contains(.maskControl) ? "⌃" : "") + (f.contains(.maskAlternate) ? "⌥" : "") + (f.contains(.maskShift) ? "⇧" : "") + (f.contains(.maskCommand) ? "⌘" : "") + (key.count == 1 ? key.uppercased() : key.capitalized)
    }
}

/// 지금 글자를 받는 자리. 접근성으로 알 수 있는 만큼만 채운다.
struct Focus { let el: AXUIElement, role: String, sub: String, name: String, web: Bool, shell: Bool, hints: String   // shell 은 웹 터미널(xterm)의 입력칸, hints 는 이름과 설명과 안내 글을 모두 이은 것
    var text: Bool { ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role) || (web && role == "AXIncrementor") }   // 크롬은 숫자 칸과 날짜 칸을 Incrementor 로 알려 준다
    var secret: Bool { sub == "AXSecureTextField" || Focus.isSecret(hints) }
    /// Enter 를 쳐도 찾기만 하는 칸. "이메일 주소" 같은 이름은 넣지 않는다. 그런 칸의 Enter 는 제출이다.
    var search: Bool { let n = name.lowercased(); return sub == "AXSearchField" || role == "AXSearchField" || (!many && ["검색", "search", "検索", "搜索"].contains { n.contains($0) }) }
    var terminal: Bool { shell || Focus.isTerminal(name) }
    /// 여러 줄을 쓰는 칸인지. 한 줄짜리 칸에서 ⇧Enter 는 줄바꿈이 아니라 제출이 되기도 한다.
    var many: Bool { role == "AXTextArea" }
    /// 편집기 안의 터미널은 "Terminal 1, zsh", "터미널 1" 처럼 적힌다. "Terminal size" 나 "터미널 주소" 는 그냥 칸이다.
    static func isTerminal(_ name: String) -> Bool { name.range(of: "^(?:terminal|터미널|ターミナル|终端|終端)(?: input| 입력)?(?:\\s*[0-9]+)?\\s*(?:$|[,:(–-])", options: [.regularExpression, .caseInsensitive]) != nil }
    /// 가려지지 않는 칸이어도 비밀번호, 카드 번호, 인증 번호를 받는 칸인지.
    static func isSecret(_ s: String) -> Bool {
        func has(_ p: String) -> Bool { s.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        return has("비밀 ?번호|패스워드|(?:^|[^가-힣])암호(?!화)|카드 ?번호|보안 ?코드|인증 ?(?:번호|코드)|주민(?:등록)? ?번호|\\b(?:password|passcode|passphrase|card ?number|cvc2?|cvv2?|security code|verification code|one.time (?:code|password)|otp|pin(?: code| number)?)\\b|パスワード|カード番号|密码|密碼|验证码|驗證碼")
            && !has("비밀 ?번호 ?(?:찾기|힌트|질문)|검색|password (?:hint|manager)|search")
    }
}

extension Access {
    static func focus(of e: AXUIElement) -> Focus {
        func s(_ a: String) -> String { get(e, a) as? String ?? "" }
        let role = s("AXRole"), all = [s("AXTitle"), s("AXDescription"), s("AXPlaceholderValue")].filter { !$0.isEmpty }, name = all.first ?? ""
        var web = false, up: AXUIElement? = e
        for _ in 0..<40 { guard let q = up.flatMap({ get($0, "AXParent") }), CFGetTypeID(q) == AXUIElementGetTypeID() else { break }; up = (q as! AXUIElement); if get(up!, "AXRole") as? String == "AXWebArea" { web = true; break } }
        return Focus(el: e, role: role, sub: s("AXSubrole"), name: name, web: web, shell: (get(e, "AXDOMClassList") as? [String])?.contains { $0.hasPrefix("xterm") } ?? false, hints: all.joined(separator: " / "))
    }
    static func focused(_ w: Win) throws -> Focus? {
        let a = AXUIElementCreateApplication(w.pid); AXUIElementSetMessagingTimeout(a, 1.5)
        guard let v = get(a, "AXFocusedUIElement"), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        let e = v as! AXUIElement
        if let field, field.win == w.id, !CFEqual(field.el, e), popup(e, w), get(field.el, "AXFocused") as? Bool == true { return focus(of: field.el) }
        // 시트 안의 칸은 창 번호가 본창과 다르고, 맥이 따로 띄우는 저장 창의 칸은 화면 목록에 없는 번호를 갖는다. 다른 보통 창일 때만 막는다
        if let id = windowID(e), id != w.id, !inSheet(e), listWindows(only: id).contains(where: { $0.id == id && $0.onScreen }) { throw VMError("the keyboard focus of \(w.app) is in another window (\(id)); click a field in window \(w.id) first or pass element") }
        return focus(of: e)
    }
    /// 글자를 받을 프로세스. 맥의 파일 열기와 저장 창은 겉만 그 앱의 창이고 속은 따로 도는 서비스라, 앱에 키를 보내면 뒤에 있는 본창이 받는다(실측: 크롬의 ⌘⇧G 가 페이지에서 찾기를 열었다).
    static func keyTarget(_ w: Win) -> pid_t {
        let sheet = root(w).map { get($0, "AXRole") as? String == "AXSheet" || !sheets(of: $0).isEmpty } == true
        for _ in 0..<15 {
            let all = listWindows(all: true), panels = all.filter { h in h.pid != w.pid && h.frame.height > 100 && NSRunningApplication(processIdentifier: h.pid)?.bundleIdentifier == "com.apple.appkit.xpc.openAndSavePanelService" }
            guard !panels.isEmpty else { return w.pid }
            let mine = all.filter { $0.pid == w.pid && $0.onScreen && $0.frame.height > 100 }
            // 창이 내려오는 동안에는 겉과 속의 자리가 잠깐 다르다. 그때 앱에 보내면 엉뚱한 곳이 받으므로 맞을 때까지 기다린다
            if let s = panels.first(where: { h in mine.contains { $0.frame == h.frame && ($0.id == w.id || sheet) } }) { return s.pid }
            guard sheet else { return w.pid }; usleep(50_000)
        }
        return w.pid
    }
    /// 앱 안에서 지금 글자를 받는 창.
    static func focusedWindow(_ pid: pid_t) -> UInt32? {
        let a = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(a, 0.3)
        return get(a, "AXFocusedWindow").flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? windowID($0 as! AXUIElement) : nil }
    }
    /// 앱 안에서 이 창을 맨 위로 올려 글자를 받게 한다.
    static func raise(_ id: UInt32, of pid: pid_t) {
        let a = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(a, 0.5)
        if let e = (get(a, "AXWindows") as? [AXUIElement])?.first(where: { windowID($0) == id }) { AXUIElementPerformAction(e, "AXRaise" as CFString) }
    }
    /// 요소에 글자 커서를 둔다. 됐는지 다시 읽어서 확인한다.
    static func setFocus(_ e: AXUIElement, _ w: Win) -> Bool {
        AXUIElementSetAttributeValue(e, "AXFocused" as CFString, kCFBooleanTrue)
        for _ in 0..<40 { usleep(10_000); if holds(e, w) { return true } }
        return false
    }
    static func holds(_ e: AXUIElement, _ w: Win) -> Bool {
        guard let v = get(AXUIElementCreateApplication(w.pid), "AXFocusedUIElement"), CFGetTypeID(v) == AXUIElementGetTypeID() else { return false }
        guard CFEqual(v, e) || (popup(v as! AXUIElement, w) && get(e, "AXFocused") as? Bool == true) else { return false }
        field = (w.id, e); return true
    }
    /// 마지막으로 글자 커서가 있는 것을 확인한 칸.
    private static var field: (win: UInt32, el: AXUIElement)?
    /// 칸 밑에 펼쳐진 추천 목록인지. 크롬은 목록이 뜨면 초점이 목록의 첫 항목에 있다고 알려 주지만, 글자는 그대로 칸이 받는다(실측).
    private static func popup(_ e: AXUIElement, _ w: Win) -> Bool {
        guard let id = windowID(e), id != w.id else { return false }
        return listWindows(only: id).contains { $0.id == id && $0.pid == w.pid && $0.layer >= 101 }
    }
    /// 친 글자가 칸에 다 들어올 때까지 기다린 뒤 값을 읽는다. 값이 잠깐 그대로면 다 들어온 것으로 본다.
    static func settled(_ e: AXUIElement, from before: String?) -> String? {
        var v = value(e), same = 0
        for _ in 0..<30 { usleep(15_000); let n = value(e); same = n == v ? same + 1 : 0; v = n; if same >= (v == before ? 12 : 3) { break } }
        return v
    }
    static func value(_ e: AXUIElement) -> String? { let v = get(e, "AXValue"); return v as? String ?? (get(e, "AXRole") as? String == "AXIncrementor" ? (v as? NSNumber)?.stringValue : nil) }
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
        // ⌘⇧/ 는 메뉴에 "?" 로 적혀 있다. ⇧ 를 글자에 넣어 적은 것과 따로 적은 것을 모두 본다
        let up = mods.contains(.maskShift) ? Keys.shifted.first { $0.value == key }?.key : nil
        func go(_ e: AXUIElement, _ d: Int) -> String? {
            guard d < 7, Date() < end else { return nil }
            if let c = (get(e, "AXMenuItemCmdChar") as? String)?.lowercased(), c == key || c == up, let m = (get(e, "AXMenuItemCmdModifiers") as? NSNumber)?.intValue, m == want || (c == up && m == want & ~1) { return get(e, "AXTitle") as? String }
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
    private static func kids(_ e: AXUIElement) -> [AXUIElement] { get(e, "AXChildren") as? [AXUIElement] ?? [] }
    private static func title(_ e: AXUIElement) -> String { get(e, "AXTitle") as? String ?? "" }
    private static func bar(_ w: Win) -> AXUIElement? {
        let a = AXUIElementCreateApplication(w.pid); AXUIElementSetMessagingTimeout(a, 1.5)
        guard let b = get(a, "AXMenuBar"), CFGetTypeID(b) == AXUIElementGetTypeID() else { return nil }; return (b as! AXUIElement)
    }
    /// 화면 맨 위 메뉴 막대의 항목을 이름 순서로 찾는다. 뒤에 있는 앱의 메뉴는 화면에 없어 마우스로는 누를 수 없다.
    static func menuItem(_ path: [String], in w: Win) throws -> AXUIElement {
        guard path.count >= 2, var e = bar(w) else { throw VMError(path.count < 2 ? "menu needs the menu and its item, for example [\"보기\", \"기록 보기\"]" : "\(w.app) has no menu bar") }
        func plain(_ s: String) -> String { s.replacingOccurrences(of: "…", with: "").replacingOccurrences(of: "...", with: "").trimmingCharacters(in: .whitespaces) }
        for (i, p) in path.enumerated() {
            let all = i == 0 ? kids(e) : kids(e).flatMap(kids), hits = all.filter { plain(title($0)).compare(plain(p), options: .caseInsensitive) == .orderedSame }
            guard hits.count == 1 else { throw VMError((hits.isEmpty ? "no menu item \"\(p)\"" : "\(hits.count) menu items are named \"\(p)\"") + "; there are: " + all.map(title).filter { !$0.isEmpty }.prefix(40).joined(separator: ", ")) }
            e = hits[0]
        }
        if !kids(e).isEmpty { throw VMError("\"\(path.last!)\" opens a submenu; add one of: " + kids(e).flatMap(kids).map(title).filter { !$0.isEmpty }.prefix(40).joined(separator: ", ")) }
        if (get(e, "AXEnabled") as? NSNumber)?.boolValue == false { throw VMError("menu item \"\(path.joined(separator: " > "))\" is disabled now") }
        return e
    }
    /// 메뉴 명령은 앱의 주 창에 적용된다. 다른 창이 주 창이면 이 창으로 바꾼다.
    static func makeMain(_ w: Win) -> Bool {
        let a = AXUIElementCreateApplication(w.pid)
        func now() -> UInt32? { get(a, "AXMainWindow").flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? windowID($0 as! AXUIElement) : nil } }
        if let id = now(), id != w.id, let e = (get(a, "AXWindows") as? [AXUIElement])?.first(where: { windowID($0) == w.id }) {
            AXUIElementSetAttributeValue(e, "AXMain" as CFString, kCFBooleanTrue)
            for _ in 0..<20 { usleep(20_000); if now() == w.id { return true } }; return false
        }
        return true
    }
    /// 단축키가 없어 메뉴로만 할 수 있는 일. 브라우저는 방문 기록과 북마크가 섞이므로 알려 주지 않는다.
    static func menuOnly(_ w: Win) -> String {
        guard w.layer == 0, !isBrowser(w), let b = bar(w) else { return "" }
        var out: [String] = []; let end = Date().addingTimeInterval(0.3)
        func go(_ e: AXUIElement, _ path: [String]) {
            var n = 0
            for i in kids(e).flatMap(kids) {
                guard out.count < 25, n < 8, Date() < end else { return }
                let t = title(i); guard !t.isEmpty, (get(i, "AXEnabled") as? NSNumber)?.boolValue != false, (get(i, "AXMenuItemCmdChar") as? String ?? "").isEmpty else { continue }
                if kids(i).isEmpty { out.append((path + [t]).joined(separator: " > ")); n += 1 } else if path.count < 2 { go(i, path + [t]) }
            }
        }
        for m in kids(b).dropFirst(2) where !["윈도우", "창", "Window", "도움말", "Help"].contains(title(m)) { go(m, [title(m)]) }
        return out.isEmpty ? "" : "menu bar items for menu: " + out.joined(separator: "; ")
    }
    /// Enter 를 누르면 눌리는 대화상자 기본 버튼의 이름.
    static func defaultButton(_ w: Win) -> String? {
        // 시트나 경고 창이 떠 있으면 Enter 는 그쪽으로 간다
        let tops = dialogs(of: w).compactMap { root($0) } + (root(w).map { sheets(of: $0) + [$0] } ?? [])
        return tops.lazy.compactMap { t in get(t, "AXDefaultButton").flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? get($0 as! AXUIElement, "AXTitle") as? String : nil } }.first
    }
}

extension VMouse {
    private func wait(_ ms: Double) { usleep(useconds_t(ms * 1000)) }
    private func send(_ code: CGKeyCode, _ text: [UniChar]?, _ f: CGEventFlags, to pid: pid_t) throws {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: code, keyDown: down) else { throw VMError("macOS could not create the key event; try again", ko: "키 이벤트를 만들지 못했습니다") }
            if let u = text { e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
            e.flags = f; Keys.sent = Date(); Sky.postToPid!(pid, e); wait(2)
        }
    }
    /// 사용자가 같은 앱에서 타이핑 중이면 글자가 섞이므로 멈춘다.
    func userTyping(within s: Double) -> Bool {
        #if TESTING
        if FileManager.default.fileExists(atPath: "out/typing") { return true }   // 시험에서 타이핑을 흉내 낸다
        #endif
        return Sky.front()?.pid == win.pid && CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) < s
    }
    /// 클릭하면 글자 커서가 옮겨간다. 사용자가 이 앱에서 타이핑 중이면 멈출 때까지 잠깐 기다린다.
    /// anywhere: 뒤에 있는 앱이 메뉴를 펼치면 맥이 키보드를 그 메뉴로 넘긴다(StealKeyFocus). 그래서 메뉴를 펼칠 때는 사용자가 어느 앱에서든 치고 있지 않아야 한다.
    func waitForUser(anywhere: Bool = false, stop: () -> Bool) throws {
        let end = Date().addingTimeInterval(anywhere ? 20 : 6); var last = Date.distantPast
        // 방금 치기 시작한 것은 마지막으로 친 시각에 아직 안 나타난다. 잠깐 지켜보고, 손이 멈춘 지 1.5초가 지나야 한다
        func busy() -> Bool {
            if userTyping(within: 1.5) { return true }; guard anywhere else { return false }
            for _ in 0..<50 { if Keys.down() { last = Date(); return true }; usleep(5_000) }
            return min(Date().timeIntervalSince(last), CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)) < 1.5
        }
        while busy() {
            if stop() { throw VMError("cancelled") }
            guard Date() < end else { throw VMError(anywhere ? "the user keeps typing, and opening a menu in \(win.app) would take their keyboard, so nothing was clicked. Try again later" : "the user is typing in \(win.app) right now, so nothing was clicked. Try again later") }
            usleep(100_000)
        }
    }
    func wake() throws {
        // 명령을 치는 곳에는 쓰지 않는다. 글자와 Enter 만으로 무엇이든 실행할 수 있다
        let id = NSRunningApplication(processIdentifier: win.pid)?.bundleIdentifier ?? ""
        if ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "com.stablyai.orca", "dev.warp.Warp-Preview", "co.zeit.hyper", "org.tabby", "com.raphaelamorim.rio", "com.cmuxterm.app"].contains(id) {
            throw VMError("vmouse does not type into terminal apps (\(win.app)); use a shell tool") }
        if userTyping(within: 2) { throw VMError("the user is typing in \(win.app) right now; nothing was typed. Try again later") }
        Sky.tell(window: win.id, active: true, pid: win.pid); wait(30)
    }
    func key(_ name: String, mods: CGEventFlags) throws {
        var mods = mods; let at = try Keys.place(name, shift: mods.contains(.maskShift)); if at.shift { mods.insert(.maskShift) }
        let pid = Access.keyTarget(win)
        // 뒤에서 막 켜진 앱은 창을 한 번 누르기 전까지 메뉴 단축키를 실행하지 않는다(실측: 텍스트 편집기)
        if mods.contains(.maskCommand), win.layer == 0, pid == win.pid { try rouse() }
        KeyShield.shared.brace(); try send(at.code, nil, mods, to: pid); wait(20)   // 글자를 덧붙이면 메뉴 단축키가 실행되지 않는다(실측)
    }
    /// 한 글자씩 친다. 도중에 글자 커서가 다른 칸으로 옮겨가면 바로 멈춘다.
    /// web: 크롬 계열은 이모지 하나만 든 키 신호를 버릴 때가 있다(한글 자판에서 실측). 이모지는 속으로 여러 칸이라 한 칸씩 나눠 보내면 들어간다.
    func type(_ text: String, into e: AXUIElement?, web: Bool, stop: () -> Bool) throws {
        let pid = Access.keyTarget(win); var parts: [String] = []
        for c in text.replacingOccurrences(of: "\r\n", with: "\n") {   // 20자가 넘으면 묶어서 보낸다(이벤트 하나에 20칸까지). 한 글자씩과 똑같이 들어가고 3배 빠르다(실측). 짧은 글은 전화번호처럼 칠 때마다 모양을 바꾸는 칸일 수 있어 한 글자씩 친다
            if c != "\n", text.count > 20, !(web && String(c).utf16.count > 1), let l = parts.last, l != "\n", !(web && l.count == 1 && l.utf16.count > 1), l.utf16.count + String(c).utf16.count <= 20 { parts[parts.count - 1].append(c) } else { parts.append(String(c)) }
        }
        var done = 0
        for (i, p) in parts.enumerated() {
            if stop() { throw VMError("cancelled after \(done) characters") }
            // 사용자가 치기 시작하면 키보드가 사용자의 창으로 돌아간다. 한 글자라도 더 보내면 그 창에 섞인다
            if userTyping(within: 0.3) || (Sky.front()?.pid == win.pid && (Keys.down() || Date().timeIntervalSince(KeyShield.shared.typed) < 0.3)) { throw VMError("stopped after \(done) characters because the user started typing in \(win.app)") }
            if i % 8 == 0, let e, !Access.holds(e, win) { throw VMError("stopped after \(done) characters because the keyboard focus moved to another field; call read again") }
            // 줄바꿈은 ⇧Enter 로 보낸다. 채팅 앱에서 그냥 Enter 는 전송이다
            if p == "\n" { try send(36, nil, .maskShift, to: pid) } else if web, p.count == 1 { for u in p.utf16 { try send(0, [u], [], to: pid) } } else { try send(0, Array(p.utf16), [], to: pid) }
            done += p.count; wait(p.count > 1 ? 12 : 2)
        }
        wait(30)
    }
}
