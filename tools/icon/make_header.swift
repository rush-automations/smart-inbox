import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// App Store header: black field, the input → block → output glyph, wordmark and tagline.
let W: CGFloat = 5244, H: CGFloat = 2950
let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(gray: 0, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

// Glyph (same geometry as the icon, scaled), centered horizontally in the upper half.
let s: CGFloat = 2.1
let cx = W / 2, cy = H * 0.60   // CG origin is bottom-left
func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: cx + (x - 512) * s, y: cy + (512 - y) * s) }
ctx.setStrokeColor(gray: 1, alpha: 1); ctx.setFillColor(gray: 1, alpha: 1)
ctx.setLineCap(.round); ctx.setLineJoin(.round)
let w: CGFloat = 44 * s, r: CGFloat = 40 * s, gap: CGFloat = 44 * s, dx: CGFloat = -24
let triL: CGFloat = 392 + dx, triR: CGFloat = 680 + dx, half: CGFloat = 168
let inX: CGFloat = 176 + dx, outX: CGFloat = 848 + dx + 48
ctx.setLineWidth(w * 0.75)
ctx.strokeEllipse(in: CGRect(x: P(inX, 512).x - r, y: cy - r, width: r * 2, height: r * 2))
ctx.setLineWidth(w)
ctx.move(to: CGPoint(x: P(inX, 512).x + r + gap, y: cy)); ctx.addLine(to: P(triL, 512)); ctx.strokePath()
ctx.move(to: P(triL, 512 - half)); ctx.addLine(to: P(triR, 512)); ctx.addLine(to: P(triL, 512 + half)); ctx.closePath(); ctx.strokePath()
ctx.move(to: P(triR, 512)); ctx.addLine(to: CGPoint(x: P(outX, 512).x - r - gap, y: cy)); ctx.strokePath()
ctx.fillEllipse(in: CGRect(x: P(outX, 512).x - r - 6 * s, y: cy - r - 6 * s, width: (r + 6 * s) * 2, height: (r + 6 * s) * 2))

func text(_ str: String, size: CGFloat, weight: CGFloat, gray: CGFloat, y: CGFloat) {
    let font = CTFontCreateUIFontForLanguage(.system, size, nil)!
    let traits = [kCTFontWeightTrait: weight] as CFDictionary
    let desc = CTFontDescriptorCreateWithAttributes([kCTFontTraitsAttribute: traits, kCTFontFamilyNameAttribute: CTFontCopyFamilyName(font)] as CFDictionary)
    let f = CTFontCreateWithFontDescriptor(desc, size, nil)
    let attrs: [NSAttributedString.Key: Any] = [.init(kCTFontAttributeName as String): f,
        .init(kCTForegroundColorAttributeName as String): CGColor(gray: gray, alpha: 1)]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: str, attributes: attrs))
    let width = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.textPosition = CGPoint(x: (W - width) / 2, y: y)
    CTLineDraw(line, ctx)
}
text("Smart Notification Center", size: 250, weight: 0.4, gray: 1, y: H * 0.25)
text("One inbox, built on Shortcuts", size: 130, weight: 0, gray: 0.62, y: H * 0.25 - 260)

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil); CGImageDestinationFinalize(dest)
