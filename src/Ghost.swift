// AI 커서 표시: 이름표 화살표 + 클릭 원 + 드래그 점선 + 스크롤 방향 캡슐.
// 화면마다 클릭이 통과하는 투명 창을 하나씩 깔고 레이어만 옮긴다. 사용자의 마우스는 가로막지 않는다.
import Cocoa

enum Mark { case move(CGPoint), down(Button), up, scroll(CGPoint, up: Bool) }

let white = CGColor(gray: 1, alpha: 1)
private let size: CGFloat = 30          // 시안의 "보통"
private let hot = CGPoint(x: 2, y: 2)   // 32칸 그림에서 실제로 눌리는 점

private func shape(_ path: CGPath, fill: CGColor? = nil, stroke: CGColor? = nil, width: CGFloat = 0) -> CAShapeLayer {
    let l = CAShapeLayer(); l.path = path; l.fillColor = fill; l.strokeColor = stroke; l.lineWidth = width
    l.lineJoin = .round; l.lineCap = .round; l.actions = ["path": NSNull(), "position": NSNull(), "hidden": NSNull(), "opacity": NSNull(), "transform": NSNull()]
    return l
}

/// 글자를 외곽선으로 바꿔 위로 자라는 좌표를 아래로 자라는 좌표로 뒤집는다.
func outline(_ text: String, _ font: NSFont) -> CGPath {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
    let out = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let f = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont, n = CTRunGetGlyphCount(run)
        var g = [CGGlyph](repeating: 0, count: n), p = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(), &g); CTRunGetPositions(run, CFRange(), &p)
        for i in 0..<n { if let q = CTFontCreatePathForGlyph(f, g[i], nil) { out.addPath(q, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: p[i].x, ty: -p[i].y)) } }
    }
    return out
}

/// 화면 하나에 깔리는 투명 창.
private final class Sheet {
    let panel: NSPanel, origin: CGPoint, root = CALayer()
    let cursor = CALayer(), arrow = CALayer(), pill = shape(CGMutablePath(), fill: Agent.color), words = shape(CGMutablePath(), fill: white)
    let pillEdge = shape(CGMutablePath(), fill: white), wheel = CALayer(), chevron: CAShapeLayer
    let trailEdge = shape(CGMutablePath(), stroke: white, width: 5), trail = shape(CGMutablePath(), stroke: Agent.color, width: 3)

    init(_ s: NSScreen, primaryHeight: CGFloat) {
        origin = CGPoint(x: s.frame.minX, y: primaryHeight - s.frame.maxY)
        panel = NSPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.ignoresMouseEvents = true
        panel.level = .screenSaver; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let v = NSView(frame: CGRect(origin: .zero, size: s.frame.size)); let host = CALayer(); v.layer = host; v.wantsLayer = true; panel.contentView = v
        // 바깥(host) 레이어의 뒤집기 값은 AppKit 이 되돌리므로 안쪽 레이어에서 뒤집는다
        root.frame = v.bounds; root.isGeometryFlipped = true; host.addSublayer(root)

        let p = CGMutablePath(); p.addLines(between: [CGPoint(x: 3, y: 3), CGPoint(x: 27, y: 12.2), CGPoint(x: 16.2, y: 16.2), CGPoint(x: 12.2, y: 27)]); p.closeSubpath()
        arrow.addSublayer(shape(p, stroke: CGColor(srgbRed: 0.07, green: 0.09, blue: 0.11, alpha: 0.33), width: 7))
        let tint = Agent.color; arrow.addSublayer(shape(p, fill: tint, stroke: white, width: 5.4)); arrow.addSublayer(shape(p, fill: tint, stroke: tint, width: 1.6))
        arrow.transform = CATransform3DMakeScale(size / 32, size / 32, 1)

        // 32x20 캡슐(시안 18x29 칸)
        let k: CGFloat = 20 / 18, c = CGMutablePath(); c.addLines(between: [CGPoint(x: 5.2, y: 12.6), CGPoint(x: 9, y: 16.4), CGPoint(x: 12.8, y: 12.6)])
        chevron = shape(c, stroke: white, width: 2.4)
        wheel.addSublayer(shape(CGPath(roundedRect: CGRect(x: 1, y: 1, width: 16, height: 27), cornerWidth: 8, cornerHeight: 8, transform: nil), fill: Agent.color, stroke: white, width: 1.6))
        wheel.addSublayer(chevron); wheel.bounds = CGRect(x: 0, y: 0, width: 18, height: 29); wheel.transform = CATransform3DMakeScale(k, k, 1); wheel.isHidden = true
        for l in [trailEdge, trail] { l.lineDashPattern = [0.1, 8]; root.addSublayer(l) }
        for l in [arrow, pillEdge, pill, words, wheel] { cursor.addSublayer(l) }
        root.addSublayer(cursor); label(Agent.name)
        func scale(_ l: CALayer) { l.contentsScale = s.backingScaleFactor; l.sublayers?.forEach(scale) }
        scale(root)
    }
    func local(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - origin.x, y: p.y - origin.y) }
    func place(_ p: CGPoint) { let q = local(p); cursor.position = CGPoint(x: q.x - hot.x * size / 32, y: q.y - hot.y * size / 32) }
    /// reserve 가 있으면 질문 말풍선(시안 B). 오른쪽 reserve 만큼은 버튼 자리로 비워 둔다. 화면 끝에 걸리면 말풍선을 옮긴다.
    @discardableResult func label(_ t: String, reserve: CGFloat = 0) -> CGRect {
        let text = outline(t, .systemFont(ofSize: 13, weight: .semibold)), ink = text.boundingBoxOfPath, ask = reserve > 0
        var box = CGRect(x: 22, y: 24, width: ceil(ink.width) + (ask ? 18 + reserve : 14), height: ask ? 25 : 21)
        if ask {
            let c = cursor.position, area = root.bounds.size
            box.origin.x = max(8 - c.x, min(22, area.width - 8 - box.width - c.x))
            if c.y + box.maxY + 8 > area.height { box.origin.y = -box.height - 8 }
        }
        let r = ask ? box.height / 2 : 6.7
        var move = CGAffineTransform(translationX: box.minX + (ask ? 10 : 7) - ink.minX + (ask ? 0 : (box.width - 14 - ink.width) / 2), y: box.midY - ink.midY)
        pill.path = CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil)
        pillEdge.path = CGPath(roundedRect: box.insetBy(dx: -0.9, dy: -0.9), cornerWidth: r + 0.9, cornerHeight: r + 0.9, transform: nil)
        words.path = text.copy(using: &move)
        wheel.position = CGPoint(x: box.maxX + 4 + 10, y: box.midY)
        return box.offsetBy(dx: cursor.position.x + origin.x, dy: cursor.position.y + origin.y)
    }
}

/// 모든 메서드는 아무 스레드에서나 부를 수 있다.
final class Ghost {
    private var sheets: [Sheet] = [], last: CGPoint?, points: [CGPoint] = [], dragging = false, hide: DispatchWorkItem?, turn = 0
    private var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init() {
        rebuild()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.rebuild() }
    }
    private func rebuild() {
        sheets.forEach { $0.panel.orderOut(nil) }
        let h = NSScreen.screens.first?.frame.height ?? 0
        sheets = NSScreen.screens.map { Sheet($0, primaryHeight: h) }
    }
    /// AI 의 이름과 색이 정해지면 커서를 그 색으로 다시 그린다.
    func repaint() { DispatchQueue.main.async { [self] in rebuild() } }
    /// 동작 이름표. AI 의 이름이 있으면 앞에 붙여 여러 AI 가 함께 일해도 누가 하는지 보이게 한다.
    static func tag(_ action: String) -> String { let n = Agent.name; return action == n || n == "AI" ? action : action == "AI" ? n : "\(n) · \(action)" }
    private func ui(_ f: @escaping () -> Void) { DispatchQueue.main.async { CATransaction.begin(); CATransaction.setDisableActions(true); f(); CATransaction.commit() } }

    /// 동작을 시작한다. 커서가 목표까지 미끄러져 간 뒤에 돌아온다.
    func begin(_ label: String, at p: CGPoint, quick: Bool = false, fast: Bool = false) {
        var from: CGPoint?
        DispatchQueue.main.sync {
            turn += 1; hide?.cancel(); hide = nil; from = last; last = p
            CATransaction.begin(); CATransaction.setDisableActions(true)
            dragging = false; sheets.forEach { $0.cursor.isHidden = false; $0.label(Agent.name); $0.wheel.isHidden = true; $0.chevron.removeAllAnimations(); $0.trail.path = nil; $0.trailEdge.path = nil; $0.place(from ?? p); $0.panel.orderFrontRegardless() }
            CATransaction.commit()
        }
        if let a = from, a != p, !calm {
            let ms = quick ? (fast ? 8 : 32) : min(100, 40 + hypot(p.x - a.x, p.y - a.y) * 0.3), n = max(1, Int(ms / 8))   // 동작이 이만큼 늦어지므로 0.1초를 넘기지 않는다
            let bend = min(40, hypot(p.x - a.x, p.y - a.y) * 0.08)
            for i in 1...n {
                let t = Double(i) / Double(n), e = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
                let q = CGPoint(x: a.x + (p.x - a.x) * e, y: a.y + (p.y - a.y) * e - sin(.pi * e) * bend)
                ui { self.sheets.forEach { $0.place(q) } }; usleep(8_000)
            }
        }
        let shown = Ghost.tag(label); ui { self.sheets.forEach { $0.place(p); $0.label(shown) }; self.dragging = label == "드래그"; self.points = [p] }
    }
    /// 질문 말풍선을 띄우고 그 화면 좌표를 돌려준다.
    func question(_ title: String, at p: CGPoint, reserve: CGFloat) -> CGRect {
        begin(Agent.name, at: p)
        return DispatchQueue.main.sync {
            CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
            let i = sheets.firstIndex { CGRect(origin: $0.origin, size: $0.root.bounds.size).contains(p) } ?? 0
            // 다른 모니터에는 말풍선을 띄우지 않는다. 화면 안으로 당기는 계산 때문에 거기에도 하나 더 나온다
            for (n, s) in sheets.enumerated() where n != i { s.cursor.isHidden = true }
            return sheets.indices.contains(i) ? sheets[i].label(title, reserve: reserve) : .zero
        }
    }
    /// 답을 받은 질문 말풍선을 곧바로 이름표로 줄인다. 메인 스레드에서 부른다.
    func answered() { CATransaction.begin(); CATransaction.setDisableActions(true); sheets.forEach { $0.label(Agent.name) }; CATransaction.commit(); CATransaction.flush() }
    func mark(_ m: Mark) { ui { [self] in
        switch m {
        case .move(let p):
            last = p; sheets.forEach { $0.place(p) }
            if dragging { points.append(p); for s in sheets { let q = CGMutablePath(); q.addLines(between: points.map(s.local)); s.trail.path = q; s.trailEdge.path = q } }
        case .down(let b): sheets.forEach { press($0, true); pulse($0, half: b == .right) }
        case .up: sheets.forEach { press($0, false) }
        case .scroll(let p, let up):
            last = p
            for s in sheets {
                s.place(p); guard s.wheel.isHidden || s.wheel.value(forKey: "up") as? Bool != up else { continue }
                s.wheel.setValue(up, forKey: "up"); s.wheel.isHidden = false
                s.wheel.transform = CATransform3DMakeScale(20 / 18, (up ? -1 : 1) * 20 / 18, 1)
                if !calm {
                    let y = CABasicAnimation(keyPath: "transform.translation.y"); y.fromValue = -5; y.toValue = 5
                    let o = CAKeyframeAnimation(keyPath: "opacity"); o.values = [0, 1, 1, 0]; o.keyTimes = [0, 0.35, 0.65, 1]
                    let g = CAAnimationGroup(); g.animations = [y, o]; g.duration = 0.6; g.repeatCount = .infinity; s.chevron.add(g, forKey: "roll")
                }
            }
        }
    } }
    /// 동작을 마친다. 이름표와 점선을 되돌리고, 3초 동안 다음 동작이 없으면 커서를 숨긴다.
    func end() { let mine = DispatchQueue.main.sync { turn }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
        guard mine == turn else { return }   // 그사이 새 동작이 시작됐으면 건드리지 않는다
        let h = DispatchWorkItem { [self] in sheets.forEach { $0.panel.orderOut(nil) }; last = nil }; hide = h
        ui { [self] in dragging = false; points = []; for s in sheets { s.cursor.isHidden = false; s.label(Agent.name); s.wheel.isHidden = true; s.chevron.removeAllAnimations(); s.trail.path = nil; s.trailEdge.path = nil } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: h)
    } }
    private func press(_ s: Sheet, _ on: Bool) {
        // 손끝(hot)을 기준으로 줄어들게 한다
        let k = size / 32 * (on ? 0.84 : 1), d = hot.x * (size / 32 - k)
        s.arrow.transform = CATransform3DConcat(CATransform3DMakeScale(k, k, 1), CATransform3DMakeTranslation(d, d, 0))
    }
    private func pulse(_ s: Sheet, half: Bool) {
        guard let p = last.map(s.local) else { return }
        let ring = CGMutablePath(); ring.addArc(center: p, radius: size * 0.62, startAngle: half ? -.pi / 2 : 0, endAngle: half ? .pi / 2 : 2 * .pi, clockwise: false)
        for l in [shape(ring, stroke: white, width: half ? 7 : 6), shape(ring, stroke: Agent.color, width: half ? 4 : 3)] {
            l.contentsScale = s.root.contentsScale; l.opacity = 0; s.root.insertSublayer(l, below: s.cursor)
            let a = CAKeyframeAnimation(keyPath: "opacity"); a.values = [1, 1, 0]; a.keyTimes = [0, 0.5, 1]; a.duration = 0.52; l.add(a, forKey: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { l.removeFromSuperlayer() }
        }
    }
}
