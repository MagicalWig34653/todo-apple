import SwiftUI
import XCTest
@testable import TodoApp

/// Card 8D1C2B07: a `FlowLayout` that is only as wide as its content has to place that content in the row it measured.
/// It gets its own width back as bounds, a hair short after rounding; the last item then moved to a second row that was
/// not part of the height and ran into the line below ("blockiert die Arbeit" into "Für <Name>").
@MainActor
final class FlowLayoutTests: XCTestCase {
    private final class Frames { var all: [Int: CGRect] = [:] }

    private struct Item: View {
        let key: Int, width: CGFloat, frames: Frames
        var body: some View {
            Color.clear.frame(width: width, height: 10).background(GeometryReader { proxy -> Color in
                frames.all[key] = proxy.frame(in: .global)
                return .clear
            })
        }
    }

    func testContentThatFitsStaysInOneRow() throws {
        let frames = Frames()
        // Text widths of an iPhone are multiples of a third of a point.
        var cases: [[CGFloat]] = []
        for i in 0..<120 {
            let first: CGFloat = 31 + CGFloat(i % 7) / 3
            let second: CGFloat = 108 + CGFloat(i) / 3
            let third: CGFloat = 117 + CGFloat(i % 11) / 3
            cases.append([first, second, third])
        }
        let view = VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<cases.count, id: \.self) { (row: Int) in
                FlowLayout(spacing: 8) {
                    Item(key: row * 3, width: cases[row][0], frames: frames)
                    Item(key: row * 3 + 1, width: cases[row][1], frames: frames)
                    Item(key: row * 3 + 2, width: cases[row][2], frames: frames)
                }
            }
        }
        let host = NSHostingView(rootView: view.frame(width: 500, height: 2600, alignment: .topLeading))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 500, height: 2600),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(frames.all.count, cases.count * 3, "every item was laid out")
        let wrapped = cases.indices.filter { row in Set((0..<3).compactMap { frames.all[row * 3 + $0]?.minY }).count > 1 }
        XCTAssertEqual(wrapped, [], "rows that broke although they fit: \(wrapped.map { cases[$0] })")
        window.close()
    }
}
