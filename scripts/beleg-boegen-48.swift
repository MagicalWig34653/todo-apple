#!/usr/bin/env swift
// Builds the iPhone and iPad picture sheets for build 48 (card 5483B935, menus "Gespeichert" and "Zuständig" while loading and on errors):
// the menu cut out large, the checked line framed, one "Hier prüfen: …" line per sheet. The app pictures themselves are not changed.
// Crop and frame coordinates fit exactly the pictures of build 48. Usage: swift scripts/beleg-boegen-48.swift <folder with bilder/ and boegen/>
import AppKit

guard CommandLine.arguments.count == 2 else { print("usage: beleg-boegen-48.swift <nachweis folder>"); exit(2) }
let root = CommandLine.arguments[1]
let pink = NSColor(red: 0.9, green: 0, blue: 0.49, alpha: 1)

struct Shot { let file: String; let label: String; let mark: [CGFloat]? }          // mark: x0, y0, x1, y1 in picture pixels, from the top
struct Row { let title: String; let right: String; let saved: Bool; let shots: [Shot] }

// iPad frames were measured on a reduced copy (factor 0.2974, cut starting 200 px from the top).
func pad(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> [CGFloat] { [x0 / 0.2974, 200 + y0 / 0.2974, x1 / 0.2974, 200 + y1 / 0.2974] }

func rows(_ ipad: Bool) -> [Row] {
    let savedLoading = ipad ? pad(258, 119, 360, 149) : [475, 1000, 960, 1135]
    let savedError = ipad ? pad(258, 118, 381, 171) : [475, 1000, 1135, 1262]
    let savedEntry = ipad ? pad(252, 118, 345, 138) : [475, 1005, 965, 1078]
    let savedButton: [CGFloat]? = ipad ? pad(316, 112, 389, 133) : nil            // iPhone: the button is scrolled out of view here
    let peopleLoading = ipad ? pad(26, 196, 124, 226) : [130, 1440, 720, 1565]
    let peopleError = ipad ? pad(26, 196, 134, 249) : [130, 1440, 720, 1700]
    let peopleEntry = ipad ? pad(26, 185, 108, 205) : [130, 1370, 620, 1445]
    let peopleButton = ipad ? pad(14, 112, 80, 133) : [46, 940, 376, 1050]
    func shots(_ flow: String, _ before: (String, [CGFloat]?), _ during: (String, [CGFloat]), _ after: (String, [CGFloat])) -> [Shot] {
        [Shot(file: "\(flow)-1-vorher", label: "vorher: " + before.0, mark: before.1),
         Shot(file: "\(flow)-2-waehrend", label: "während: " + during.0, mark: during.1),
         Shot(file: "\(flow)-3-nachher", label: "nachher: " + after.0, mark: after.1)]
    }
    return [
        Row(title: "1. Menü „Gespeichert“ beim Laden", right: "Richtig: „Gespeicherte Filter werden geladen …“, nicht „Noch keine gespeicherten Filter“.", saved: true,
            shots: shots("gespeichert-laden", (ipad ? "Menü noch zu" : "zu, Knopf weiter rechts", savedButton), ("Ladezeile", savedLoading), ("Filter ist da", savedEntry))),
        Row(title: "2. Menü „Gespeichert“ bei einem Fehler", right: "Richtig: „… konnten nicht geladen werden“ mit „Erneut versuchen“, nicht „Noch keine gespeicherten Filter“.", saved: true,
            shots: shots("gespeichert-fehler", ("lädt noch", savedLoading), ("Fehler", savedError), ("Filter ist da", savedEntry))),
        Row(title: "3. Menü „Zuständig“ beim Laden", right: "Richtig: unter „Niemandem“ steht „Personen werden geladen …“, die Liste endet nicht einfach.", saved: false,
            shots: shots("personen-laden", ("Menü noch zu", peopleButton), ("Ladezeile", peopleLoading), ("Person ist da", peopleEntry))),
        Row(title: "4. Menü „Zuständig“ bei einem Fehler", right: "Richtig: „Personen konnten nicht geladen werden“ mit „Erneut versuchen“.", saved: false,
            shots: shots("personen-fehler", ("lädt noch", peopleLoading), ("Fehler", peopleError), ("Person ist da", peopleEntry))),
    ]
}

for device in ["iphone", "ipad"] {
    for mode in ["hell", "dunkel"] {
        let ipad = device == "ipad"
        let cropW: CGFloat = ipad ? 500 : 780, cropH: CGFloat = ipad ? 510 : 900, cropY: CGFloat = ipad ? 560 : 920
        let gap: CGFloat = ipad ? 20 : 30, width = 3 * cropW + 4 * gap, unit = width / 1560
        func text(_ s: String, _ size: CGFloat, _ color: NSColor, bold: Bool = true) -> NSAttributedString {
            NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size * unit, weight: bold ? .bold : .regular), .foregroundColor: color])
        }
        func height(_ t: NSAttributedString, _ w: CGFloat) -> CGFloat { ceil(t.boundingRect(with: NSSize(width: w, height: 10_000), options: [.usesLineFragmentOrigin]).height) }
        let inner = width - 2 * gap
        let name = ipad ? "iPad" : "iPhone"
        let head = text("Hier prüfen (\(name), \(mode)): Beim Laden und bei Fehlern behaupten die Menüs nicht mehr, es gäbe nichts. Sie sagen, was los ist.", 40, .black)
        let sub = text("Pink umrandet = die geprüfte Zeile. Build 48, Ansicht „Überblick“ eines Projekts.", 28, .black, bold: false)
        let headH = height(head, inner) + height(sub, inner) + 3 * gap
        let all = rows(ipad)
        let titles = all.map { text($0.title, 36, .white) }, rights = all.map { text($0.right, 31, .black) }
        let labelH = 56 * unit
        let rowHeights = all.indices.map { height(titles[$0], inner) + height(rights[$0], inner) + 3 * gap + labelH + cropH + gap }
        let total = headH + rowHeights.reduce(0, +)

        let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(total), bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
        NSGraphicsContext.current!.imageInterpolation = .high
        var top: CGFloat = 0                                                      // distance from the top edge
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect { NSRect(x: x, y: total - y - h, width: w, height: h) }
        func fill(_ c: NSColor, _ r: NSRect) { c.setFill(); r.fill() }
        func draw(_ t: NSAttributedString, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) { t.draw(with: rect(x, y, w, height(t, w)), options: [.usesLineFragmentOrigin]) }

        fill(NSColor(white: 0.55, alpha: 1), rect(0, 0, width, total))
        fill(NSColor(red: 1, green: 0.76, blue: 0.03, alpha: 1), rect(0, 0, width, headH))
        draw(head, gap, gap, inner)
        draw(sub, gap, 2 * gap + height(head, inner), inner)
        top = headH
        for (i, row) in all.enumerated() {
            let titleH = height(titles[i], inner) + gap, rightH = height(rights[i], inner) + gap
            fill(NSColor(white: 0.16, alpha: 1), rect(0, top, width, titleH))
            draw(titles[i], gap, top + gap / 2, inner)
            top += titleH
            fill(NSColor(red: 1, green: 0.93, blue: 0.55, alpha: 1), rect(0, top, width, rightH))
            draw(rights[i], gap, top + gap / 2, inner)
            top += rightH + gap
            let cropX: CGFloat = ipad ? (row.saved ? 815 : 25) : (row.saved ? 400 : 40)
            for (c, shot) in row.shots.enumerated() {
                let x = gap + CGFloat(c) * (cropW + gap)
                fill(.white, rect(x, top, cropW, labelH))
                draw(text(shot.label, 32, .black), x + 10 * unit, top + 8 * unit, cropW)
                let path = "\(root)/bilder/ueberblick-\(device)-\(mode)-\(shot.file).png"
                guard let image = NSImage(contentsOfFile: path), let rep = image.representations.first else { print("missing \(path)"); exit(1) }
                image.size = NSSize(width: rep.pixelsWide, height: rep.pixelsHigh)
                let target = rect(x, top + labelH, cropW, cropH)
                image.draw(in: target, from: NSRect(x: cropX, y: CGFloat(rep.pixelsHigh) - cropY - cropH, width: cropW, height: cropH), operation: .copy, fraction: 1, respectFlipped: true,
                           hints: [.interpolation: NSImageInterpolation.high.rawValue])
                if let m = shot.mark {
                    let frame = NSBezierPath(roundedRect: rect(x + m[0] - cropX, top + labelH + m[1] - cropY, m[2] - m[0], m[3] - m[1]), xRadius: 14, yRadius: 14)
                    frame.lineWidth = 7 * unit
                    pink.setStroke(); frame.stroke()
                }
            }
            top += labelH + cropH + gap
        }
        let file = "\(root)/boegen/bogen-\(device)-\(mode)-v2.png"
        try out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
        print("\(file) \(Int(width))x\(Int(total))")
    }
}
