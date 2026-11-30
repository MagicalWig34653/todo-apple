import CoreGraphics
import XCTest
@testable import TodoCore

/// Zoom geometry of the attachment image viewer (card 54B1B960). The sample is a wide collage on an iPhone, the shape of the
/// picture in the feedback: small when fitted, so zooming has to reach well past the screen height.
final class ImageZoomTests: XCTestCase {
    private let viewport = CGSize(width: 400, height: 800)
    private let wide = CGSize(width: 2400, height: 800)   // fitted 400 x 133.3, fills the height at 6x

    func testFitKeepsTheAspectRatioInsideTheViewport() {
        let fitted = ImageZoom.fittedSize(image: wide, viewport: viewport)
        XCTAssertEqual(fitted.width, 400, accuracy: 0.01)
        XCTAssertEqual(fitted.height, 133.33, accuracy: 0.01)
        let tall = ImageZoom.fittedSize(image: CGSize(width: 500, height: 4000), viewport: viewport)
        XCTAssertEqual(tall.width, 100, accuracy: 0.01)
        XCTAssertEqual(tall.height, 800, accuracy: 0.01)
    }

    func testASmallImageIsShownAtTheFullViewportSoItCanBeSeen() {
        let fitted = ImageZoom.fittedSize(image: CGSize(width: 40, height: 20), viewport: viewport)
        XCTAssertEqual(fitted.width, 400, accuracy: 0.01)
        XCTAssertEqual(fitted.height, 200, accuracy: 0.01)
    }

    func testEmptySizesGiveNothingToShow() {
        XCTAssertEqual(ImageZoom.fittedSize(image: .zero, viewport: viewport), .zero)
        XCTAssertEqual(ImageZoom.fittedSize(image: wide, viewport: .zero), .zero)
        XCTAssertEqual(ImageZoom.maximumScale(image: .zero, viewport: viewport), 4)
        XCTAssertEqual(ImageZoom.doubleTapScale(image: wide, viewport: .zero), 2.5)
    }

    func testMaximumScaleReachesTwiceTheFillScaleOfAWideImageButIsCapped() {
        XCTAssertEqual(ImageZoom.maximumScale(image: wide, viewport: viewport), 12, accuracy: 0.01)
        XCTAssertEqual(ImageZoom.maximumScale(image: CGSize(width: 800, height: 1600), viewport: viewport), 4, accuracy: 0.01)
        XCTAssertEqual(ImageZoom.maximumScale(image: CGSize(width: 20_000, height: 500), viewport: viewport), 12, accuracy: 0.01)
    }

    func testMaximumScaleShowsEveryPixelOfAHighResolutionImage() {
        // 3600 px on 400 pt: at 9x one pixel covers one point.
        XCTAssertEqual(ImageZoom.maximumScale(image: CGSize(width: 3600, height: 7200), viewport: viewport), 9, accuracy: 0.01)
    }

    func testDoubleTapFillsTheScreenAndZoomsAtLeastTwoAndAHalfTimes() {
        XCTAssertEqual(ImageZoom.doubleTapScale(image: wide, viewport: viewport), 6, accuracy: 0.01)
        XCTAssertEqual(ImageZoom.doubleTapScale(image: CGSize(width: 800, height: 1600), viewport: viewport), 2.5, accuracy: 0.01)
        // Never past the maximum.
        XCTAssertEqual(ImageZoom.doubleTapScale(image: CGSize(width: 20_000, height: 500), viewport: viewport), 12, accuracy: 0.01)
    }

    func testZoomRectIsCenteredOnTheTappedPoint() {
        let rect = ImageZoom.zoomRect(around: CGPoint(x: 300, y: 60), scale: 4, viewport: viewport)
        XCTAssertEqual(rect, CGRect(x: 250, y: -40, width: 100, height: 200))
    }

    func testContentSmallerThanTheViewportIsCentered() {
        let insets = ImageZoom.centeringInsets(content: CGSize(width: 400, height: 134), viewport: viewport)
        XCTAssertEqual(insets.horizontal, 0)
        XCTAssertEqual(insets.vertical, 333)
        let larger = ImageZoom.centeringInsets(content: CGSize(width: 1600, height: 900), viewport: viewport)
        XCTAssertEqual(larger.horizontal, 0)
        XCTAssertEqual(larger.vertical, 0)
    }
}
