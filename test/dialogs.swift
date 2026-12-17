// dialogs.py 가 띄우는 앱: 겹친 창, 시트, 앱 전체를 막는 경고 창, 저장 창, 줄이 많은 목록. 한 일을 한 줄씩 출력한다
import Cocoa
setvbuf(stdout, nil, _IOLBF, 0)
class F: NSView { override var isFlipped: Bool { true } }
class D: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    @objc func del() { print("삭제됨") }
    @objc func hit() { print("누름") }
    @objc func alert() { let a = NSAlert(); a.messageText = "정말 할까요"; a.addButton(withTitle: "네"); a.addButton(withTitle: "아니오"); DispatchQueue.main.async { print("경고=\(a.runModal().rawValue)") } }
    @objc func sheet() {
        let a = NSAlert(); a.messageText = "이름을 적으세요"; a.addButton(withTitle: "좋아요"); a.addButton(withTitle: "삭제"); a.addButton(withTitle: "취소")
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24)); f.setAccessibilityLabel("새 이름"); a.accessoryView = f
        a.beginSheetModal(for: A) { r in print("시트=\(r.rawValue) \(f.stringValue)") }
    }
    @objc func save() { let p = NSSavePanel(); p.nameFieldStringValue = "vmouse-test"; p.beginSheetModal(for: A) { r in print("저장창=\(r == .OK ? "저장" : "취소")") } }
    func numberOfRows(in t: NSTableView) -> Int { 3000 }
    func tableView(_ t: NSTableView, viewFor c: NSTableColumn?, row: Int) -> NSView? { NSTextField(labelWithString: "파일 \(row)") }
    func tableViewSelectionDidChange(_ n: Notification) { print("줄=\((n.object as! NSTableView).selectedRow)") }
}
let d = D(), app = NSApplication.shared; app.setActivationPolicy(.regular)
func win(_ t: String, _ r: NSRect) -> NSWindow { let w = NSWindow(contentRect: r, styleMask: [.titled, .resizable, .miniaturizable], backing: .buffered, defer: false); w.title = t; w.isReleasedWhenClosed = false; w.contentView = F(frame: NSRect(origin: .zero, size: r.size)); return w }
func button(_ w: NSWindow, _ t: String, _ s: Selector, _ x: CGFloat, _ y: CGFloat) { let b = NSButton(title: t, target: d, action: s); b.frame = NSRect(x: x, y: y, width: 110, height: 30); w.contentView!.addSubview(b) }
let A = win("dialogs-A", NSRect(x: 150, y: 200, width: 520, height: 420)), B = win("dialogs-B", NSRect(x: 150, y: 420, width: 260, height: 200))
button(A, "삭제", #selector(D.del), 20, 20); button(A, "경고", #selector(D.alert), 270, 20); button(A, "시트", #selector(D.sheet), 390, 20); button(A, "누름", #selector(D.hit), 390, 60); button(A, "다른 이름", #selector(D.save), 270, 60)
let scroll = NSScrollView(frame: NSRect(x: 20, y: 220, width: 480, height: 180)), table = NSTableView(), column = NSTableColumn(identifier: .init("n")); column.width = 440; column.title = "이름"
table.addTableColumn(column); table.dataSource = d; table.delegate = d; scroll.documentView = table; scroll.hasVerticalScroller = true; A.contentView!.addSubview(scroll)
A.orderFrontRegardless(); B.orderFrontRegardless(); print("창 \(A.windowNumber)"); app.run()
