// 접근성으로 창 안의 요소를 읽는다. 데스크톱 앱(AXWindow 아래)과 웹 문서(AXWebArea 아래)를 함께 다룬다.
// 위치와 이름은 접근성에서 얻고, 누르는 것은 VMouse 가 진짜 마우스 이벤트로 한다.
import Cocoa
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow") private func axWindow(_ e: AXUIElement, _ id: UnsafeMutablePointer<UInt32>) -> AXError

struct Node {
    let id: Int, el: AXUIElement, role: String, name: String, value: String, frame: CGRect   // frame 은 화면 좌표
    let visible: Bool, enabled: Bool, control: Bool, web: Bool, dom: String, ident: String; var sheet = false   // sheet 는 창에서 내려온 시트 안의 것. ident 는 앱 개발자가 붙인 영어 이름(예: Multiply)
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
    static let cap = 4000   // 이름과 값은 여기까지 들고 있고, 보여 줄 때 줄인다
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
    static func root(_ w: Win) -> AXUIElement? {
        func find(_ list: [AXUIElement]) -> AXUIElement? {
            for e in list where windowID(e) == w.id { return e }
            for e in list {
                let sheets = (get(e, "AXChildren") as? [AXUIElement] ?? []).filter { ["AXSheet", "AXPopover", "AXDrawer"].contains(get($0, "AXRole") as? String ?? "") }
                if !sheets.isEmpty, let f = find(sheets) { return f }
            }
            return nil
        }
        let tops = get(app(w.pid), "AXWindows") as? [AXUIElement] ?? []
        if let e = find(tops) { return e }
        // 맥의 경고 창은 화면 목록에 그림자까지 감싼 다른 번호의 창으로 나온다(macOS 27 실측). 화면 목록에 없는 창 가운데 이 자리 안에 있는 것이 그 내용이다
        if w.layer < 101 {
            let seen = Set(listWindows().filter { $0.pid == w.pid }.map(\.id)), box = w.frame.insetBy(dx: -2, dy: -2)
            let inner = (tops + tops.flatMap(sheets)).filter { e in windowID(e).map { !seen.contains($0) } ?? false }.map { ($0, frame(of: $0)) }.filter { !$0.1.isNull && box.contains($0.1) && $0.1.width * $0.1.height > w.frame.width * w.frame.height * 0.1 }
            if let e = inner.max(by: { $0.1.width * $0.1.height < $1.1.width * $1.1.height }) { return e.0 }
        }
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
    static func sheets(of e: AXUIElement) -> [AXUIElement] { (get(e, "AXChildren") as? [AXUIElement] ?? []).filter { get($0, "AXRole") as? String == "AXSheet" }.flatMap { [$0] + sheets(of: $0) } }
    static func inSheet(_ e: AXUIElement) -> Bool { chain(e).contains { get($0, "AXRole") as? String == "AXSheet" } }
    /// 시트가 내려와 있으면 그 시트가 붙은 본창. 본창을 읽으면 시트 안의 것도 함께 나온다.
    static func host(of w: Win) -> Win? {
        let tops = get(app(w.pid), "AXWindows") as? [AXUIElement] ?? []; guard !tops.contains(where: { windowID($0) == w.id }), let r = root(w) else { return nil }
        return tops.first { t in sheets(of: t).contains { CFEqual($0, r) } }.flatMap { windowID($0) }.flatMap { try? window($0) }
    }
    /// 숨긴 앱(⌘H)을 다시 보이게 한다. 앞으로 꺼내지는 않는다.
    static func unhide(_ pid: pid_t) -> Bool { get(app(pid), "AXHidden") as? Bool == true && AXUIElementSetAttributeValue(app(pid), "AXHidden" as CFString, kCFBooleanFalse) == .success }
    /// 보통 창이 하나도 펼쳐져 있지 않고 최소화된 창만 있는지.
    static func minimized(_ pid: pid_t) -> Bool { let l = (get(app(pid), "AXWindows") as? [AXUIElement] ?? []).filter { get($0, "AXSubrole") as? String == "AXStandardWindow" }; return !l.isEmpty && l.allSatisfy { get($0, "AXMinimized") as? Bool == true } }
    /// 앱 전체를 막고 답을 기다리는 창(경고, 열기 창 등). 이 창이 떠 있으면 다른 창은 눌러도 반응하지 않는다.
    /// 맥은 경고 창을 층 8 에 띄우기도 하고 보통 창과 같은 층에 띄우기도 한다(실측). 같은 층이면 접근성에 "모달"로 나오는지로 가린다.
    static func dialogs(of w: Win) -> [Win] {
        guard w.layer < 101 else { return [] }
        let all = listWindows().filter { $0.pid == w.pid }, other = all.filter { $0.id != w.id && $0.frame.height > 60 && $0.alpha > 0.5 }, high = other.filter { $0.layer == modal }
        guard high.isEmpty, other.contains(where: { $0.layer == 0 }) else { return high }
        let seen = Set(all.map(\.id)), tops = (get(app(w.pid), "AXWindows") as? [AXUIElement] ?? []).filter { e in
            get(e, "AXModal") as? Bool == true || (["AXDialog", "AXSystemDialog"].contains(get(e, "AXSubrole") as? String ?? "") && !(windowID(e).map(seen.contains) ?? true)) }
        return tops.isEmpty ? [] : other.filter { o in o.layer == 0 && root(o).map { r in tops.contains { CFEqual($0, r) } } == true }
    }
    static let modal = 8
    /// 창 안 좌표에 있는 요소. 같은 앱의 다른 창이 잡히면 버린다.
    private static func hit(_ w: Win, _ p: CGPoint) -> AXUIElement? {
        var e: AXUIElement?; let d = drift(w)
        guard AXUIElementCopyElementAtPosition(app(w.pid), Float(w.frame.minX + p.x - d.x), Float(w.frame.minY + p.y - d.y), &e) == .success, let e else { return nil }
        if let id = windowID(e), id != w.id, !(w.layer > 0 && ["AXMenu", "AXMenuItem"].contains(get(e, "AXRole") as? String ?? "")) { return nil }
        return e
    }

    struct Reading { var nodes: [Node] = [], web: [String] = [], poor: String?, cut = false, offscreen = 0, pruned = false }   // pruned 는 아주 긴 페이지에서 화면 밖을 건너뛰었다는 뜻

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
        // 사파리도 막 켜졌거나 페이지가 막 뜬 뒤의 첫 읽기에는 웹 내용이 빠져 있다(실측)
        if kind == .no, w.app == "Safari", w.layer == 0, empty(), waited[w.id, default: 0] < 3 { waited[w.id, default: 0] += 1; for _ in 0..<4 where empty() { usleep(200_000); r = walk(w, deep) } }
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
        let end = Date().addingTimeInterval(deep == nil ? 5 : 10)
        let drift = drift(w)
        guard let top = root(w) else { out.poor = "no accessibility window"; return out }
        /// 화면 밖으로 완전히 나간 웹 요소인지. 크롬은 밀려난 것을 보이는 영역의 가장자리에 납작하게 알려 준다.
        func away(_ f: CGRect, _ clip: CGRect) -> Bool {
            if f.isNull || clip.isEmpty { return false }
            if f.width >= 2, f.height >= 2 { return !f.intersects(clip) }
            return edge(f) && (abs(f.midY - clip.minY) <= 2 || abs(f.midY - clip.maxY) <= 2) && f.height < 2
        }
        func go(_ e: AXUIElement, _ clip: CGRect, _ web: Bool, _ inside: String?, _ depth: Int, _ sheet: Bool = false) {
            count += 1
            guard count < 30_000, depth < 60, Date() < end else { out.cut = true; return }
            var raw: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(e, attrs as CFArray, AXCopyMultipleAttributeOptions(), &raw) == .success,
                  let v = raw as? [AnyObject], v.count == attrs.count else { return }
            func s(_ i: Int) -> String { clean(v[i] as? String ?? "") }
            let role = s(0), sub = s(1), f = frame(v[8], v[9]).offsetBy(dx: drift.x, dy: drift.y); var kids = v[10] as? [AXUIElement] ?? []
            // 아주 긴 페이지는 화면 밖의 묶음을 들여다보지 않는다. 그래야 아래로 내린 화면의 내용까지 읽는다. 글자를 주고 찾을 때는 끝까지 본다
            if web, deep == nil, count > 4000, role != "AXWebArea", away(f, clip) { out.pruned = true; out.offscreen += 1; return }
            // 줄이 많은 목록은 보이는 줄만 묻는다. 줄마다 묻고 버리면 3천 줄에 0.2초가 걸린다
            if !web, ["AXTable", "AXOutline", "AXList"].contains(role), kids.count > 60, let rows = get(e, "AXRows") as? [AXUIElement], rows.count > 60, let shown = get(e, "AXVisibleRows") as? [AXUIElement], !shown.isEmpty, shown.count < rows.count {
                let all = Set(rows), near = Set(shown); var found: [AXUIElement] = []
                if let deep { for r in rows where !near.contains(r) { if Date() > end { out.cut = true; break }; if row(r, has: deep) { found.append(r) } } }
                out.offscreen += rows.count - shown.count - found.count; kids = shown + found + kids.filter { !all.contains($0) }
            }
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
                out.nodes.append(Node(id: next, el: e, role: String(role.dropFirst(2)), name: String(name.prefix(cap)), value: String(value.prefix(cap)),
                                      frame: shown ? seen : f, visible: shown, enabled: (v[7] as? NSNumber)?.boolValue ?? true,
                                      control: isControl, web: web, dom: s(11), ident: s(13), sheet: sheet))
                next += 1
            }
            // 스크롤 영역은 보이는 부분만 남긴다
            let down = role == "AXSheet" && !f.isNull, inner = down ? f : role == "AXScrollArea" && !f.isNull ? clip.intersection(f) : clip   // 시트는 본창보다 클 수 있다
            for k in kids { go(k, inner.isNull ? .zero : inner, web || role == "AXWebArea", isControl && !name.isEmpty ? name : inside, depth + 1, sheet || down) }
        }
        go(top, w.frame, false, nil, 0)
        // 메뉴가 닫힌 뒤에도 항목이 남아 있는 앱이 있다(계산기). 메뉴 창이 떠 있을 때만 있는 것으로 본다
        if w.layer < 101, out.nodes.contains(where: { $0.role == "MenuItem" && !$0.web }), menus(of: w).isEmpty { out.nodes.removeAll { $0.role == "MenuItem" && !$0.web } }
        // 시트가 내려와 있으면 그것부터 답해야 한다. 앞에 둔다
        if out.nodes.contains(where: \.sheet) { out.nodes = out.nodes.filter(\.sheet) + out.nodes.filter { !$0.sheet } }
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
        // 긴 글은 줄이고 얼마나 줄였는지 알린다. 찾는 글자가 뒤쪽에 있으면 그 둘레를 보여 준다
        var short = false
        func cut(_ s: String) -> String {
            guard s.count > 140 else { return s }; short = true
            if !query.isEmpty, let r = s.range(of: query, options: .caseInsensitive), s.distance(from: s.startIndex, to: r.upperBound) > 120 {
                let a = s.index(r.lowerBound, offsetBy: -50, limitedBy: s.startIndex) ?? s.startIndex, b = s.index(r.upperBound, offsetBy: 50, limitedBy: s.endIndex) ?? s.endIndex
                return "…" + s[a..<b] + (b < s.endIndex ? "…" : "") + " (\(s.count) characters)"
            }
            return s.prefix(120) + "… (\(s.count)\(s.count >= cap ? " or more" : "") characters)"
        }
        if list.contains(where: \.sheet) { lines.append("a dialog is open in this window; answer it first, the rest of the window does not react:") }
        for n in list.prefix(limit) {
            let x = Int(n.frame.midX - w.frame.minX), y = Int(n.frame.midY - w.frame.minY)
            lines.append("[\(n.id)] \(n.sheet ? "dialog " : n.web ? "web " : "")\(n.role) \"\(cut(n.name))\"" + (n.value.isEmpty ? "" : " value=\"\(cut(n.value))\"") + (n.dom.isEmpty ? "" : " #\(n.dom)")
                         + " at \(x),\(y)" + (n.enabled ? "" : " disabled") + (n.visible ? "" : " offscreen"))
        }
        if list.count > limit { lines.append("... \(list.count - limit) more, narrow with query") }
        if query.isEmpty, r.offscreen > 0 { lines.append("\(r.offscreen) elements are scrolled out of view; find them with query") }
        if short { lines.append("text with … was shortened; read with its element returns all of it") }
        if r.cut { lines.append("the window is large and was read only partly") }
        return lines.joined(separator: "\n")
    }

    struct Spot { let win: Win, point: CGPoint, name: String; var el: AXUIElement? = nil, at = CGRect.null, web = false, role = "", press = false, clear = false }   // press 는 마우스가 안 먹어 접근성으로 눌러야 하는 것, clear 는 가려지지 않은 것을 확인했다는 뜻.   // at 은 찾았을 때 앱이 알려 준 위치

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
        if let now, String(now.prefix(cap)) != n.name { throw VMError("element \(id) changed from \"\(brief(n.name, 60))\" to \"\(now.prefix(60))\"; call read again") }
        if (get(n.el, "AXEnabled") as? NSNumber)?.boolValue == false { throw VMError("element \(id) \"\(n.name)\" is disabled") }
        var w = try window(wid)
        guard w.onScreen else { throw VMError("the window or menu of element \(id) is closed; call windows again") }
        // 웹의 선택 상자를 펼치면 항목은 본창의 요소로 읽히지만 화면에는 따로 뜬 메뉴 창이다. 그 창을 눌러야 골라진다
        if n.role == "MenuItem", w.layer < 101 {
            let f = frame(of: n.el, in: w), c = CGPoint(x: f.midX, y: f.midY)
            if !f.isNull, let menu = listWindows().first(where: { $0.pid == w.pid && $0.layer == 101 && $0.frame.contains(c) }) { w = menu }
            else if !n.web { throw VMError("the menu of \"\(n.name)\" is closed; open it first") }
        }
        // 뒤에 있는 앱의 시트와 경고 창은 마우스 신호를 받지 않는다(6가지 방식 모두 실측). 안의 버튼은 창 번호가 다르거나 시트에 속한 것으로 알아본다
        let press = !n.web && n.role != "MenuItem" && w.layer < 101 && (n.sheet || w.layer == modal || (windowID(n.el).map { $0 != w.id } ?? false)) && presses(n.el)
        if press {
            let f = frame(of: n.el); guard !f.isNull else { throw VMError("element \(id) is gone; call read again") }
            let p = CGPoint(x: min(max(f.midX - w.frame.minX, 0), w.frame.width - 1), y: min(max(f.midY - w.frame.minY, 0), w.frame.height - 1))
            return Spot(win: w, point: p, name: n.name, el: n.el, at: f, web: false, role: n.role, press: true)
        }
        var f = frame(of: n.el, in: w)
        if w.id != wid { f = frame(of: n.el, in: try window(wid)) }
        let away = n.web && edge(f)
        if n.visible, !away { let moved = f.intersection(n.frame); if !moved.isNull, moved.width >= 1, moved.height >= 1 { f = moved } }
        else { AXUIElementPerformAction(n.el, "AXScrollToVisible" as CFString); usleep(n.web ? 450_000 : 100_000); f = frame(of: n.el, in: w); if !n.web { f = bring(n.el, f, in: w) } }
        if n.web, edge(f) { throw VMError("element \(id) \"\(n.name)\" is scrolled out of view and could not be brought in; scroll to it first") }
        let v = f.intersection(w.frame)
        guard !f.isNull, !v.isNull, v.width >= 1, v.height >= 1 else { throw VMError("element \(id) is outside the window; scroll to it first") }
        return Spot(win: w, point: CGPoint(x: v.midX - w.frame.minX, y: v.midY - w.frame.minY), name: n.name, el: n.el, at: frame(of: n.el), web: n.web, role: n.role)
    }

    static func presses(_ e: AXUIElement) -> Bool { var l: CFArray?; return AXUIElementCopyActionNames(e, &l) == .success && (l as? [String] ?? []).contains("AXPress") }
    /// 데스크톱 앱의 목록에서 가려진 줄을 스크롤 막대를 옮겨 가운데로 데려온다.
    private static func bring(_ e: AXUIElement, _ f: CGRect, in w: Win) -> CGRect {
        let way = chain(e); guard let i = way.firstIndex(where: { get($0, "AXRole") as? String == "AXScrollArea" }), i > 0, let b = get(way[i], "AXVerticalScrollBar"), CFGetTypeID(b) == AXUIElementGetTypeID() else { return f }
        let area = frame(of: way[i], in: w), doc = frame(of: way[i - 1], in: w); guard !f.isNull, !area.isNull, !doc.isNull, doc.height > area.height, f.midY < area.minY || f.midY > area.maxY else { return f }
        AXUIElementSetAttributeValue(b as! AXUIElement, "AXValue" as CFString, NSNumber(value: Double(min(1, max(0, (f.midY - doc.minY - area.height / 2) / (doc.height - area.height))))))
        for _ in 0..<15 { usleep(20_000); let n = frame(of: e, in: w); if !n.isNull, n.midY > area.minY, n.midY < area.maxY { return n } }
        return frame(of: e, in: w)
    }

    /// 이 자리를 누르면 정말 이 웹 요소가 눌리는지. 모달이나 배너가 덮고 있으면 접근성에는 그대로 보여도 클릭은 덮은 것이 받는다.
    /// 크롬은 처음 물으면 어림한 답을 주고 정확한 답을 뒤늦게 만들므로 두 번 묻는다. 알 수 없으면 눌린다고 본다.
    static func reaches(_ e: AXUIElement, _ p: CGPoint, in w: Win) -> (ok: Bool, other: AXUIElement?) {
        _ = hit(w, p); usleep(25_000); guard let h = hit(w, p) else { return (true, nil) }
        var q = h
        for _ in 0..<25 {
            if CFEqual(q, e) { return (true, nil) }
            guard let up = get(q, "AXParent"), CFGetTypeID(up) == AXUIElementGetTypeID() else { break }; q = up as! AXUIElement
        }
        return (false, h)
    }
    /// h 가 e 를 품고 있는지. 그렇다면 그 사이를 덮은 것은 없다.
    private static func above(_ e: AXUIElement, _ h: AXUIElement) -> Bool {
        var q = e
        for _ in 0..<40 { guard let up = get(q, "AXParent"), CFGetTypeID(up) == AXUIElementGetTypeID() else { return false }; q = up as! AXUIElement; if CFEqual(q, h) { return true } }
        return false
    }
    /// 웹 요소를 실제로 누를 수 있는 자리로 바꾼다. 두 줄로 나뉜 링크는 가운데가 비어 있기도 하다.
    static func aim(_ s: Spot) throws -> Spot {
        guard s.web, !s.clear, !s.press, let e = s.el, s.win.layer < 101 else { return s }
        let first = reaches(e, s.point, in: s.win); if first.ok { return s }
        let f = frame(of: e, in: s.win).offsetBy(dx: -s.win.frame.minX, dy: -s.win.frame.minY), tiny = f.isNull || f.width < 4 || f.height < 4
        if !tiny {
            for (x, y) in [(0.9, 0.2), (0.1, 0.8), (0.5, 0.2), (0.5, 0.8), (0.1, 0.2), (0.9, 0.8)] as [(CGFloat, CGFloat)] {
                let p = CGPoint(x: f.minX + f.width * x, y: f.minY + f.height * y)
                if p.x >= 0, p.y >= 0, p.x < s.win.frame.width, p.y < s.win.frame.height, reaches(e, p, in: s.win).ok { return Spot(win: s.win, point: p, name: s.name, el: e, at: s.at, web: true, role: s.role, clear: true) }
            }
        }
        // 모양을 새로 그린 체크박스는 진짜 칸을 1픽셀로 숨겨 둔다. 그 칸은 누를 자리가 없으므로 접근성으로 누른다. 바로 곁의 것이 잡혔을 때만이다
        let h = first.other!, g = frame(of: h, in: s.win).offsetBy(dx: -s.win.frame.minX, dy: -s.win.frame.minY)
        if tiny || ["CheckBox", "RadioButton", "Switch"].contains(s.role), presses(e), above(e, h) || (!g.isNull && g.width < 160 && g.height < 80 && hypot(g.midX - s.point.x, g.midY - s.point.y) < 80 && chain(e).prefix(4).contains { a in chain(h).prefix(4).contains { CFEqual($0, a) } }) {
            return Spot(win: s.win, point: s.point, name: s.name, el: e, at: s.at, web: true, role: s.role, press: true, clear: true)
        }
        let what = brief(clean([get(h, "AXTitle"), get(h, "AXDescription"), get(h, "AXValue")].compactMap { $0 as? String }.first { !$0.isEmpty } ?? texts(h)), 40)
        throw VMError("\"\(brief(s.name, 60))\" is covered by \(what.isEmpty ? "another part of the page" : "\"\(what)\""), such as a dialog or banner, so it was not clicked. Close or answer that first. If it is not covered, take a screenshot and click with x and y")
    }
    /// 요소 하나의 글 전체. 목록에서는 긴 글을 줄여서 보여 준다.
    static func whole(_ id: Int) throws -> String {
        guard let (n, wid, _) = cache[id] else { throw VMError("element \(id) is unknown or out of date; call read again") }
        _ = try window(wid); guard get(n.el, "AXRole") as? String == "AX" + n.role else { throw VMError("element \(id) is gone; call read again") }
        if get(n.el, "AXSubrole") as? String == "AXSecureTextField" { return "[\(id)] \(n.role) (hidden)" }
        let parts = [get(n.el, "AXTitle"), get(n.el, "AXDescription"), get(n.el, "AXValue")].compactMap { $0 as? String }.filter { !$0.isEmpty }, t = parts.isEmpty ? texts(n.el) : parts.joined(separator: "\n")
        return "[\(id)] \(n.role), \(t.count) characters:\n" + t.prefix(20_000) + (t.count > 20_000 ? "\n… the rest is left out" : "")
    }
    /// 화면이 바뀌었는지 견줄 값. 보이는 것의 이름과 값만 본다.
    static func sign(_ r: Reading) -> Int { var h = Hasher(); h.combine(r.web); for n in r.nodes where n.visible { h.combine(n.role); h.combine(n.name); h.combine(n.value); h.combine(n.enabled) }; return h.finalize() }

    /// 이 앱이 지금 펼쳐 놓은 메뉴.
    static func menus(of w: Win) -> [Win] { w.layer >= 101 ? [] : listWindows().filter { $0.pid == w.pid && $0.layer == 101 && $0.frame.height > 10 && $0.alpha > 0.99 } }
    /// 이름이 같은 것, 앱이 붙인 영어 이름이 같은 것, 이름에 들어 있는 것 순서로 찾는다.
    static func matches(_ name: String, _ role: String, _ typing: Bool, _ r: Reading, near: String = "") -> [Node] {
        let q = clean(name), fields: Set = ["TextField", "TextArea", "ComboBox", "SearchField"]
        let nodes = r.nodes.contains(where: \.sheet) ? r.nodes.filter(\.sheet) : r.nodes   // 시트가 떠 있는 동안 나머지는 반응하지 않는다
        func same(_ a: String, _ b: String) -> Bool { a.compare(b, options: .caseInsensitive) == .orderedSame }
        let all = nodes.filter { $0.control && (role.isEmpty ? (!typing || fields.contains($0.role) || ($0.web && $0.role == "Incrementor")) : same($0.role, role)) }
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
    private static var huge: Set<UInt32> = []
    static func find(_ name: String, role: String, near: String = "", typing: Bool, in w: Win, timeout: Double, stop: () -> Bool) throws -> (id: Int, reading: Reading) {
        let q = clean(name), from = Date(), end = from.addingTimeInterval(timeout); var searched = false
        var deep: String? = huge.contains(w.id) ? (near.isEmpty ? q : near) : nil   // 아주 긴 페이지인 것을 알면 처음부터 끝까지 읽는다
        while true {
            if stop() { throw VMError("cancelled") }
            // 앱을 막는 창이 떠 있으면 그 안에서 먼저 찾는다
            for m in dialogs(of: w) { let x = read(m), l = matches(q, role, typing, x, near: near); if l.count == 1 { return (l[0].id, x) } }
            let r = read(w, deep: deep); var list = matches(q, role, typing, r, near: near)
            let full = deep != nil; deep = nil; if r.pruned { huge.insert(w.id) }
            // 아주 긴 페이지를 화면만 읽었으면 화면 밖에 같은 이름이 또 있을 수 있다. 끝까지 읽어 확인한다
            if list.count == 1 { if r.pruned { deep = near.isEmpty ? q : near; continue }; return (list[0].id, r) }
            // 방금 누른 것이 메뉴를 펼쳤으면 항목은 따로 뜬 메뉴 창에 있다
            if list.isEmpty { for m in menus(of: w) { let x = read(m), l = matches(q, role, typing, x, near: near); if l.count == 1 { return (l[0].id, x) }; list += l } }
            // 이름이 같은 웹 요소가 여럿이면 지금 눌리는 것만 남긴다. 모달 뒤에 깔린 것은 후보가 아니다
            if (2...6).contains(list.count), list.allSatisfy({ $0.web && $0.visible }) { let open = list.filter { reaches($0.el, CGPoint(x: $0.frame.midX - w.frame.minX, y: $0.frame.midY - w.frame.minY), in: w).ok }; if open.count == 1 { return (open[0].id, r) } }
            if list.count > 1 {
                throw VMError("\(list.count) elements match \"\(q)\"" + (near.isEmpty ? "" : " beside \"\(near)\"") + "; give element or role, or near with a text in the same row. " + list.prefix(6).map { "[\($0.id)] \($0.role) \"\(brief($0.name, 60))\" at \(Int($0.frame.midX - w.frame.minX)),\(Int($0.frame.midY - w.frame.minY))" }.joined(separator: "; "))
            }
            // 가려진 목록 줄과 긴 페이지의 끝까지 본다. 줄이 많으면 몇 초 걸리므로, 방금 누른 버튼이 창이나 화면을 띄울 틈을 먼저 주고 한 번만 한다
            if full, r.web.isEmpty { searched = true; continue }
            if !full, !searched, r.pruned || (r.cut && !r.web.isEmpty) || (r.web.isEmpty && r.offscreen > 0 && Date().timeIntervalSince(from) > min(0.6, timeout * 0.6)) { deep = near.isEmpty ? q : near; continue }
            // 버튼으로 만들지 않은 글자를 누르게 해 둔 페이지도 많다. 버튼이 끝내 없으면 이름이 똑같은 글자 하나를 쓴다
            if !typing, role.isEmpty, near.isEmpty, Date().timeIntervalSince(from) > min(0.5, timeout / 2) {
                let l = r.nodes.filter { !$0.control && $0.visible && $0.name.compare(q, options: .caseInsensitive) == .orderedSame }; if l.count == 1 { return (l[0].id, r) }
            }
            guard Date() < end else { throw VMError("no \(typing ? "text field" : "control") named \"\(q)\"\(near.isEmpty ? "" : " in the same row as \"\(near)\"") is on screen (waited \(String(format: "%.1f", timeout)) s)" + (r.nodes.contains(where: \.sheet) || !dialogs(of: w).isEmpty ? ". A dialog is open and must be answered first" : "") + (r.cut ? ". The window is very large and was read only partly" : "")) }
            usleep(60_000)
        }
    }
    /// 창 어딘가에 이 글자가 나타날 때까지 기다린다.
    static func wait(for text: String, in w: Win, timeout: Double, stop: () -> Bool) throws {
        let end = Date().addingTimeInterval(timeout)
        while true {
            if stop() { throw VMError("cancelled") }
            let r = read(w), nodes = r.nodes + dialogs(of: w).flatMap { read($0).nodes }; if (r.web + nodes.filter(\.visible).flatMap { [$0.name, $0.value] }).contains(where: { $0.localizedCaseInsensitiveContains(text) }) { return }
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

    /// 창을 통째로 읽어 그 자리의 버튼을 찾는다. 겹쳐 있으면 허락이 필요한 쪽을, 아니면 가장 작은 것을 고른다.
    static func under(_ p: CGPoint, in w: Win) -> Node? {
        let at = CGPoint(x: w.frame.minX + p.x, y: w.frame.minY + p.y), l = read(w).nodes.filter { $0.control && $0.visible && $0.frame.contains(at) }
        return l.first { Risk.asks($0.name, $0.role) } ?? l.min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }
    /// 좌표가 시트나 경고 창 안이면 그 자리의 버튼. 보통 창이면 nil 이고, 이때는 창을 읽지 않아 느려지지 않는다.
    static func behind(_ p: CGPoint, in w: Win) -> Node? {
        guard let r = root(w), w.layer == modal || windowID(r) != w.id || get(r, "AXRole") as? String == "AXSheet" || !sheets(of: r).isEmpty else { return nil }
        return under(p, in: w)
    }
    /// 좌표로 누를 때 그 자리에 있는 버튼의 이름과 종류. 모르면 nil.
    static func name(at p: CGPoint, in w: Win) -> String? { control(at: p, in: w)?.name }
    static func control(at p: CGPoint, in w: Win) -> (name: String, role: String)? {
        // 같은 앱의 다른 창이 덮고 있으면 그 자리의 요소를 물어도 덮은 창의 것이 나온다. 모른다고 넘기면 "삭제" 를 묻지 않고 누르게 되므로 이 창을 읽어서 찾는다
        guard var e = hit(w, p) else { return under(p, in: w).map { ($0.name, $0.role) } }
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
                             "나가기", "구독하", "구독합", "구독 신청", "구독 시작", "구독 취소", "충전하", "충전 하", "동의", "저장 안 함", "저장하지 않", "저장 안함",
                             "주문 취소", "주문취소", "예약 취소", "예약취소", "예매 취소", "예매취소", "취소 요청", "취소 신청", "반품", "교환 신청", "교환 요청", "예약하기", "예매하기", "출금", "인출", "입금하기", "기부하기", "후원하기",
                             "기록 지우기", "기록 지움", "데이터 지우기", "목록 지우기", "내역 지우기", "전체 지우기", "모두 지우기", "알림 지우기", "캐시 지우기", "파일 지우기", "휴지통 비", "장바구니 비우기", "모두 비우기", "전체 비우기", "폴더 비우기", "보관함 비우기", "메일함 비우기", "제거", "덮어쓰", "대치", "포맷", "차단", "신고하", "초대하", "회원가입", "회원 가입", "가입하기", "가입 신청", "연결 해제", "비활성화", "강제 종료", "재시동", "시스템 종료"]
    private static let en = ["send", "pay", "buy", "purchase", "checkout", "place order", "transfer", "delete", "remove", "erase", "trash", "publish", "post", "deploy", "sign in", "log in", "sign out", "log out",
                             "allow", "approve", "authorize", "reset", "install", "submit", "merge", "refund", "unsubscribe",
                             "subscribe", "top up", "i agree", "agree and", "accept terms", "don.t save", "discard", "cancel (?:my |this |the )?(?:order|subscription|booking|reservation|plan|membership)", "confirm (?:order|purchase|booking|reservation)", "order now", "book now", "donate", "withdraw",
                             "(?:clear|empty|wipe) (?:all|history|data|cache|browsing|cart|the )", "overwrite", "replace", "uninstall", "deactivate", "close (?:my )?account", "revoke", "disconnect", "block (?:user|account|contact|sender|this|@)", "sign up", "create (?:an )?account", "shut down", "restart", "force (?:quit|push)", "leave (?:the )?(?:group|channel|chat|room|server|workspace|meeting|team|call)"]
    static func matches(_ name: String) -> Bool { hit(name) != nil }
    /// 위험한 말이 들어 있지만 보기만 하거나 안전한 쪽인 이름. 이름의 끝까지 맞을 때만 친다("결제 내역" 은 안 묻고 "결제 내역 삭제" 는 묻는다).
    private static let calm = "(?:결제|구매|주문|배포|삭제|발송|전송|환불|게시|승인|제출|설치|병합|반품|로그인|출금) ?(?:내역|기록|목록|이력|현황|속도|정책|방법|안내)(?: 보기)?$|(?:^| )게시(?:판|글|물)(?: 보기| 목록)?$|(?:삭제|설치|차단|제거|게시|승인|발송|제출)됨$|동의어|로그인 상태 유지|(?:허용|동의|삭제|설치) ?(?:안 ?함|하지 않음?)$|전체 화면 나가기"
        + "|^(?:blog|forum|previous|next|last|first|latest|view|read|original) post$|^post (?:title|content|date|body|author|settings)$|^install(?:ation)? (?:guide|instructions)$|^(?:remove|clear|reset) (?:all )?(?:filters?|zoom|sort(?:ing)?|view|layout|formatting|highlights?)$|^(?:payment|purchase|deploy|deployment|transfer|refund) (?:history|status|guide|policy|methods?)$|don.t (?:allow|install|delete|remove|send)$"
    /// 이름 전체가 이것일 때만, 그리고 버튼일 때만 묻는다. 메뉴와 탭의 이름으로도 흔해서 일부만 맞으면 묻지 않는다.
    private static let whole = "^(?:(?:등록|공유|초대|신고|업로드|가입|기부|후원|팔로우)(?:하기)?|댓글|답글|(?:댓글|답글|리뷰|후기) (?:등록|작성 완료)|share(?: now)?|invite|register|follow|upload|reply|comment|report|block|reserve|join|enroll|archive|commit(?: changes)?|push|run workflow|empty)$"
    private static func hit(_ name: String) -> Range<String.Index>? {
        // 글자 수를 그대로 두고 가려야 돌려주는 자리가 원래 이름과 맞는다
        var s = name; while let r = s.range(of: calm, options: [.regularExpression, .caseInsensitive]) { s.replaceSubrange(r, with: String(repeating: "·", count: s.distance(from: r.lowerBound, to: r.upperBound))) }
        guard s != name else { return find(name) }
        return find(s).map { r in let a = s.distance(from: s.startIndex, to: r.lowerBound), b = s.distance(from: s.startIndex, to: r.upperBound); return name.index(name.startIndex, offsetBy: a)..<name.index(name.startIndex, offsetBy: b) }
    }
    private static func find(_ s: String) -> Range<String.Index>? {
        for k in ko { if let r = s.range(of: k) { return r } }
        for k in en { if let r = s.range(of: "\\b\(k)\\b", options: [.regularExpression, .caseInsensitive]) { return r } }
        return nil
    }
    /// 이 이름의 요소를 누르기 전에 물어야 하는지. 긴 이름은 글 제목이나 목록 줄일 때가 많아 버튼 종류만 묻는다.
    static func asks(_ name: String, _ role: String) -> Bool { !name.isEmpty && (name.count <= 30 || ["Button", "MenuItem", "MenuButton"].contains(role)) && (matches(name) || (role == "Button" && name.range(of: whole, options: [.regularExpression, .caseInsensitive]) != nil)) }
    /// 계산기의 지우기는 화면의 숫자만 지운다. 묻지 않는다.
    static func harmless(_ name: String, in w: Win) -> Bool { ["모두 지우기", "지우기", "삭제", "Clear", "All Clear", "Delete"].contains(name) && NSRunningApplication(processIdentifier: w.pid)?.bundleIdentifier == "com.apple.calculator" }
    /// 긴 이름을 줄여도 위험한 말은 보이게 한다.
    static func gist(_ name: String, _ n: Int) -> String {
        guard name.count > n, let r = hit(name) else { return name.count > n ? name.prefix(n - 1) + "…" : name }
        let end = name.distance(from: name.startIndex, to: r.upperBound); guard end > n - 1 else { return name.prefix(n - 1) + "…" }
        let cut = name.prefix(end).suffix(n - 2); return "…" + cut + (end < name.count ? "…" : "")
    }
}
