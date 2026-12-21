// make_icon.swift —— 生成「衡 Banlance」应用图标（1024×1024 PNG，透明背景 + 圆角方形）
// 用法：swift scripts/make_icon.swift <输出.png>
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "icon_1024.png"

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0, alpha: a)
}

let S: CGFloat = 1024
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S),
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("无法创建位图上下文\n", stderr); exit(1)
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
let ctx = graphics.cgContext
let cs = CGColorSpaceCreateDeviceRGB()

// 1) 圆角方形底板（macOS 图标安全留白约 100px）
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let platePath = CGPath(roundedRect: plate, cornerWidth: 186, cornerHeight: 186, transform: nil)

// 底部柔和投影
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 46, color: color(0x000000, 0.55))
ctx.addPath(platePath)
ctx.setFillColor(color(0x17171C))
ctx.fillPath()
ctx.restoreGState()

// 2) 背景渐变
ctx.saveGState()
ctx.addPath(platePath)
ctx.clip()
let bg = CGGradient(colorsSpace: cs, colors: [color(0x30303E), color(0x1B1B24), color(0x101015)] as CFArray,
                    locations: [0, 0.52, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 180, y: 900), end: CGPoint(x: 850, y: 130), options: [])

// 暖色与冷色光晕
let glowO = CGGradient(colorsSpace: cs, colors: [color(0xFF9F0A, 0.30), color(0xFF9F0A, 0.0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glowO, startCenter: CGPoint(x: 330, y: 300), startRadius: 0,
                       endCenter: CGPoint(x: 330, y: 300), endRadius: 520, options: [])
let glowB = CGGradient(colorsSpace: cs, colors: [color(0x4DA3FF, 0.22), color(0x4DA3FF, 0.0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glowB, startCenter: CGPoint(x: 760, y: 800), startRadius: 0,
                       endCenter: CGPoint(x: 760, y: 800), endRadius: 470, options: [])
ctx.restoreGState()

// 3) 仪表环（底部开口 90°，进度约 78%）
let center = CGPoint(x: 512, y: 505)
let radius: CGFloat = 292
let lw: CGFloat = 58
func rad(_ deg: CGFloat) -> CGFloat { deg * .pi / 180 }

let startDeg: CGFloat = 225
let sweepTotal: CGFloat = 270
let progressFrac: CGFloat = 0.78

func arcPath(from a: CGFloat, to b: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.addArc(center: center, radius: radius, startAngle: rad(a), endAngle: rad(b), clockwise: true)
    return p
}

// 底环
ctx.saveGState()
ctx.addPath(arcPath(from: startDeg, to: startDeg - sweepTotal))
ctx.setLineWidth(lw)
ctx.setLineCap(.round)
ctx.setStrokeColor(color(0xFFFFFF, 0.085))
ctx.strokePath()
ctx.restoreGState()

// 进度弧（橙 → 琥珀 → 绿）
let endDeg = startDeg - sweepTotal * progressFrac
let progressPath = arcPath(from: startDeg, to: endDeg)
ctx.saveGState()
ctx.addPath(progressPath)
ctx.setLineWidth(lw)
ctx.setLineCap(.round)
ctx.replacePathWithStrokedPath()
ctx.clip()
let arcGrad = CGGradient(colorsSpace: cs,
                         colors: [color(0xFF9F0A), color(0xFFD60A), color(0x32D74B)] as CFArray,
                         locations: [0, 0.55, 1])!
ctx.drawLinearGradient(arcGrad, start: CGPoint(x: 250, y: 240), end: CGPoint(x: 800, y: 760), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
ctx.restoreGState()

// 进度弧外发光
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 26, color: color(0xFFB340, 0.55))
ctx.addPath(arcPath(from: endDeg + 14, to: endDeg))
ctx.setLineWidth(lw)
ctx.setLineCap(.round)
ctx.setStrokeColor(color(0x32D74B, 0.9))
ctx.strokePath()
ctx.restoreGState()

// 4) 中心「衡」字
let glyph = "衡"
var font = NSFont(name: "PingFangSC-Semibold", size: 330) ?? NSFont.systemFont(ofSize: 330, weight: .semibold)
if font.fontName.lowercased().contains("pingfang") == false {
    font = NSFont(name: "STHeitiSC-Medium", size: 330) ?? font
}
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
shadow.shadowBlurRadius = 22
shadow.shadowOffset = CGSize(width: 0, height: -8)
let attrs: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: NSColor(srgbRed: 0.965, green: 0.970, blue: 0.985, alpha: 1.0),
    .shadow: shadow,
]
let str = NSAttributedString(string: glyph, attributes: attrs)
let bounds = str.boundingRect(with: CGSize(width: 800, height: 600), options: [.usesLineFragmentOrigin, .usesFontLeading])
// 让字形视觉中心落在仪表中心
let origin = CGPoint(x: center.x - bounds.width / 2, y: center.y - bounds.height / 2 + 6)
str.draw(at: origin)

// 6) 内描边高光
ctx.saveGState()
ctx.addPath(platePath)
ctx.setLineWidth(5)
ctx.setStrokeColor(color(0xFFFFFF, 0.10))
ctx.strokePath()
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fputs("PNG 编码失败\n", stderr); exit(2)
}
do {
    try png.write(to: URL(fileURLWithPath: outPath), options: .atomic)
    print("已生成图标：\(outPath)（\(png.count) 字节）")
} catch {
    fputs("写入失败：\(error)\n", stderr); exit(3)
}
