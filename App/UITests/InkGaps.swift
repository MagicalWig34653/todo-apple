import CoreGraphics

/// Visible vertical gaps around one row of a picture (card 8D1C2B07), used by the iPhone UI test and the macOS test.
/// A pixel "has ink" when it differs from the box background sampled in the same pixel row at `background`. Gaps are
/// measured like type: from the baseline of what stands above to the top of what follows, so that a "g" or "p" hanging
/// below the baseline does not decide the result. All values are points of the picture, y grows downwards.
/// `above`: from the baseline of the text over the row (looked for in `textColumns`) to the top of the ink inside it.
/// `below`: from the baseline inside the row (`columns`) to the top edge of the control underneath (its frame: a tinted
/// button can be too pale to find in pixels).
func inkGaps(in image: CGImage, scale: CGFloat, columns: ClosedRange<CGFloat>, textColumns: ClosedRange<CGFloat>,
             background: CGFloat, row: ClosedRange<CGFloat>, controlTop: CGFloat) -> (above: CGFloat, below: CGFloat)? {
    let width = image.width, height = image.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
    }
    guard drawn else { return nil }
    func column(_ x: CGFloat) -> Int { min(max(Int((x * scale).rounded()), 0), width - 1) }
    func line(_ y: CGFloat) -> Int { min(max(Int((y * scale).rounded()), 0), height - 1) }
    let back = column(background)
    func ink(_ y: Int, _ range: ClosedRange<CGFloat>) -> Int {
        let base = (y * width + back) * 4
        return (column(range.lowerBound)...column(range.upperBound)).reduce(0) { count, x in
            let at = (y * width + x) * 4
            return (0..<3).reduce(0) { $0 + abs(Int(pixels[at + $1]) - Int(pixels[base + $1])) } > 24 ? count + 1 : count
        }
    }
    /// Baseline of the text line that ends at `end`: its lowest pixel row carrying at least a quarter of the densest one.
    func baseline(_ end: Int, _ range: ClosedRange<CGFloat>) -> Int {
        var counts: [Int] = []
        var y = end
        while y >= 0, case let count = ink(y, range), count > 0 { counts.append(count); y -= 1 }
        let dense = (counts.max() ?? 0) / 4
        return end - (counts.firstIndex { $0 >= dense } ?? 0)
    }
    var top = line(row.lowerBound)
    let bottom = line(row.upperBound)
    // A tap-target frame can start inside the descenders of the text above; that ink belongs to the text, not to the row.
    while top > 0, top < bottom, ink(top, textColumns) > 0, ink(top - 1, textColumns) > 0 { top += 1 }
    guard top < bottom,
          let first = (top...bottom).first(where: { ink($0, columns) > 0 }),
          let last = (top...bottom).reversed().first(where: { ink($0, columns) > 0 }),
          let over = (line(row.lowerBound - 80)..<top).reversed().first(where: { ink($0, textColumns) > 0 })
    else { return nil }
    return (CGFloat(first - baseline(over, textColumns) - 1) / scale, controlTop - CGFloat(baseline(last, columns) + 1) / scale)
}
