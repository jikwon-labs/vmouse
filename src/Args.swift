// AI 가 준 값을 한 곳에서 다듬고 거른다. 뜻이 분명하면 맞는 모양으로 바꾸고, 모르는 값은 아무것도 하기 전에 거절한다.
// 예전에는 모르는 값을 조용히 기본값으로 바꿔서, 우클릭하라는 요청이 왼쪽 클릭이 되기도 했다.
import Cocoa

enum Args {
    private static let numbers: Set = ["window_id", "element", "from_element", "to_element", "x", "y", "dx", "dy", "count", "limit", "duration_ms", "timeout", "last", "days"]

    private static let texts: Set = ["find", "role", "near", "app", "from", "to", "query", "then_read", "name", "expect", "rule", "ask"]
    /// vmouse 가 저장한 작업을 다시 할 때 속에서 쓰는 값.
    private static let own: Set = ["site", "patient", "window_id"]

    /// known 은 이 도구가 받는 값의 이름. 모르는 이름을 조용히 넘기면 AI 는 됐다고 믿고, 하려던 것과 다른 일이 벌어진다.
    static func tidy(_ name: String, _ raw: [String: Any], known: Set<String>? = nil) throws -> [String: Any] {
        var a = raw.filter { !($0.value is NSNull) }
        if let known = known ?? fields[name], let odd = a.keys.sorted().first(where: { !known.contains($0) && !own.contains($0) }) { throw VMError("\(name) has no argument \"\(odd.prefix(40))\"; it takes \(known.sorted().joined(separator: ", ")); nothing was done") }
        for k in texts { if let n = a[k] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { a[k] = n.stringValue } else if let v = a[k], !(v is String) { throw VMError("\(k) must be text; nothing was done") } }   // 계산기의 7 을 숫자로 적기도 한다
        if let r = a["role"] as? String { a["role"] = role(r) }
        for (k, v) in a where numbers.contains(k) { a[k] = try number(k, v) }
        if let v = a["button"] {
            guard let s = (v as? String)?.lowercased(), Button(rawValue: s) != nil else { throw VMError("button must be left, right or middle; nothing was done") }; a["button"] = s
        }
        if let v = a["modifiers"] {
            guard let l = v as? [String] ?? (v as? String).map({ $0.split { "+, ".contains($0) }.map(String.init) }) else { throw VMError("modifiers must be a list of cmd, shift, alt, ctrl; nothing was done") }
            _ = try flags(l); a["modifiers"] = l
        }
        for k in ["replace", "gone"] { if let v = a[k] {
            guard let b = (v as? NSNumber)?.boolValue ?? ["true": true, "yes": true, "1": true, "on": true, "false": false, "no": false, "0": false, "off": false, "": false][(v as? String ?? "?").lowercased()] else { throw VMError("\(k) must be true or false; nothing was done") }; a[k] = b
        } }
        if let n = (a["count"] as? NSNumber)?.doubleValue { let top = name == "key" ? 30.0 : 3; guard n >= 1, n <= top, n == n.rounded() else { throw VMError("count must be 1 to \(Int(top)) for \(name)\(name == "click" ? "; to press a button many times, use names with it repeated" : ""); nothing was done") } }
        if let v = a["region"] { guard let l = v as? [Any], l.count == 4, let n = try? l.map({ try number("region", $0) }) else { throw VMError("region must be [x, y, width, height] in window coordinates") }; a["region"] = n }
        if let v = a["path"] {
            guard let l = v as? [[Any]], l.count >= 2, l.allSatisfy({ $0.count == 2 }), let n = try? l.map({ try $0.map { try number("path", $0) } }) else { throw VMError("path must be a list of two or more [x, y] points; nothing was done") }; a["path"] = n
        }
        if name == "type", let n = a["text"] as? NSNumber { a["text"] = n.stringValue }
        if name == "key", let v = a["key"] {
            guard let s = v as? String ?? (v as? NSNumber)?.stringValue else { throw VMError("key must be text, for example enter or s; nothing was done") }
            let k = try Keys.parse(s, a["modifiers"] as? [String] ?? []); a["key"] = k.key; a["modifiers"] = k.mods
        }
        if name == "steps", let v = a["steps"] {
            // 목록을 글자로 적거나 동작 하나를 목록 없이 적기도 한다
            var got = v; if let s = v as? String, let j = try? JSONSerialization.jsonObject(with: Data(s.utf8)) { got = j }; if let one = got as? [String: Any] { got = [one] }
            guard var l = got as? [[String: Any]] else { throw VMError("steps must be a list of actions, for example [{\"action\": \"click\", \"find\": \"OK\"}]; nothing was done") }
            // 앱은 묶음에 하나다. 동작마다 다르게 적은 것을 무시하면 엉뚱한 앱을 누른다
            let apps = Set(l.compactMap { ($0["app"] as? String)?.lowercased() }); if a["app"] == nil, a["window_id"] == nil, apps.count == 1, l.allSatisfy({ $0["app"] != nil }) { a["app"] = l[0]["app"] }
            if let odd = l.firstIndex(where: { s in (s["app"] as? String).map { $0.lowercased() != (a["app"] as? String)?.lowercased() } ?? false }) { throw VMError("step \(odd + 1) names another app; one steps call works in one app, given beside steps. Use one call for each app; nothing was done") }
            for i in l.indices { l[i]["app"] = nil }
            a["steps"] = try l.enumerated().map { i, s in
                do { let kind = s["action"] as? String ?? "", t = try tidy(kind, s, known: fields["step"]); try need(kind, t); return t }
                catch { let e = "\(error)".replacingOccurrences(of: "; nothing was done", with: ""); throw VMError("step \(i + 1): \(e); nothing was done") }
            }
        } else { try need(name, a) }
        return a
    }
    /// 종류를 접근성 이름이나 한국어로 적어도 알아듣는다.
    static func role(_ s: String) -> String {
        let k = s.trimmingCharacters(in: .whitespaces), bare = k.hasPrefix("AX") ? String(k.dropFirst(2)) : k
        return kinds[bare.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")] ?? bare
    }
    private static let kinds = ["버튼": "Button", "단추": "Button", "btn": "Button", "링크": "Link", "a": "Link", "hyperlink": "Link", "체크박스": "CheckBox", "체크상자": "CheckBox", "checkbox": "CheckBox", "라디오": "RadioButton", "라디오버튼": "RadioButton", "radio": "RadioButton", "radiobutton": "RadioButton",
                                "메뉴항목": "MenuItem", "menuitem": "MenuItem", "option": "MenuItem", "메뉴버튼": "MenuButton", "menubutton": "MenuButton", "선택상자": "PopUpButton", "드롭다운": "PopUpButton", "dropdown": "PopUpButton", "select": "PopUpButton", "popupbutton": "PopUpButton", "popup": "PopUpButton",
                                "콤보박스": "ComboBox", "combobox": "ComboBox", "입력칸": "TextField", "텍스트필드": "TextField", "textfield": "TextField", "textbox": "TextField", "input": "TextField", "textarea": "TextArea", "텍스트영역": "TextArea", "슬라이더": "Slider", "slider": "Slider", "탭": "Tab", "tab": "Tab", "줄": "Row", "row": "Row", "스위치": "Switch", "switch": "Switch", "button": "Button", "link": "Link"]
    /// 숫자를 글자로 적어도 받는다. 터무니없이 큰 수는 정수로 바꾸다가 프로그램이 죽으므로 여기서 거른다.
    private static func number(_ k: String, _ v: Any) throws -> NSNumber {
        let n: NSNumber? = v is String ? Double((v as! String).trimmingCharacters(in: CharacterSet(charactersIn: "[] "))).map { NSNumber(value: $0) } : CFGetTypeID(v as CFTypeRef) == CFBooleanGetTypeID() ? nil : v as? NSNumber
        guard let n, n.doubleValue.isFinite, abs(n.doubleValue) <= Double(UInt32.max) else { throw VMError("\(k) must be a number in a normal range; nothing was done") }
        return n
    }
    /// 동작마다 꼭 있어야 하는 값. 묶음의 세 번째 동작이 잘못됐다고 두 번째까지 하고 멈추는 일이 없게 먼저 본다.
    private static func need(_ name: String, _ a: [String: Any]) throws {
        func has(_ k: String) -> Bool { if let s = a[k] as? String { return !s.isEmpty }; if let l = a[k] as? [Any] { return !l.isEmpty }; return a[k] != nil }
        let spot = has("element") || has("find") || (has("x") && has("y"))
        switch name {
        case "click": guard spot || has("names") || has("menu") else { throw VMError("click needs element, find, names, menu, or x and y; nothing was done") }
        case "scroll":
            guard [a["dx"], a["dy"]].contains(where: { ($0 as? NSNumber)?.doubleValue ?? 0 != 0 }) else { throw VMError("scroll needs dy or dx; negative dy scrolls down; nothing was done") }
        case "drag": guard has("path") || ((has("from_element") || has("from")) && (has("to_element") || has("to"))) else { throw VMError("drag needs from and to (names), from_element and to_element, or path; nothing was done") }
        case "type": guard a["text"] is String else { throw VMError("type needs text; nothing was done") }
        case "key": guard has("key") else { throw VMError("key needs key; nothing was done") }
        case "wait": guard has("text") else { throw VMError("wait needs text: what must appear, or with gone what must disappear; nothing was done") }
        default: break
        }
    }
}

extension Keys {
    private static let names = ["arrowleft": "left", "arrowright": "right", "arrowup": "up", "arrowdown": "down", "leftarrow": "left", "rightarrow": "right", "uparrow": "up", "downarrow": "down", "pgup": "pageup", "pgdn": "pagedown", "del": "delete", "spacebar": "space", "plus": "+", "minus": "-"]
    /// ⇧ 를 누르고 쳐야 나오는 글자. 앱의 메뉴는 이런 글자를 그대로 단축키로 적어 둔다(도움말 ⌘?, 다음 탭 ⌘}).
    static let shifted: [String: String] = ["+": "=", "?": "/", "{": "[", "}": "]", ":": ";", "\"": "'", "<": ",", ">": ".", "_": "-", "|": "\\", "~": "`", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0"]
    private static let mods = ["cmd": "cmd", "command": "cmd", "meta": "cmd", "super": "cmd", "shift": "shift", "alt": "alt", "option": "alt", "opt": "alt", "ctrl": "ctrl", "control": "ctrl"]
    /// "cmd+s" 처럼 한 덩어리로 적은 것도 키와 보조키로 나눈다. read 가 단축키를 이 모양으로 알려 준다.
    static func parse(_ raw: String, _ given: [String]) throws -> (key: String, mods: [String]) {
        var k = raw.trimmingCharacters(in: .whitespaces).lowercased(), m = given
        func add(_ s: String) { if !m.contains(where: { mods[$0.lowercased()] == s }) { m.append(s) } }
        for (sign, s) in [("⌘", "cmd"), ("⇧", "shift"), ("⌥", "alt"), ("⌃", "ctrl")] where k.count > 1 && k.contains(sign) { k = k.replacingOccurrences(of: sign, with: ""); add(s) }
        while k.count > 1, let i = k.firstIndex(of: "+"), i != k.startIndex, let s = mods[String(k[..<i])] { add(s); k = String(k[k.index(after: i)...]) }
        k = names[k] ?? names[k.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")] ?? (codes[k.replacingOccurrences(of: "_", with: "")] != nil && k.count > 1 ? k.replacingOccurrences(of: "_", with: "") : k)
        if let base = shifted[k] { k = base; add("shift") }
        guard codes[k] != nil else { throw VMError("unknown key \"\(raw)\"; nothing was done") }
        return (k, m)
    }
}
