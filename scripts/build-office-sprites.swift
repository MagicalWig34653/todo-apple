#!/usr/bin/env swift
// Builds App/Shared/Assets.xcassets/OfficeSprites.imageset from the original MetroCity pack (CC0, by JIK-A-4,
// https://jik-a-4.itch.io/metrocity-free-topdown-character-pack; "MetroCity.rar" and "MetroCity 2.0.rar").
// Only complete outfits (top and trousers); the other Outfit sheets are single pieces.
// Atlas: 32-pixel cells, the six front-facing walk frames per row; rows 0-5 skin, 6-11 outfit, 12-19 hair.
// Usage: scripts/build-office-sprites.swift <unpacked "MetroCity" folder> <unpacked "MetroCity 2.0" folder>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else { fatalError("usage: build-office-sprites.swift <MetroCity folder> <MetroCity 2.0 folder>") }
let source = URL(fileURLWithPath: CommandLine.arguments[1]), second = URL(fileURLWithPath: CommandLine.arguments[2])
func load(_ path: String, from folder: URL = source) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(folder.appendingPathComponent(path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("missing \(path)") }
    return image
}
let cell = 32, columns = 6
var rows: [(CGImage, Int)] = (0..<6).map { (load("CharacterModel/Character Model.png"), $0) }
rows += [5, 6].map { (load("Outfits/Outfit\($0).png"), 0) }
rows += (1...4).map { (load("Suit1.png", from: second), $0) }
rows += (0..<8).map { (load("Hair/Hairs.png"), $0) }
let width = columns * cell, height = rows.count * cell
let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
for (index, (sheet, row)) in rows.enumerated() {
    let strip = sheet.cropping(to: CGRect(x: 0, y: row * cell, width: width, height: cell))!
    context.draw(strip, in: CGRect(x: 0, y: height - (index + 1) * cell, width: width, height: cell))
}
let folder = URL(fileURLWithPath: "App/Shared/Assets.xcassets/OfficeSprites.imageset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let target = CGImageDestinationCreateWithURL(folder.appendingPathComponent("office-sprites.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(target, context.makeImage()!, nil)
guard CGImageDestinationFinalize(target) else { fatalError("write failed") }
let contents = """
{
  "images" : [ { "filename" : "office-sprites.png", "idiom" : "universal" } ],
  "info" : { "author" : "xcode", "version" : 1 }
}

"""
try Data(contents.utf8).write(to: folder.appendingPathComponent("Contents.json"))
