// Renders the icon glyph (white on transparent) for the Icon Composer icon:
//   swiftc tools/icon/make_icon.swift -o /tmp/make_icon && /tmp/make_icon SmartInbox/AppIcon.icon/Assets/glyph.png
// The black background is the .icon's fill, so the system draws the full squircle on iOS and macOS.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Smart Inbox app icon: input → block → output. A signal comes in, passes through one
// block (the app, sitting on top of Shortcuts), and goes back out. White on black.
let N: CGFloat = 1024
let out = CommandLine.arguments[1]
let ctx = CGContext(data: nil, width: Int(N), height: Int(N), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.translateBy(x: 0, y: N); ctx.scaleBy(x: 1, y: -1)
ctx.setStrokeColor(gray: 1, alpha: 1); ctx.setFillColor(gray: 1, alpha: 1)
ctx.setLineCap(.round); ctx.setLineJoin(.round)

let w: CGFloat = 44
let y: CGFloat = N / 2
let triLeft: CGFloat = 392, triRight: CGFloat = 680, triHalf: CGFloat = 168
// Optical centering: a triangle's visual weight sits left of its box, so nudge right.
let dx: CGFloat = -24

func line(_ a: CGPoint, _ b: CGPoint) {
    ctx.move(to: a); ctx.addLine(to: b); ctx.setLineWidth(w); ctx.strokePath()
}

let r: CGFloat = 40          // terminal radius
let gap: CGFloat = 44        // space between a terminal and its line

// Input terminal: an open ring.
let inX: CGFloat = 176 + dx
ctx.setLineWidth(w * 0.75)
ctx.strokeEllipse(in: CGRect(x: inX - r, y: y - r, width: r * 2, height: r * 2))
line(CGPoint(x: inX + r + gap, y: y), CGPoint(x: triLeft + dx, y: y))

// The block.
let tri = CGMutablePath()
tri.move(to: CGPoint(x: triLeft + dx, y: y - triHalf))
tri.addLine(to: CGPoint(x: triRight + dx, y: y))
tri.addLine(to: CGPoint(x: triLeft + dx, y: y + triHalf))
tri.closeSubpath()
ctx.addPath(tri); ctx.setLineWidth(w); ctx.strokePath()

// Output terminal: a solid dot.
let outX: CGFloat = 848 + dx + 48
line(CGPoint(x: triRight + dx, y: y), CGPoint(x: outX - r - gap, y: y))
ctx.fillEllipse(in: CGRect(x: outX - r - 6, y: y - r - 6, width: (r + 6) * 2, height: (r + 6) * 2))

let img = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
