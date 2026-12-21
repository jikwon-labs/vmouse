// 커서 말풍선 오른쪽 안에 놓이는 수락/거절 버튼. 사람이 직접 누른 클릭만 받는다.
import Cocoa

final class Approver {
    enum Answer { case allow, deny, cancelled, timeout }
    /// 말풍선 안에서 버튼 두 개가 차지하는 너비(18 + 4 + 18 + 4)와, 여유를 둔 클릭 창의 크기
    static let room: CGFloat = 44, width: CGFloat = 48, height: CGFloat = 25
    private let lock = NSLock(), sem = DispatchSemaphore(value: 0)
    /// 뜨자마자 우연히 눌린 클릭은 답으로 치지 않는다
    static let settle = 0.5
    private var answer: Answer?, waiting = false, stopped = false, shut = false, panel: NSPanel?

    /// 새 요청을 시작할 때 지난 취소 표시를 지운다.
    func reset() { lock.withLock { stopped = shut } }
    /// 연결이 끊겼다. 줄 서 있던 요청도 더 하지 않는다.
    var isClosed: Bool { lock.withLock { shut } }
    func close() { lock.withLock { shut = true }; cancel() }
    var isCancelled: Bool { lock.withLock { stopped } }
    /// AI 쪽에서 요청을 취소했거나 연결이 끊겼을 때. 뒤늦은 "수락" 으로 동작하지 않게 한다.
    func cancel() { lock.withLock { stopped = true }; finish(.cancelled) }
    private func finish(_ a: Answer) {
        let go = lock.withLock { () -> Bool in guard waiting, answer == nil else { return false }; answer = a; return true }
        if go { sem.signal() }
    }

    private static func chime() {
        #if !TESTING
        DispatchQueue.main.async { NSSound(named: "Glass")?.play() }
        #endif
    }
    /// pill 은 말풍선의 화면 좌표(왼쪽 위 기준). 답이 올 때까지 기다린다.
    /// closing 은 버튼을 치우는 그 순간에 함께 부른다. 버튼만 먼저 사라지면 말풍선에 빈자리가 남아 보인다.
    func ask(beside pill: CGRect, timeout: Double, closing: @escaping () -> Void = {}) -> Answer {
        let dead = lock.withLock { () -> Bool in answer = nil; waiting = true; return stopped }
        defer { lock.withLock { waiting = false }; DispatchQueue.main.sync { closing(); panel?.orderOut(nil); panel = nil } }
        if dead { return .cancelled }
        DispatchQueue.main.sync {
            let top = NSScreen.screens.first?.frame.height ?? 0
            let p = NSPanel(contentRect: NSRect(x: pill.maxX - 48, y: top - pill.midY - Self.height / 2, width: Self.width, height: Self.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false
            p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1); p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            let v = NSView(frame: NSRect(x: 0, y: 0, width: Self.width, height: Self.height))
            v.addSubview(Choice(yes: true, NSRect(x: 0, y: 0, width: 24, height: Self.height)) { [weak self] in self?.finish(.allow) })
            v.addSubview(Choice(yes: false, NSRect(x: 24, y: 0, width: 24, height: Self.height)) { [weak self] in self?.finish(.deny) })
            p.contentView = v; p.orderFrontRegardless(); panel = p
        }
        // 다른 곳을 보고 있을 수 있어 소리로 알리고, 답이 없으면 30초마다 다시 알린다
        let end = Date().addingTimeInterval(timeout); var got = false
        while !got, Date() < end { Self.chime(); got = sem.wait(timeout: .now() + min(30, max(0.1, end.timeIntervalSinceNow))) == .success }
        if !got { finish(.timeout); sem.wait() }
        return lock.withLock { stopped ? .cancelled : answer ?? .timeout }
    }
}

/// NSButton 을 쓰지 않는다. NSButton 은 접근성 "누르기" 로 다른 프로그램이 대신 누를 수 있다.
private final class Choice: NSView {
    private let yes: Bool, act: () -> Void, born = Date()
    private var over = false { didSet { needsDisplay = true } }
    private var held = false { didSet { needsDisplay = true } }
    init(yes: Bool, _ f: NSRect, _ act: @escaping () -> Void) {
        self.yes = yes; self.act = act
        super.init(frame: f)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    private func human(_ e: NSEvent) -> Bool {
        #if TESTING
        return true
        #else
        return e.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) == 0   // 프로그램이 만든 이벤트에는 그 프로그램 번호가 남는다
        #endif
    }
    override func mouseEntered(with e: NSEvent) { over = true }
    override func mouseExited(with e: NSEvent) { over = false }
    override func mouseDown(with e: NSEvent) { held = human(e) && Date().timeIntervalSince(born) >= Approver.settle }
    override func mouseUp(with e: NSEvent) { let ok = held && human(e) && bounds.contains(convert(e.locationInWindow, from: nil)); held = false; if ok { act() } }
    override func draw(_ r: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        // 보이는 원은 18 이지만 누를 수 있는 곳은 말풍선 안쪽 칸 전체다. 완전히 투명하면 클릭이 뒤 창으로 빠진다
        c.saveGState(); c.addPath(CGPath(roundedRect: CGRect(x: yes ? 0 : -24, y: 0, width: 48, height: bounds.height), cornerWidth: 12, cornerHeight: 12, transform: nil)); c.clip()
        c.setFillColor(CGColor(gray: 0, alpha: 0.02)); c.fill(bounds); c.restoreGState()
        let o = CGRect(x: (yes ? 13 : 11) - 9, y: bounds.midY - 9, width: 18, height: 18)
        c.setFillColor(yes ? white : CGColor(gray: 0, alpha: 0.22)); c.fillEllipse(in: o)
        if over || held { c.setFillColor(CGColor(gray: 0, alpha: held ? 0.28 : 0.12)); c.fillEllipse(in: o) }
        c.translateBy(x: o.midX - 5, y: o.midY - 5)
        if yes { c.addLines(between: [CGPoint(x: 1.8, y: 5.4), CGPoint(x: 4, y: 7.6), CGPoint(x: 8.3, y: 2.6)]) }
        else { c.addLines(between: [CGPoint(x: 2.2, y: 2.2), CGPoint(x: 7.8, y: 7.8)]); c.move(to: CGPoint(x: 7.8, y: 2.2)); c.addLine(to: CGPoint(x: 2.2, y: 7.8)) }
        c.setStrokeColor(yes ? Agent.color : white); c.setLineWidth(1.9); c.setLineCap(.round); c.setLineJoin(.round); c.strokePath()
    }
}
