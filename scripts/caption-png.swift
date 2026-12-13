#!/usr/bin/env swift
// Puts the yellow line "Hier prüfen: …" on top of a picture (the same line the UI tests write into their pictures), so a picture of the
// real Mac window says what to look at. Usage: swift scripts/caption-png.swift <in.png> <out.png> "<text after Hier prüfen: >"
import AppKit

let args = CommandLine.arguments
guard args.count == 4, let image = NSImage(contentsOfFile: args[1]), let rep = image.representations.first else {
    FileHandle.standardError.write(Data("usage: caption-png.swift in.png out.png text\n".utf8)); exit(2)
}
let width = CGFloat(rep.pixelsWide), height = CGFloat(rep.pixelsHigh)
let font = NSFont.systemFont(ofSize: max(22, width / (height > width ? 28 : 70)), weight: .bold)
let text = NSAttributedString(string: "Hier prüfen: " + args[3], attributes: [.font: font, .foregroundColor: NSColor.black])
let pad = font.pointSize * 0.7
let textRect = text.boundingRect(with: NSSize(width: width - 2 * pad, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin])
let bar = ceil(textRect.height + 2 * pad)
guard let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height + bar), bitsPerSample: 8, samplesPerPixel: 4,
                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let ctx = NSGraphicsContext(bitmapImageRep: out) else { exit(1) }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
NSColor(red: 1, green: 0.93, blue: 0.55, alpha: 1).setFill()
NSRect(x: 0, y: height, width: width, height: bar).fill()
image.draw(in: NSRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .copy, fraction: 1)
text.draw(with: NSRect(x: pad, y: height + pad, width: width - 2 * pad, height: textRect.height), options: [.usesLineFragmentOrigin])
NSGraphicsContext.restoreGraphicsState()
guard let png = out.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: args[2]))
