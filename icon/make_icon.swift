// アイコン描画: swift icon/make_icon.swift <出力PNG>   (1024x1024)
import AppKit
import CoreGraphics

let size = 1024
let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r / 255, g / 255, b / 255, a])!
}
func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: nil)!
}

// 土台(macOS標準の余白つき角丸)
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: rgb(0, 0, 0, 0.45))
ctx.addPath(bodyPath); ctx.setFillColor(rgb(30, 32, 38)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(bodyPath); ctx.clip()
ctx.drawLinearGradient(gradient([rgb(58, 62, 72), rgb(22, 24, 30)]),
                       start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()

let c = CGPoint(x: 512, y: 500)

// 目盛り: 225°(左下)から -45°(右下)まで 270° を 21 分割。点灯は約 60%
let n = 21, lit = 13
for i in 0..<n {
    let t = Double(i) / Double(n - 1)
    let ang = (225.0 - 270.0 * t) * .pi / 180
    let r0 = 318.0, r1 = i % 5 == 0 ? 372.0 : 352.0
    ctx.setLineWidth(i % 5 == 0 ? 17 : 13); ctx.setLineCap(.round)
    ctx.setStrokeColor(i < lit ? rgb(255, 176, 56) : rgb(88, 92, 104))
    if i < lit {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 18, color: rgb(255, 150, 30, 0.8))
    }
    ctx.move(to: CGPoint(x: c.x + r0 * cos(ang), y: c.y + r0 * sin(ang)))
    ctx.addLine(to: CGPoint(x: c.x + r1 * cos(ang), y: c.y + r1 * sin(ang)))
    ctx.strokePath()
    if i < lit { ctx.restoreGState() }
}

// ノブ(影 → 金属グラデ → 縁 → 上面)
let kr = 262.0
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 34, color: rgb(0, 0, 0, 0.7))
ctx.setFillColor(rgb(20, 20, 24))
ctx.fillEllipse(in: CGRect(x: c.x - kr, y: c.y - kr, width: kr * 2, height: kr * 2))
ctx.restoreGState()
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: c.x - kr, y: c.y - kr, width: kr * 2, height: kr * 2)); ctx.clip()
ctx.drawLinearGradient(gradient([rgb(214, 218, 226), rgb(120, 126, 138), rgb(72, 76, 86)]),
                       start: CGPoint(x: c.x - 120, y: c.y + kr), end: CGPoint(x: c.x + 120, y: c.y - kr), options: [])
ctx.restoreGState()
let tr = kr - 26
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: c.x - tr, y: c.y - tr, width: tr * 2, height: tr * 2)); ctx.clip()
ctx.drawLinearGradient(gradient([rgb(96, 102, 116), rgb(48, 52, 62)]),
                       start: CGPoint(x: c.x, y: c.y + tr), end: CGPoint(x: c.x, y: c.y - tr), options: [])
ctx.restoreGState()

// 指針(目盛りの点灯の終端と同じ角度)
let pAng = (225.0 - 270.0 * Double(lit - 1) / Double(n - 1)) * .pi / 180
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 16, color: rgb(255, 150, 30, 0.9))
ctx.setStrokeColor(rgb(255, 176, 56)); ctx.setLineWidth(26); ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: c.x + 120 * cos(pAng), y: c.y + 120 * sin(pAng)))
ctx.addLine(to: CGPoint(x: c.x + 205 * cos(pAng), y: c.y + 205 * sin(pAng)))
ctx.strokePath()
ctx.restoreGState()

// ノブ中央の文字「U70」
let base = NSFont.systemFont(ofSize: 176, weight: .heavy)
let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 176) } ?? base
let text = NSAttributedString(string: "U70", attributes: [.font: font, .foregroundColor: NSColor(cgColor: rgb(238, 240, 245))!])
let ts = text.size()
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 10, color: rgb(0, 0, 0, 0.55))
// 大文字の高さの中央がノブの中心に来るように置く(draw(at:) の y は行の下端)
text.draw(at: CGPoint(x: c.x - ts.width / 2, y: c.y - font.capHeight / 2 + font.descender))
NSGraphicsContext.restoreGraphicsState()

// 下部の「USB」を思わせる小さな点3つ
for (i, dx) in [-40.0, 0.0, 40.0].enumerated() {
    ctx.setFillColor(i == 1 ? rgb(255, 176, 56) : rgb(110, 114, 126))
    ctx.fillEllipse(in: CGRect(x: 512 + dx - 9, y: 196, width: 18, height: 18))
}

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
