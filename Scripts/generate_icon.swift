#!/usr/bin/env swift
import AppKit
import Foundation

// Generates Resources/AppIcon.iconset and Resources/AppIcon.icns.
// Run from the project root: swift Scripts/generate_icon.swift

let root = FileManager.default.currentDirectoryPath
let iconsetPath = "\(root)/Resources/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

struct Entry {
    let name: String
    let pixels: Int
}

let entries: [Entry] = [
    Entry(name: "icon_16x16.png", pixels: 16),
    Entry(name: "icon_16x16@2x.png", pixels: 32),
    Entry(name: "icon_32x32.png", pixels: 32),
    Entry(name: "icon_32x32@2x.png", pixels: 64),
    Entry(name: "icon_128x128.png", pixels: 128),
    Entry(name: "icon_128x128@2x.png", pixels: 256),
    Entry(name: "icon_256x256.png", pixels: 256),
    Entry(name: "icon_256x256@2x.png", pixels: 512),
    Entry(name: "icon_512x512.png", pixels: 512),
    Entry(name: "icon_512x512@2x.png", pixels: 1024),
]

func makeIcon(pixels: Int) -> Data? {
    let size = CGFloat(pixels)
    guard let representation = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }
    representation.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    guard let context = NSGraphicsContext(bitmapImageRep: representation) else { return nil }
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    context.shouldAntialias = true

    let bounds = NSRect(x: 0, y: 0, width: size, height: size)
    let inset = size * 0.055
    let shape = NSBezierPath(
        roundedRect: bounds.insetBy(dx: inset, dy: inset),
        xRadius: size * 0.225,
        yRadius: size * 0.225
    )

    let gradient = NSGradient(
        starting: NSColor(srgbRed: 0.20, green: 0.42, blue: 1.00, alpha: 1),
        ending: NSColor(srgbRed: 0.62, green: 0.28, blue: 0.96, alpha: 1)
    )
    gradient?.draw(in: shape, angle: -55)

    NSColor.white.withAlphaComponent(0.16).setStroke()
    shape.lineWidth = max(1, size * 0.010)
    shape.stroke()

    // Soft highlight at the top of the tile.
    let highlight = NSBezierPath(
        roundedRect: NSRect(
            x: inset * 2.4,
            y: size * 0.60,
            width: size - inset * 4.8,
            height: size * 0.30
        ),
        xRadius: size * 0.14,
        yRadius: size * 0.14
    )
    NSColor.white.withAlphaComponent(0.055).setFill()
    highlight.fill()

    // Custom clipboard glyph (no SF Symbol licensing dependency).
    let boardRect = NSRect(
        x: size * 0.285,
        y: size * 0.205,
        width: size * 0.43,
        height: size * 0.56
    )
    let board = NSBezierPath(
        roundedRect: boardRect,
        xRadius: size * 0.065,
        yRadius: size * 0.065
    )
    NSColor.white.setFill()
    board.fill()

    let tabRect = NSRect(
        x: size * 0.385,
        y: size * 0.675,
        width: size * 0.23,
        height: size * 0.10
    )
    let tab = NSBezierPath(
        roundedRect: tabRect,
        xRadius: size * 0.04,
        yRadius: size * 0.04
    )
    NSColor.white.setFill()
    tab.fill()

    let slot = NSBezierPath(
        roundedRect: NSRect(
            x: size * 0.44,
            y: size * 0.715,
            width: size * 0.12,
            height: size * 0.03
        ),
        xRadius: size * 0.015,
        yRadius: size * 0.015
    )
    NSColor(srgbRed: 0.40, green: 0.32, blue: 0.94, alpha: 1).setFill()
    slot.fill()

    NSColor(srgbRed: 0.30, green: 0.42, blue: 0.98, alpha: 0.55).setFill()
    for index in 0..<3 {
        let line = NSBezierPath(
            roundedRect: NSRect(
                x: size * 0.37,
                y: size * (0.355 + CGFloat(index) * 0.10),
                width: size * 0.27,
                height: size * 0.025
            ),
            xRadius: size * 0.0125,
            yRadius: size * 0.0125
        )
        line.fill()
    }

    return representation.representation(using: .png, properties: [:])
}

for entry in entries {
    guard let data = makeIcon(pixels: entry.pixels) else {
        FileHandle.standardError.write("Failed to render \(entry.name)\n".data(using: .utf8)!)
        exit(1)
    }
    try data.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(entry.name)"))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetPath, "-o", "\(root)/Resources/AppIcon.icns"]
try process.run()
process.waitUntilExit()

if process.terminationStatus == 0 {
    print("Generated Resources/AppIcon.icns")
} else {
    FileHandle.standardError.write("iconutil failed\n".data(using: .utf8)!)
    exit(1)
}
