import AppKit
import CoreGraphics
import Foundation

// Procedural 1024x1024 macOS app icon for ScreenCut
let size: CGFloat = 1024
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(
    data: nil,
    width: Int(size),
    height: Int(size),
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Failed to create CGContext")
}

ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

// macOS Big Sur / Sequoia icon safe area: 824x824 centered inside 1024x1024
let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185

func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// 1. Subtle outer drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 36, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.42))
ctx.addPath(roundedRectPath(iconRect, radius: cornerRadius))
ctx.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 1))
ctx.fillPath()
ctx.restoreGState()

// 2. Clip to squircle & draw rich deep-slate -> midnight indigo -> electric blue gradient
ctx.saveGState()
let squircle = roundedRectPath(iconRect, radius: cornerRadius)
ctx.addPath(squircle)
ctx.clip()

let bgColors = [
    CGColor(red: 0.05, green: 0.07, blue: 0.14, alpha: 1.0),
    CGColor(red: 0.09, green: 0.14, blue: 0.30, alpha: 1.0),
    CGColor(red: 0.12, green: 0.24, blue: 0.48, alpha: 1.0)
] as CFArray
let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0])!
ctx.drawLinearGradient(
    bgGradient,
    start: CGPoint(x: iconRect.minX, y: iconRect.minY),
    end: CGPoint(x: iconRect.maxX, y: iconRect.maxY),
    options: []
)

// Soft radial glow top-left (cyan/blue)
let glowColors = [
    CGColor(red: 0.18, green: 0.62, blue: 1.0, alpha: 0.42),
    CGColor(red: 0.18, green: 0.62, blue: 1.0, alpha: 0.0)
] as CFArray
let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0])!
ctx.drawRadialGradient(
    glowGrad,
    startCenter: CGPoint(x: 290, y: 760),
    startRadius: 0,
    endCenter: CGPoint(x: 290, y: 760),
    endRadius: 520,
    options: [.drawsBeforeStartLocation]
)

// Soft radial glow bottom-right (indigo/violet)
let glow2Colors = [
    CGColor(red: 0.52, green: 0.30, blue: 0.98, alpha: 0.32),
    CGColor(red: 0.52, green: 0.30, blue: 0.98, alpha: 0.0)
] as CFArray
let glow2Grad = CGGradient(colorsSpace: colorSpace, colors: glow2Colors, locations: [0.0, 1.0])!
ctx.drawRadialGradient(
    glow2Grad,
    startCenter: CGPoint(x: 780, y: 240),
    startRadius: 0,
    endCenter: CGPoint(x: 780, y: 240),
    endRadius: 460,
    options: [.drawsBeforeStartLocation]
)

// Subtle grid lines inside canvas for "studio" feel
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.035))
ctx.setLineWidth(2)
for i in 1...7 {
    let x = iconRect.minX + iconRect.width * CGFloat(i) / 8.0
    ctx.move(to: CGPoint(x: x, y: iconRect.minY))
    ctx.addLine(to: CGPoint(x: x, y: iconRect.maxY))
    let y = iconRect.minY + iconRect.height * CGFloat(i) / 8.0
    ctx.move(to: CGPoint(x: iconRect.minX, y: y))
    ctx.addLine(to: CGPoint(x: iconRect.maxX, y: y))
}
ctx.strokePath()

// 3. Inner frosted glass screen card (representing the recorded screen)
let screenCard = CGRect(x: 210, y: 315, width: 604, height: 394)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 34, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.50))
let cardPath = roundedRectPath(screenCard, radius: 44)
ctx.addPath(cardPath)
let cardColors = [
    CGColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 0.96),
    CGColor(red: 0.84, green: 0.90, blue: 0.98, alpha: 0.92)
] as CFArray
let cardGrad = CGGradient(colorsSpace: colorSpace, colors: cardColors, locations: [0.0, 1.0])!
ctx.clip()
ctx.drawLinearGradient(
    cardGrad,
    start: CGPoint(x: screenCard.minX, y: screenCard.maxY),
    end: CGPoint(x: screenCard.maxX, y: screenCard.minY),
    options: []
)

// Mini macOS window dots inside the card
let dotColors = [
    CGColor(red: 1.0, green: 0.37, blue: 0.34, alpha: 1.0),
    CGColor(red: 1.0, green: 0.74, blue: 0.18, alpha: 1.0),
    CGColor(red: 0.15, green: 0.79, blue: 0.25, alpha: 1.0)
]
for (idx, c) in dotColors.enumerated() {
    ctx.setFillColor(c)
    let cx = screenCard.minX + 42 + CGFloat(idx) * 28
    let cy = screenCard.maxY - 38
    ctx.fillEllipse(in: CGRect(x: cx - 8, y: cy - 8, width: 16, height: 16))
}

// Abstract timeline / video bars inside the screen card
let bar1 = roundedRectPath(CGRect(x: 256, y: 540, width: 280, height: 28), radius: 14)
ctx.addPath(bar1)
ctx.setFillColor(CGColor(red: 0.12, green: 0.42, blue: 0.94, alpha: 0.22))
ctx.fillPath()

let bar2 = roundedRectPath(CGRect(x: 256, y: 492, width: 205, height: 22), radius: 11)
ctx.addPath(bar2)
ctx.setFillColor(CGColor(red: 0.12, green: 0.42, blue: 0.94, alpha: 0.14))
ctx.fillPath()

// Diagonal "cut / slice" accent beam across the frame
ctx.saveGState()
ctx.setStrokeColor(CGColor(red: 0.16, green: 0.46, blue: 0.98, alpha: 0.92))
ctx.setLineWidth(14)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 380, y: 295))
ctx.addLine(to: CGPoint(x: 645, y: 730))
ctx.strokePath()
ctx.restoreGState()

// Center glowing zoom/play ring badge
let badgeCenter = CGPoint(x: 512, y: 512)
let badgeOuter = CGRect(x: badgeCenter.x - 84, y: badgeCenter.y - 84, width: 168, height: 168)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(red: 0.08, green: 0.28, blue: 0.78, alpha: 0.45))
ctx.addEllipse(in: badgeOuter)
let badgeColors = [
    CGColor(red: 0.18, green: 0.52, blue: 1.0, alpha: 1.0),
    CGColor(red: 0.36, green: 0.30, blue: 0.96, alpha: 1.0)
] as CFArray
let badgeGrad = CGGradient(colorsSpace: colorSpace, colors: badgeColors, locations: [0.0, 1.0])!
ctx.clip()
ctx.drawLinearGradient(
    badgeGrad,
    start: CGPoint(x: badgeOuter.minX, y: badgeOuter.maxY),
    end: CGPoint(x: badgeOuter.maxX, y: badgeOuter.minY),
    options: []
)
ctx.restoreGState()

// Play triangle inside badge
let tri = CGMutablePath()
tri.move(to: CGPoint(x: badgeCenter.x - 24, y: badgeCenter.y + 38))
tri.addLine(to: CGPoint(x: badgeCenter.x + 42, y: badgeCenter.y))
tri.addLine(to: CGPoint(x: badgeCenter.x - 24, y: badgeCenter.y - 38))
tri.closeSubpath()
ctx.addPath(tri)
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))
ctx.fillPath()

// Bottom-right mini PiP camera bubble inside card
let pipRect = CGRect(x: 682, y: 344, width: 102, height: 102)
let pipPath = roundedRectPath(pipRect, radius: 28)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.25))
ctx.addPath(pipPath)
ctx.setFillColor(CGColor(red: 0.10, green: 0.14, blue: 0.26, alpha: 1.0))
ctx.fillPath()
ctx.restoreGState()

// Coral record indicator dot inside PiP corner
ctx.setFillColor(CGColor(red: 1.0, green: 0.27, blue: 0.27, alpha: 1.0))
ctx.fillEllipse(in: CGRect(x: 721, y: 383, width: 24, height: 24))
ctx.setFillColor(CGColor(red: 1.0, green: 0.55, blue: 0.50, alpha: 0.45))
ctx.fillEllipse(in: CGRect(x: 711, y: 373, width: 44, height: 44))

ctx.restoreGState() // end card clip

// 4. Four crisp viewfinder corner brackets around the card
ctx.setStrokeColor(CGColor(red: 0.58, green: 0.82, blue: 1.0, alpha: 0.85))
ctx.setLineWidth(14)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
let m: CGFloat = 28
let arm: CGFloat = 46
let bx0 = screenCard.minX - m
let bx1 = screenCard.maxX + m
let by0 = screenCard.minY - m
let by1 = screenCard.maxY + m

// Top-left
ctx.move(to: CGPoint(x: bx0, y: by1 - arm))
ctx.addLine(to: CGPoint(x: bx0, y: by1))
ctx.addLine(to: CGPoint(x: bx0 + arm, y: by1))
// Top-right
ctx.move(to: CGPoint(x: bx1 - arm, y: by1))
ctx.addLine(to: CGPoint(x: bx1, y: by1))
ctx.addLine(to: CGPoint(x: bx1, y: by1 - arm))
// Bottom-left
ctx.move(to: CGPoint(x: bx0, y: by0 + arm))
ctx.addLine(to: CGPoint(x: bx0, y: by0))
ctx.addLine(to: CGPoint(x: bx0 + arm, y: by0))
// Bottom-right
ctx.move(to: CGPoint(x: bx1 - arm, y: by0))
ctx.addLine(to: CGPoint(x: bx1, y: by0))
ctx.addLine(to: CGPoint(x: bx1, y: by0 + arm))
ctx.strokePath()

// 5. Mini timeline strip below the card
let stripBg = roundedRectPath(CGRect(x: 210, y: 196, width: 604, height: 60), radius: 18)
ctx.addPath(stripBg)
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.12))
ctx.fillPath()

let seg1 = roundedRectPath(CGRect(x: 224, y: 210, width: 250, height: 32), radius: 10)
ctx.addPath(seg1)
ctx.setFillColor(CGColor(red: 0.28, green: 0.62, blue: 1.0, alpha: 0.92))
ctx.fillPath()

let seg2 = roundedRectPath(CGRect(x: 492, y: 210, width: 166, height: 32), radius: 10)
ctx.addPath(seg2)
ctx.setFillColor(CGColor(red: 0.62, green: 0.42, blue: 1.0, alpha: 0.92))
ctx.fillPath()

let seg3 = roundedRectPath(CGRect(x: 676, y: 210, width: 124, height: 32), radius: 10)
ctx.addPath(seg3)
ctx.setFillColor(CGColor(red: 0.24, green: 0.80, blue: 0.62, alpha: 0.88))
ctx.fillPath()

// Playhead on mini timeline
ctx.setStrokeColor(CGColor(red: 1.0, green: 0.34, blue: 0.34, alpha: 1.0))
ctx.setLineWidth(8)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 483, y: 184))
ctx.addLine(to: CGPoint(x: 483, y: 268))
ctx.strokePath()

// 6. Subtle inner rim highlight around squircle
ctx.addPath(squircle)
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
ctx.setLineWidth(6)
ctx.strokePath()

ctx.restoreGState() // end squircle clip

guard let cgImage = ctx.makeImage() else {
    fatalError("Failed to create CGImage")
}

let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}

let outputURL = URL(fileURLWithPath: outDir).appendingPathComponent("AppIcon-1024.png")
try pngData.write(to: outputURL)
print("Generated \(outputURL.path)")
