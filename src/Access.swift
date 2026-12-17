// 접근성으로 창 안의 요소를 읽는다. 데스크톱 앱(AXWindow 아래)과 웹 문서(AXWebArea 아래)를 함께 다룬다.
// 위치와 이름은 접근성에서 얻고, 누르는 것은 VMouse 가 진짜 마우스 이벤트로 한다.
import Cocoa
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow") private func axWindow(_ e: AXUIElement, _ id: UnsafeMutablePointer<UInt32>) -> AXError

struct Node {
    let id: Int, el: AXUIElement, role: String, name: String, value: String, frame: CGRect   // frame 은 화면 좌표
    let visible: Bool, enabled: Bool, control: Bool, web: Bool, dom: String, ident: String   // ident 는 앱 개발자가 붙인 영어 이름(예: Multiply)
}

enum Access {
    private static let attrs = ["AXRole", "AXSubrole", "AXTitle", "AXDescription", "AXValue", "AXPlaceholderValue", "AXHelp", "AXEnabled", "AXPosition", "AXSize", "AXChildren", "AXDOMIdentifier", "AXSelected", "AXIdentifier"]
    private static let controls: Set = ["AXButton", "AXLink", "AXTextField", "AXTextArea", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXComboBox", "AXMenuItem", "AXMenuButton",
                                        "AXSlider", "AXIncrementor", "AXDisclosureTriangle", "AXColorWell", "AXSwitch", "AXTab", "AXScrollBar", "AXRow", "AXMenuBarItem"]
    private static var cache: [Int: (node: Node, window: UInt32, lot: Int)] = [:], next = 1, lots = 0   // lot 은 한 번에 읽은 묶음
    private static var full: Set<pid_t> = [], fullUntil = Date.distantPast
    private static var woken: Set<pid_t> = [], waited: [UInt32: Int] = [:]

    static func get(_ e: AXUIElement, _ a: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
    private static func app(_ pid: pid_t) -> AXUIElement { let a = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(a, 1.5); return a }
    static func windowID(_ e: AXUIElement) -> UInt32? { var id: UInt32 = 0; return axWindow(e, &id) == .success && id != 0 ? id : nil }
    private static func clean(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces) }
    private static func frame(_ p: CFTypeRef?, _ s: CFTypeRef?) -> CGRect {
        var o = CGPoint.zero, z = CGSize.zero
        guard let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return .null }
        guard AXValueGetValue(p as! AXValue, .cgPoint, &o), AXValueGetValue(s as! AXValue, .cgSize, &z) else { return .null }
        return CGRect(origin: o, size: z)
    }
    private static func frame(of e: AXUIElement) -> CGRect { frame(get(e, "AXPosition"), get(e, "AXSize")) }
    static func frame(of e: AXUIElement, in w: Win) -> CGRect { let d = drift(w); return frame(of: e).offsetBy(dx: d.x, dy: d.y) }
    /// 앱이 알고 있는 창 위치와 실제 화면 위치의 차이. macOS 가 창을 다른 모니터에 옮겨 띄우면 앱은 옛 위치를 계속 알려 줄 때가 있다.
    private static func drift(_ w: Win) -> CGPoint {
        guard w.layer == 0, let e = (get(app(w.pid), "AXWindows") as? [AXUIElement])?.first(where: { windowID($0) == w.id }) else { return .zero }
        let f = frame(of: e); guard !f.isNull, abs(f.width - w.frame.width) < 2, abs(f.height - w.frame.height) < 2 else { return .zero }
        return CGPoint(x: w.frame.minX - f.minX, y: w.frame.minY - f.minY)
    }

    /// 창의 맨 위 요소. 우클릭 메뉴처럼 창 목록에 없는 것은 그 자리의 요소에서 거슬러 올라간다.
    private static func root(_ w: Win) -> AXUIElement? {
        func find(_ list: [AXUIElement]) -> AXUIElement? {
            for e in list where windowID(e) == w.id { return e }
            for e in list {
                let sheets = (get(e, "AXChildren") as? [AXUIElement] ?? []).filter { ["AXSheet", "AXPopover", "AXDrawer"].contains(get($0, "AXRole") as? String ?? "") }
                if !sheets.isEmpty, let f = find(sheets) { return f }
            }
            return nil
        }
        if let e = find(get(app(w.pid), "AXWindows") as? [AXUIElement] ?? []) { return e }
        // 메뉴는 AXMenu 까지만 거슬러 올라간다. 메뉴 항목의 창 번호는 메뉴 창이 아니라 메뉴를 연 창의 것이다
        if w.layer > 0 {
            for k in [0.5, 0.35, 0.2, 0.7] {
                var e = hit(w, CGPoint(x: w.frame.width / 2, y: w.frame.height * k))
                for _ in 0..<6 {
                    guard let q = e else { break }
                    if get(q, "AXRole") as? String == "AXMenu" { return q }
                    guard let up = get(q, "AXParent"), CFGetTypeID(up) == AXUIElementGetTypeID() else { break }
                    e = (up as! AXUIElement)
                }
            }
        }
        guard var e = hit(w, CGPoint(x: w.frame.width / 2, y: w.frame.height / 2)) else { return nil }
        while let p = get(e, "AXParent"), CFGetTypeID(p) == AXUIElementGetTypeID() {
            let q = p as! AXUIElement
            if ["AXApplication", "AXWindow"].contains(get(q, "AXRole") as? String ?? "") || windowID(q) != w.id { break }
            e = q
        }
        return e
    }
    /// 창 안 좌표에 있는 요소. 같은 앱의 다른 창이 잡히면 버린다.
    private static func hit(_ w: Win, _ p: CGPoint) -> AXUIElement? {
        var e: AXUIElement?; let d = drift(w)
        guard AXUIElementCopyElementAtPosition(app(w.pid), Float(w.frame.minX + p.x - d.x), Float(w.frame.minY + p.y - d.y), &e) == .success, let e else { return nil }
        if let id = windowID(e), id != w.id, !(w.layer > 0 && ["AXMenu", "AXMenuItem"].contains(get(e, "AXRole") as? String ?? "")) { return nil }
        return e
    }

    struct Reading { var nodes: [Node] = [], web: [String] = [], poor: String?, cut = false, offscreen = 0 }

    /// 스크롤로 가려진 목록 줄은 세기만 한다(파일이 많은 Finder 창은 다 읽으면 5초가 걸린다). deep 을 주면 그 글자가 든 줄만 마저 읽는다.
    static func read(_ w: Win, deep: String? = nil) -> Reading { let r = load(w, deep: deep); if page[w.id] == nil { page[w.id] = site(r) }; return r }
    private static func load(_ w: Win, deep: String?) -> Reading {
        // 앱의 역할을 물어봐야 Chromium 이 웹 정보를 켠다. 창만 물으면 켜질 때도 있고 10초 넘게 안 켜질 때도 있다(실측)
        let kind = chromium(w.pid); if kind != .no { _ = get(app(w.pid), "AXRole") }
        var r = walk(w, deep)
        // Chromium 계열은 누가 물어봐야 웹 정보를 만들기 시작한다. 웹 요소가 아직 없으면 잠깐 기다렸다 다시 읽는다.
        // Electron 은 따로 요청해야 한다. AXEnhancedUserInterface 는 창 관리 앱을 방해할 수 있어 여기서는 쓰지 않는다.
        func empty() -> Bool { !r.nodes.contains(where: \.web) }
        if kind != .no, w.layer == 0, empty(), waited[w.id, default: 0] < 3 {
            waited[w.id, default: 0] += 1
            for i in 0..<9 where empty() {
                if i == 2, kind == .electron, woken.insert(w.pid).inserted { AXUIElementSetAttributeValue(app(w.pid), "AXManualAccessibility" as CFString, kCFBooleanTrue) }
                usleep(300_000); r = walk(w, deep)
            }
        }
        // 기본 모드의 Chromium 은 체크박스와 라디오가 켜졌는지 알려 주지 않는다. 그런 칸이 보일 때만 전체 모드를 켠다
        func unsure() -> Bool { r.nodes.contains { $0.web && $0.visible && $0.value.isEmpty && ["CheckBox", "RadioButton"].contains($0.role) } }
        if kind == .browser, full.contains(w.pid) || unsure() {
            let fresh = full.insert(w.pid).inserted
            if fresh { AXUIElementSetAttributeValue(app(w.pid), "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
            fullUntil = Date().addingTimeInterval(60)
            for _ in 0..<14 where fresh && unsure() { usleep(200_000); r = walk(w, deep) }
        }
        lots += 1; for n in r.nodes { cache[n.id] = (n, w.id, lots) }
        if cache.count > 20_000 { let old = next - 10_000; cache = cache.filter { $0.key >= old } }
        return r
    }
    private enum Engine { case no, browser, electron }
    private static func chromium(_ pid: pid_t) -> Engine {
        guard let u = NSRunningApplication(processIdentifier: pid)?.bundleURL?.appendingPathComponent("Contents/Frameworks"),
              let list = try? FileManager.default.contentsOfDirectory(atPath: u.path) else { return .no }
        if list.contains("Electron Framework.framework") { return .electron }
        // 이름(Chrome, Comet, Aside ...)이 아니라 Chromium 이면 반드시 들어 있는 파일로 알아본다
        return list.contains { n in n.hasSuffix(" Framework.framework") && (n.contains("Chrom") || FileManager.default.fileExists(atPath: u.path + "/" + n + "/Resources/chrome_100_percent.pak")) } ? .browser : .no
    }
    static func isBrowser(_ w: Win) -> Bool { chromium(w.pid) != .no || ["Safari", "Firefox"].contains(w.app) }
    static func owner(of id: Int) -> UInt32? { cache[id]?.window }
    static func known(_ id: Int) -> (name: String, role: String)? { cache[id].map { ($0.node.name, $0.node.role) } }
    /// 동작을 시작할 때 떠 있던 웹 페이지의 사이트. 저장한 작업을 엉뚱한 페이지에서 시작하지 않게 한다.
    static var page: [UInt32: String] = [:]
    static func site(_ r: Reading) -> String { r.web.lazy.compactMap { $0.components(separatedBy: " | ").last }.compactMap { URL(string: $0).flatMap { u in u.host ?? (u.isFileURL ? u.path : nil) } }.first ?? "" }
    /// 켜 둔 설정을 되돌린다.
    static func sleep(_ pid: pid_t) { if woken.remove(pid) != nil { AXUIElementSetAttributeValue(app(pid), "AXManualAccessibility" as CFString, kCFBooleanFalse) } }
    static func sleepAll() { for p in Array(woken) { sleep(p) }; plain() }
    /// 전체 모드는 창 관리 앱의 창 이동을 방해할 수 있어 1분 동안 읽지 않으면 끈다.
    static func plain(ifIdle: Bool = false) {
        guard !full.isEmpty, !ifIdle || Date() > fullUntil else { return }
        for p in full { AXUIElementSetAttributeValue(app(p), "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }; full = []
    }

    /// 이름 없는 링크·버튼은 안쪽 글자를 이름으로 쓴다.
    private static func texts(_ e: AXUIElement, _ d: Int = 0) -> String {
        guard d < 5 else { return "" }
        if get(e, "AXRole") as? String == "AXStaticText" { return get(e, "AXValue") as? String ?? "" }
        return (get(e, "AXChildren") as? [AXUIElement] ?? []).prefix(12).map { texts($0, d + 1) }.filter { !$0.isEmpty }.joined(separator: " ")
    }
    /// Chromium 은 스크롤로 밀려난 요소를 문서 가장자리에 두께 1 이하로 눌린 모양으로 알려 준다. 보이는 것이 아니다.
    private static func edge(_ f: CGRect) -> Bool { (f.width < 2) != (f.height < 2) }
    /// 목록 줄의 첫 칸(이름)에 이 글자가 있는지. 줄을 통째로 읽는 것보다 훨씬 빠르다.
    private static func row(_ e: AXUIElement, has q: String) -> Bool {
        guard let c = (get(e, "AXChildren") as? [AXUIElement])?.first else { return false }
        return (get(c, "AXChildren") as? [AXUIElement] ?? [c]).prefix(4).contains { (get($0, "AXValue") as? String)?.localizedCaseInsensitiveContains(q) ?? false }
    }
    private static func walk(_ w: Win, _ deep: String?) -> Reading {
        var out = Reading(), count = 0
        let end = Date().addingTimeInterval(5)
        let drift = drift(w)
        guard let top = root(w) else { out.poor = "no accessibility window"; return out }
        func go(_ e: AXUIElement, _ clip: CGRect, _ web: Bool, _ inside: String?, _ depth: Int) {
            count += 1
            guard count < 4000, depth < 60, Date() < end else { out.cut = true; return }
            var raw: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(e, attrs as CFArray, AXCopyMultipleAttributeOptions(), &raw) == .success,
                  let v = raw as? [AnyObject], v.count == attrs.count else { return }
            func s(_ i: Int) -> String { clean(v[i] as? String ?? "") }
            let role = s(0), sub = s(1), f = frame(v[8], v[9]).offsetBy(dx: drift.x, dy: drift.y), kids = v[10] as? [AXUIElement] ?? []
            if role == "AXRow", !web, !f.isNull, f.intersection(clip).height < 1, deep.map({ !row(e, has: $0) }) ?? true { out.offscreen += 1; return }
            let isControl = controls.contains(role), isText = ["AXStaticText", "AXHeading", "AXImage"].contains(role), secret = sub == "AXSecureTextField"
            var name = [s(2), s(3)].first { !$0.isEmpty } ?? ""
            if name.isEmpty, isControl, !["AXTextField", "AXTextArea", "AXSlider", "AXScrollBar"].contains(role) { name = clean(texts(e)) }
            if let t = ["AXCloseButton": "close window", "AXMinimizeButton": "minimize window", "AXFullScreenButton": "full screen", "AXZoomButton": "zoom window"][sub] { name = t }
            if name.isEmpty { name = [s(5), s(6)].first { !$0.isEmpty } ?? "" }
            var value = secret ? "(hidden)" : s(4)
            if value.isEmpty, !secret, let n = v[4] as? NSNumber { value = n.stringValue }
            if role == "AXStaticText", name.isEmpty { name = value; value = "" }
            if (v[12] as? NSNumber)?.boolValue == true { value += value.isEmpty ? "selected" : ", selected" }
            if role == "AXWebArea" { out.web.append([s(2), (get(e, "AXURL") as? URL)?.absoluteString ?? ""].filter { !$0.isEmpty }.joined(separator: " | ")) }
            let seen = f.isNull ? CGRect.null : f.intersection(clip)
            let shown = !seen.isNull && seen.width >= 1 && seen.height >= 1 && !(web && edge(f))
            if (isControl && !(role == "AXMenuItem" && name.isEmpty)) || (isText && !name.isEmpty && !(inside?.contains(name) ?? false)) {
                if !shown { out.offscreen += 1 }
                out.nodes.append(Node(id: next, el: e, role: String(role.dropFirst(2)), name: String(name.prefix(120)), value: String(value.prefix(120)),
                                      frame: shown ? seen : f, visible: shown, enabled: (v[7] as? NSNumber)?.boolValue ?? true,
                                      control: isControl, web: web, dom: s(11), ident: s(13)))
                next += 1
            }
            // 스크롤 영역은 보이는 부분만 남긴다
            let inner = role == "AXScrollArea" && !f.isNull ? clip.intersection(f) : clip
            for k in kids { go(k, inner.isNull ? .zero : inner, web || role == "AXWebArea", isControl && !name.isEmpty ? name : inside, depth + 1) }
        }
        go(top, w.frame, false, nil, 0)
        // 메뉴가 닫힌 뒤에도 항목이 남아 있는 앱이 있다(계산기). 메뉴 창이 떠 있을 때만 있는 것으로 본다
        if w.layer < 101, out.nodes.contains(where: { $0.role == "MenuItem" && !$0.web }), menus(of: w).isEmpty { out.nodes.removeAll { $0.role == "MenuItem" && !$0.web } }
        // 제목 줄 버튼과 스크롤 막대만 보이면 내용은 읽지 못한 것으로 본다
        // 웹 문서가 있는 창은 주소창 같은 브라우저 자체 버튼을 빼고 웹 내용만 본다
        let page = !out.web.isEmpty
        let body = out.nodes.filter { $0.visible && (!page || $0.web) && (w.layer > 0 || $0.frame.midY > w.frame.minY + 30) && $0.role != "ScrollBar" }
        let useful = body.filter(\.control), named = useful.filter { !$0.name.isEmpty }, words = body.count - useful.count
        if body.isEmpty { out.poor = page ? "the web page exposes no content" : "no readable content" }
        else if useful.count >= 3 && named.count * 2 < useful.count { out.poor = "most controls have no name (\(named.count) of \(useful.count) named)" }
        else if useful.isEmpty && words < 3 { out.poor = "no controls found" }
        return out
    }

    /// 검색 조건이 잔뜩 붙은 주소는 수천 자가 되기도 한다. 어느 페이지인지 알 만큼만 남긴다.
    static func brief(_ s: String, _ n: Int = 200) -> String { s.count <= n ? s : s.prefix(n) + "... (\(s.count - n) more characters)" }
    static func describe(_ r: Reading, _ w: Win, query: String, limit: Int) -> String {
        let list = r.nodes.filter { query.isEmpty ? $0.visible : ($0.name + " " + $0.value + " " + $0.dom + " " + $0.role).localizedCaseInsensitiveContains(query) }
        var lines = ["window \(w.id) \(w.app) \"\(w.title)\" \(Int(w.frame.width))x\(Int(w.frame.height))"] + r.web.filter { !$0.isEmpty }.map { "web document: \(brief($0))" }
        for n in list.prefix(limit) {
            let x = Int(n.frame.midX - w.frame.minX), y = Int(n.frame.midY - w.frame.minY)
            lines.append("[\(n.id)] \(n.web ? "web " : "")\(n.role) \"\(n.name)\"" + (n.value.isEmpty ? "" : " value=\"\(n.value)\"") + (n.dom.isEmpty ? "" : " #\(n.dom)")
                         + " at \(x),\(y)" + (n.enabled ? "" : " disabled") + (n.visible ? "" : " offscreen"))
        }
        if list.count > limit { lines.append("... \(list.count - limit) more, narrow with query") }
        if query.isEmpty, r.offscreen > 0 { lines.append("\(r.offscreen) elements are scrolled out of view; find them with query") }
        if r.cut { lines.append("the window is large and was read only partly") }
        return lines.joined(separator: "\n")
    }

    struct Spot { let win: Win, point: CGPoint, name: String; var el: AXUIElement? = nil, at = CGRect.null, web = false, role = "" }   // at 은 찾았을 때 앱이 알려 준 위치

    /// 누르기 직전의 위치. 페이지가 뜨는 중이면 이미지나 광고 때문에 요소가 밀린다. 움직였으면 멈출 때까지 잠깐 기다린다.
    static func latest(_ s: Spot) throws -> CGPoint {
        guard let e = s.el, !s.at.isNull else { return s.point }
        var f = frame(of: e); if f == s.at { return s.point }
        for _ in 0..<12 { usleep(60_000); let n = frame(of: e); if n == f { break }; f = n }
        guard !f.isNull, f.width >= 1, f.height >= 1, !edge(f) || edge(s.at) else { throw VMError("\"\(s.name)\" disappeared just before the click, so nothing was clicked; call read again") }
        let p = CGPoint(x: s.point.x + f.midX - s.at.midX, y: s.point.y + f.midY - s.at.midY)
        guard p.x >= 0, p.y >= 0, p.x < s.win.frame.width, p.y < s.win.frame.height else { throw VMError("\"\(s.name)\" moved out of the window just before the click, so nothing was clicked; call read again") }
        return p
    }

    /// 요소 번호를 지금 누를 수 있는 창과 좌표로 바꾼다. 화면 밖이면 보이게 스크롤하고, 그사이 바뀐 요소면 거절한다.
    static func resolve(_ id: Int) throws -> Spot {
        guard let (n, wid, _) = cache[id] else { throw VMError("element \(id) is unknown or out of date; call read again") }
        guard let role = get(n.el, "AXRole") as? String, role == "AX" + n.role else { throw VMError("element \(id) is gone; call read again") }
        let now = [get(n.el, "AXTitle"), get(n.el, "AXDescription")].compactMap { $0 as? String }.map(clean).first { !$0.isEmpty }
            ?? (n.control && ["TextField", "TextArea", "Slider", "ScrollBar"].contains(n.role) ? nil : [clean(texts(n.el))].first { !$0.isEmpty })
        if let now, String(now.prefix(120)) != n.name { throw VMError("element \(id) changed from \"\(n.name)\" to \"\(now.prefix(60))\"; call read again") }
        if (get(n.el, "AXEnabled") as? NSNumber)?.boolValue == false { throw VMError("element \(id) \"\(n.name)\" is disabled") }
        var w = try window(wid)
        guard w.onScreen else { throw VMError("the window or menu of element \(id) is closed; call windows again") }
        // 웹의 선택 상자를 펼치면 항목은 본창의 요소로 읽히지만 화면에는 따로 뜬 메뉴 창이다. 그 창을 눌러야 골라진다
        if n.role == "MenuItem", w.layer < 101 {
            let f = frame(of: n.el, in: w), c = CGPoint(x: f.midX, y: f.midY)
            if !f.isNull, let menu = listWindows().first(where: { $0.pid == w.pid && $0.layer == 101 && $0.frame.contains(c) }) { w = menu }
            else if !n.web { throw VMError("the menu of \"\(n.name)\" is closed; open it first") }
        }
        var f = frame(of: n.el, in: w)
        if w.id != wid { f = frame(of: n.el, in: try window(wid)) }
        let away = n.web && edge(f)
        if n.visible, !away { let moved = f.intersection(n.frame); if !moved.isNull, moved.width >= 1, moved.height >= 1 { f = moved } }
        else { AXUIElementPerformAction(n.el, "AXScrollToVisible" as CFString); usleep(450_000); f = frame(of: n.el, in: w) }
        if n.web, edge(f) { throw VMError("element \(id) \"\(n.name)\" is scrolled out of view and could not be brought in; scroll to it first") }
        let v = f.intersection(w.frame)
        guard !f.isNull, !v.isNull, v.width >= 1, v.height >= 1 else { throw VMError("element \(id) is outside the window; scroll to it first") }
        return Spot(win: w, point: CGPoint(x: v.midX - w.frame.minX, y: v.midY - w.frame.minY), name: n.name, el: n.el, at: frame(of: n.el), web: n.web, role: n.role)
    }

    /// 이 앱이 지금 펼쳐 놓은 메뉴.
    static func menus(of w: Win) -> [Win] { w.layer >= 101 ? [] : listWindows().filter { $0.pid == w.pid && $0.layer == 101 && $0.frame.height > 10 && $0.alpha > 0.99 } }
    /// 이름이 같은 것, 앱이 붙인 영어 이름이 같은 것, 이름에 들어 있는 것 순서로 찾는다.
    static func matches(_ name: String, _ role: String, _ typing: Bool, _ r: Reading, near: String = "") -> [Node] {
        let q = clean(name), fields: Set = ["TextField", "TextArea", "ComboBox", "SearchField"]
        func same(_ a: String, _ b: String) -> Bool { a.compare(b, options: .caseInsensitive) == .orderedSame }
        let all = r.nodes.filter { $0.control && (role.isEmpty ? (!typing || fields.contains($0.role)) : same($0.role, role)) }
        var hits = all.filter { same($0.name, q) }
        if hits.isEmpty { hits = all.filter { same($0.ident, q) } }
        if hits.isEmpty { hits = all.filter { $0.name.localizedCaseInsensitiveContains(q) } }
        if !near.isEmpty { hits = beside(near, hits) }
        let shown = hits.filter(\.visible); return shown.isEmpty ? hits : shown
    }

    // 목록에는 줄마다 같은 이름의 버튼이 있다. 그 줄에 있는 다른 글자로 하나를 고른다.
    /// 요소에서 문서나 창까지 거슬러 올라간 길.
    private static func chain(_ e: AXUIElement) -> [AXUIElement] {
        var out = [e]
        while out.count < 40, let p = get(out.last!, "AXParent"), CFGetTypeID(p) == AXUIElementGetTypeID() {
            let q = p as! AXUIElement; if ["AXWebArea", "AXWindow", "AXApplication"].contains(get(q, "AXRole") as? String ?? "") { break }
            out.append(q)
        }
        return out
    }
    /// 안에 있는 글자들. own 은 버튼이 아닌 글자인지.
    private static func words(_ top: AXUIElement) -> [(text: String, own: Bool)] {
        var out: [(String, Bool)] = [], count = 0
        func go(_ e: AXUIElement, _ inside: Bool) {
            count += 1; guard count < 300 else { return }
            let role = get(e, "AXRole") as? String ?? "", press = inside || ["AXButton", "AXPopUpButton", "AXMenuButton", "AXCheckBox", "AXRadioButton"].contains(role)
            if get(e, "AXSubrole") as? String != "AXSecureTextField" {
                let t = ["AXStaticText", "AXTextField"].contains(role) ? get(e, "AXValue") as? String : ["AXLink", "AXHeading", "AXImage"].contains(role) ? get(e, "AXTitle") as? String ?? get(e, "AXDescription") as? String : nil
                if let t = t.map(clean), !t.isEmpty { out.append((t, !press)) }
            }
            for k in get(e, "AXChildren") as? [AXUIElement] ?? [] { go(k, press) }
        }
        go(top, false); return out
    }
    /// 요소마다 자기 줄의 글자. 표의 줄이면 그 줄, 아니면 다른 후보를 품지 않는 가장 큰 묶음, 후보가 하나뿐이면 글자가 있는 가장 가까운 묶음이다.
    private static func lines(_ hits: [Node]) -> [[String]] {
        let ways = hits.map { chain($0.el) }
        return ways.enumerated().map { i, way in
            if let row = way.first(where: { get($0, "AXRole") as? String == "AXRow" }) { return words(row).filter(\.own).map(\.text) }
            if hits.count == 1 { for e in way.dropFirst() { let l = words(e).filter(\.own); if !l.isEmpty { return l.map(\.text) } }; return [] }
            let mine = way.prefix { e in !ways.enumerated().contains { j, w in j != i && w.contains { CFEqual($0, e) } } }
            let own = mine.last.map { words($0).filter(\.own).map(\.text) } ?? []
            return own.isEmpty && !mine.isEmpty ? flat(way, mine.count, ways) : own
        }
    }
    /// 크롬은 모양만 잡는 상자를 접근성에서 빼므로, 카드 여러 장의 글자와 버튼이 한 묶음에 차례로 늘어서기도 한다. 그때는 버튼 사이의 글자를 나눠 갖는다.
    private static func flat(_ way: [AXUIElement], _ n: Int, _ ways: [[AXUIElement]]) -> [String] {
        guard n < way.count else { return [] }
        let top = way[n], kids = get(top, "AXChildren") as? [AXUIElement] ?? []; func place(_ e: AXUIElement) -> Int? { kids.firstIndex { CFEqual($0, e) } }
        let cuts = ways.compactMap { w in w.firstIndex { CFEqual($0, top) }.flatMap { $0 > 0 ? place(w[$0 - 1]) : nil } }.sorted()
        guard let at = place(way[n - 1]), let k = cuts.firstIndex(of: at), Set(cuts).count == cuts.count else { return [] }
        return deal(zip([-1] + cuts, cuts + [kids.count]).map { a, b in kids[(a + 1)..<b].flatMap { words($0).filter(\.own).map(\.text) } }, k)
    }
    /// 버튼들로 자른 글자 조각에서 k 번째 버튼의 몫. 글자가 모두 버튼 앞에 있거나 모두 뒤에 있을 때만 나눈다. 앞뒤에 다 있으면 어느 쪽 글자인지 알 수 없어 나누지 않는다.
    static func deal(_ parts: [[String]], _ k: Int) -> [String] {
        guard parts.count >= 3, parts.indices.contains(k + 1), let first = parts.first, let last = parts.last else { return [] }
        if last.isEmpty, parts.dropLast().allSatisfy({ !$0.isEmpty }) { return parts[k] }
        if first.isEmpty, parts.dropFirst().allSatisfy({ !$0.isEmpty }) { return parts[k + 1] }
        return []
    }
    private static func choose(_ near: String, _ lines: [[String]]) -> [Int] {
        let q = clean(near), same = lines.indices.filter { lines[$0].contains { $0.compare(q, options: .caseInsensitive) == .orderedSame } }
        return same.isEmpty ? lines.indices.filter { lines[$0].contains { $0.localizedCaseInsensitiveContains(q) } } : same
    }
    private static func beside(_ near: String, _ hits: [Node]) -> [Node] { hits.isEmpty || hits.count > 60 ? [] : choose(near, lines(hits)).map { hits[$0] } }
    enum Named { case alone, near(String), no(String) }
    /// 번호로 누른 요소를 다음에 이름만으로 다시 찾을 수 있는지. 이름이 겹치면 그 줄에만 있는 글자를 찾는다.
    static func again(_ id: Int) -> Named {
        guard let c = cache[id], !c.node.name.isEmpty else { return .no("uses a control without a name") }
        let peers = cache.values.filter { $0.lot == c.lot }.map(\.node).sorted { $0.id < $1.id }, hits = matches(c.node.name, c.node.role, false, Reading(nodes: peers))
        guard let at = hits.firstIndex(where: { $0.id == id }) else { return .no("uses \"\(c.node.name)\", which cannot be found again by name") }
        if hits.count == 1 { return .alone }
        let no = Named.no("uses one of \(hits.count) controls named \"\(c.node.name)\", and no text in its row tells it apart"); guard hits.count <= 60 else { return no }
        let all = lines(hits), only = all[at].filter { (2...40).contains($0.count) && choose($0, all) == [at] }
        // 가격이나 날짜는 바뀌기 쉬우므로 글자가 든 것을 먼저 쓴다
        return (only.first { $0.contains(where: \.isLetter) && !$0.contains(where: \.isNumber) } ?? only.first { $0.contains(where: \.isLetter) } ?? only.first).map { .near($0) } ?? no
    }
    /// 이름으로 요소를 찾는다. 아직 없으면 나타날 때까지 기다린다. 같은 이름이 여럿이면 고르지 않고 알려 준다.
    static func find(_ name: String, role: String, near: String = "", typing: Bool, in w: Win, timeout: Double, stop: () -> Bool) throws -> (id: Int, reading: Reading) {
        let q = clean(name), end = Date().addingTimeInterval(timeout); var deep: String?
        while true {
            if stop() { throw VMError("cancelled") }
            let r = read(w, deep: deep); var list = matches(q, role, typing, r, near: near)
            if list.count == 1 { return (list[0].id, r) }
            // 방금 누른 것이 메뉴를 펼쳤으면 항목은 따로 뜬 메뉴 창에 있다
            if list.isEmpty { for m in menus(of: w) { let x = read(m), l = matches(q, role, typing, x, near: near); if l.count == 1 { return (l[0].id, x) }; list += l } }
            if list.count > 1 {
                throw VMError("\(list.count) elements match \"\(q)\"" + (near.isEmpty ? "" : " beside \"\(near)\"") + "; give element or role, or near with a text in the same row. " + list.prefix(6).map { "[\($0.id)] \($0.role) \"\($0.name)\" at \(Int($0.frame.midX - w.frame.minX)),\(Int($0.frame.midY - w.frame.minY))" }.joined(separator: "; "))
            }
            if deep == nil, r.web.isEmpty { deep = near.isEmpty ? q : near; continue }   // 가려진 목록 줄까지 한 번 더 본다
            guard Date() < end else { throw VMError("no \(typing ? "text field" : "control") named \"\(q)\"\(near.isEmpty ? "" : " in the same row as \"\(near)\"") is on screen (waited \(String(format: "%.1f", timeout)) s)") }
            usleep(60_000)
        }
    }
    /// 창 어딘가에 이 글자가 나타날 때까지 기다린다.
    static func wait(for text: String, in w: Win, timeout: Double, stop: () -> Bool) throws {
        let end = Date().addingTimeInterval(timeout)
        while true {
            if stop() { throw VMError("cancelled") }
            let r = read(w); if (r.web + r.nodes.filter(\.visible).flatMap { [$0.name, $0.value] }).contains(where: { $0.localizedCaseInsensitiveContains(text) }) { return }
            guard Date() < end else { throw VMError("\"\(text)\" did not appear within \(Int(timeout)) seconds") }
            usleep(80_000)
        }
    }

    /// 그 자리의 웹 슬라이더.
    static func slider(at p: CGPoint, in w: Win) -> AXUIElement? {
        var e = hit(w, p)
        for _ in 0..<3 { guard let q = e else { return nil }; if get(q, "AXRole") as? String == "AXSlider" { return focus(of: q).web ? q : nil }
            guard let up = get(q, "AXParent"), CFGetTypeID(up) == AXUIElementGetTypeID() else { return nil }; e = (up as! AXUIElement) }
        return nil
    }
    /// p 를 슬라이더 막대 위로 옮긴 창 안 좌표.
    static func along(_ e: AXUIElement, _ p: CGPoint, in w: Win) -> CGPoint? {
        let f = frame(of: e, in: w).offsetBy(dx: -w.frame.minX, dy: -w.frame.minY); guard !f.isNull, f.width >= 2, f.height >= 2 else { return nil }
        return f.width >= f.height ? CGPoint(x: min(max(p.x, f.minX + 1), f.maxX - 1), y: f.midY) : CGPoint(x: f.midX, y: min(max(p.y, f.minY + 1), f.maxY - 1))
    }

    /// 좌표로 누를 때 그 자리에 있는 버튼의 이름과 종류. 모르면 nil.
    static func name(at p: CGPoint, in w: Win) -> String? { control(at: p, in: w)?.name }
    static func control(at p: CGPoint, in w: Win) -> (name: String, role: String)? {
        guard var e = hit(w, p) else { return nil }
        for _ in 0..<5 {
            if let role = get(e, "AXRole") as? String, controls.contains(role) {
                let role = String(role.dropFirst(2))
                if let t = [get(e, "AXTitle"), get(e, "AXDescription")].compactMap({ $0 as? String }).first(where: { !$0.isEmpty }) { return (clean(t), role) }
                return (get(e, "AXChildren") as? [AXUIElement] ?? []).compactMap { get($0, "AXValue") as? String ?? get($0, "AXTitle") as? String }.first { !$0.isEmpty }.map { (clean($0), role) }
            }
            guard let q = get(e, "AXParent"), CFGetTypeID(q) == AXUIElementGetTypeID() else { return nil }
            e = q as! AXUIElement
        }
        return nil
    }
}

/// 되돌리기 어렵거나 밖으로 나가는 동작의 버튼 이름. AI 가 말하지 않아도 여기 걸리면 허락을 받는다.
enum Risk {
    private static let ko = ["보내기", "전송", "발송", "결제", "구매", "주문하기", "송금", "이체", "삭제", "휴지통", "탈퇴", "해지", "게시", "발행", "배포", "로그인", "로그아웃", "허용", "승인", "초기화", "설치", "제출", "병합", "환불",
                             "나가기", "구독하", "구독합", "구독 신청", "구독 시작", "구독 취소", "충전하", "충전 하", "동의", "저장 안 함", "저장하지 않", "저장 안함"]
    private static let en = ["send", "pay", "buy", "purchase", "checkout", "place order", "transfer", "delete", "remove", "erase", "trash", "publish", "post", "deploy", "sign in", "log in", "sign out", "log out",
                             "allow", "approve", "authorize", "reset", "install", "submit", "merge", "refund", "unsubscribe",
                             "subscribe", "top up", "i agree", "agree and", "accept terms", "don.t save", "discard", "leave (?:the )?(?:group|channel|chat|room|server|workspace|meeting|team|call)"]
    static func matches(_ name: String) -> Bool { hit(name) != nil }
    private static func hit(_ name: String) -> Range<String.Index>? {
        let s = name.replacingOccurrences(of: "전체 화면 나가기", with: "전체 화면 끝내기")   // 화면 크기만 바뀐다
        for k in ko { if let r = s.range(of: k) { return r } }
        for k in en { if let r = s.range(of: "\\b\(k)\\b", options: [.regularExpression, .caseInsensitive]) { return r } }
        return nil
    }
    /// 이 이름의 요소를 누르기 전에 물어야 하는지. 긴 이름은 글 제목이나 목록 줄일 때가 많아 버튼 종류만 묻는다.
    static func asks(_ name: String, _ role: String) -> Bool { !name.isEmpty && (name.count <= 30 || ["Button", "MenuItem", "MenuButton"].contains(role)) && matches(name) }
    /// 긴 이름을 줄여도 위험한 말은 보이게 한다.
    static func gist(_ name: String, _ n: Int) -> String {
        guard name.count > n, let r = hit(name) else { return name.count > n ? name.prefix(n - 1) + "…" : name }
        let end = name.distance(from: name.startIndex, to: r.upperBound); guard end > n - 1 else { return name.prefix(n - 1) + "…" }
        let cut = name.prefix(end).suffix(n - 2); return "…" + cut + (end < name.count ? "…" : "")
    }
}
