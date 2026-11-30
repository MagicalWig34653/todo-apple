import CoreGraphics
import Foundation

/// Zoom geometry of the image viewer. All sizes are points; scale 1 is the image fitted into the viewport.
public enum ImageZoom {
    private static let baseMaximum: CGFloat = 4
    private static let cap: CGFloat = 12
    private static let minimumDoubleTap: CGFloat = 2.5

    /// The image scaled to fit the viewport (also upwards: a tiny image would be unreadable).
    public static func fittedSize(image: CGSize, viewport: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, viewport.width > 0, viewport.height > 0 else { return .zero }
        let factor = min(viewport.width / image.width, viewport.height / image.height)
        return CGSize(width: image.width * factor, height: image.height * factor)
    }

    /// Scale at which the fitted image covers the whole viewport.
    private static func fillScale(image: CGSize, viewport: CGSize) -> CGFloat? {
        let fitted = fittedSize(image: image, viewport: viewport)
        guard fitted != .zero else { return nil }
        return max(viewport.width / fitted.width, viewport.height / fitted.height)
    }

    /// At least 4x; more for wide or tall pictures (twice the fill scale) and until one image pixel covers one point, at most 12x.
    public static func maximumScale(image: CGSize, viewport: CGSize) -> CGFloat {
        guard let fill = fillScale(image: image, viewport: viewport) else { return baseMaximum }
        let pixels = image.width / fittedSize(image: image, viewport: viewport).width
        return min(cap, max(baseMaximum, fill * 2, pixels))
    }

    /// Double tap: fill the screen, but zoom noticeably even for a picture that fills it already.
    public static func doubleTapScale(image: CGSize, viewport: CGSize) -> CGFloat {
        guard let fill = fillScale(image: image, viewport: viewport) else { return minimumDoubleTap }
        return min(maximumScale(image: image, viewport: viewport), max(minimumDoubleTap, fill))
    }

    /// The rectangle (in the coordinates of the fitted image) to show when zooming to `scale` around `point`.
    public static func zoomRect(around point: CGPoint, scale: CGFloat, viewport: CGSize) -> CGRect {
        let size = CGSize(width: viewport.width / scale, height: viewport.height / scale)
        return CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height)
    }

    /// Space on each side that centers content smaller than the viewport.
    public static func centeringInsets(content: CGSize, viewport: CGSize) -> (horizontal: CGFloat, vertical: CGFloat) {
        (max(0, (viewport.width - content.width) / 2), max(0, (viewport.height - content.height) / 2))
    }
}
