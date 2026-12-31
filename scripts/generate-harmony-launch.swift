import AppKit
import Foundation

let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
let mediaDirectory = root.appendingPathComponent("entry/src/main/resources/base/media")
let darkMediaDirectory = root.appendingPathComponent("entry/src/main/resources/dark/media")
let logo = NSImage(contentsOf: mediaDirectory.appendingPathComponent("harvest_logo.png"))!
let launchColor = NSColor(calibratedRed: 13.0 / 255.0, green: 27.0 / 255.0, blue: 46.0 / 255.0, alpha: 1.0)
let trackColor = NSColor(calibratedRed: 38.0 / 255.0, green: 63.0 / 255.0, blue: 86.0 / 255.0, alpha: 1.0)
let fillColor = NSColor(calibratedRed: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0, alpha: 1.0)

func topLeftRect(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, canvasHeight: CGFloat) -> NSRect {
    NSRect(x: x, y: canvasHeight - y - height, width: width, height: height)
}

func savePNG(width: Int, height: Int, to url: URL, draw: (NSRect) -> Void) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let rect = NSRect(x: 0, y: 0, width: width, height: height)
    draw(rect)
    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: url)
}

try FileManager.default.createDirectory(at: darkMediaDirectory, withIntermediateDirectories: true)

let backgroundURL = mediaDirectory.appendingPathComponent("start_window_background.png")
try savePNG(width: 1280, height: 2832, to: backgroundURL) { rect in
    launchColor.setFill()
    rect.fill()
    let logoSize: CGFloat = 560
    let progressGap: CGFloat = 97.5
    let progressHeight: CGFloat = 22.5
    let groupHeight = logoSize + progressGap + progressHeight
    let centerY = rect.height / 2 + 34
    let logoTop = centerY - groupHeight / 2
    let logoRect = topLeftRect(x: (rect.width - logoSize) / 2, y: logoTop, width: logoSize, height: logoSize, canvasHeight: rect.height)
    logo.draw(in: logoRect, from: .zero, operation: .sourceOver, fraction: 1.0)
    let progressRect = topLeftRect(x: (rect.width - logoSize) / 2, y: logoTop + logoSize + progressGap, width: logoSize, height: progressHeight, canvasHeight: rect.height)
    trackColor.setFill()
    NSBezierPath(roundedRect: progressRect, xRadius: progressHeight / 2, yRadius: progressHeight / 2).fill()
    let fillRect = NSRect(x: progressRect.minX, y: progressRect.minY, width: progressRect.width * 0.08, height: progressRect.height)
    fillColor.setFill()
    NSBezierPath(roundedRect: fillRect, xRadius: progressHeight / 2, yRadius: progressHeight / 2).fill()
}
try Data(contentsOf: backgroundURL).write(to: darkMediaDirectory.appendingPathComponent("start_window_background.png"))

let iconURL = mediaDirectory.appendingPathComponent("start_window_icon.png")
try savePNG(width: 512, height: 512, to: iconURL) { rect in
    NSColor.clear.setFill()
    rect.fill()
    let logoSize: CGFloat = 320
    let progressGap: CGFloat = 32
    let progressHeight: CGFloat = 12
    let groupHeight = logoSize + progressGap + progressHeight
    let logoTop = (rect.height - groupHeight) / 2
    let logoRect = topLeftRect(x: (rect.width - logoSize) / 2, y: logoTop, width: logoSize, height: logoSize, canvasHeight: rect.height)
    logo.draw(in: logoRect, from: .zero, operation: .sourceOver, fraction: 1.0)
    let progressRect = topLeftRect(x: (rect.width - logoSize) / 2, y: logoTop + logoSize + progressGap, width: logoSize, height: progressHeight, canvasHeight: rect.height)
    trackColor.setFill()
    NSBezierPath(roundedRect: progressRect, xRadius: 6, yRadius: 6).fill()
    let fillRect = NSRect(x: progressRect.minX, y: progressRect.minY, width: progressRect.width * 0.08, height: progressRect.height)
    fillColor.setFill()
    NSBezierPath(roundedRect: fillRect, xRadius: 6, yRadius: 6).fill()
}
try Data(contentsOf: iconURL).write(to: darkMediaDirectory.appendingPathComponent("start_window_icon.png"))

print("已生成鸿蒙原生启动背景和启动图标")
