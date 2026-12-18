// 앱 아이콘 design/vmouse.icns 를 그린다. 모양을 바꿀 때만 다시 돌린다: swift scripts/icon.swift
// 파란 바탕에 화면에서 쓰는 AI 커서(src/Ghost.swift)와 같은 모양의 흰 화살표, 그 옆에 작은 "AI".
import Cocoa
import SwiftUI

let blue = CGColor(srgbRed: 0x0a / 255, green: 0x5f / 255, blue: 0xe0 / 255, alpha: 1), white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

func outline(_ text: String, _ font: NSFont) -> CGPath {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font])), out = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let n = CTRunGetGlyphCount(run); var g = [CGGlyph](repeating: 0, count: n), p = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(), &g); CTRunGetPositions(run, CFRange(), &p)
        let f = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
        for i in 0..<n { if let q = CTFontCreatePathForGlyph(f, g[i], nil) { out.addPath(q, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: p[i].x, ty: 0)) } }
    }
    return out
}

/// 1024 칸에 왼쪽 위 기준으로 그린다. 32픽셀 이하에서는 글씨가 뭉개지므로 빼고 커서만 크게 둔다.
func icon(_ px: Int) -> CGImage {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(px) / 1024, small = px <= 32
    c.translateBy(x: 0, y: CGFloat(px)); c.scaleBy(x: k, y: -k)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 22 * k, color: CGColor(gray: 0, alpha: 0.28))
    c.addPath(RoundedRectangle(cornerRadius: 185, style: .continuous).path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath)
    c.setFillColor(blue); c.fillPath(); c.restoreGState()
    let s: CGFloat = small ? 18.5 : 15, at = small ? CGPoint(x: 246, y: 246) : CGPoint(x: 266, y: 268)
    c.addLines(between: [(3.0, 3.0), (27, 12.2), (16.2, 16.2), (12.2, 27)].map { CGPoint(x: at.x + $0.0 * s, y: at.y + $0.1 * s) }); c.closePath()
    c.setFillColor(white); c.setStrokeColor(white); c.setLineWidth(38); c.setLineJoin(.round); c.drawPath(using: .fillStroke)
    if !small {
        let t = outline("AI", .systemFont(ofSize: 190, weight: .bold)), b = t.boundingBoxOfPath
        var m = CGAffineTransform(translationX: 556 - b.minX, y: 590 - b.minY); c.addPath(t.copy(using: &m)!); c.fillPath()
    }
    return c.makeImage()!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("vmouse-\(getpid()).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: set) }
for pt in [16, 32, 128, 256, 512] { for x in [1, 2] {
    let png = NSBitmapImageRep(cgImage: icon(pt * x)).representation(using: .png, properties: [:])!
    try png.write(to: set.appendingPathComponent("icon_\(pt)x\(pt)\(x == 2 ? "@2x" : "").png"))
} }
let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("design/vmouse.icns")
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil"); p.arguments = ["-c", "icns", set.path, "-o", out.path]
try p.run(); p.waitUntilExit()
guard p.terminationStatus == 0 else { fatalError("iconutil 실패") }
print("만듦: \(out.path)")
