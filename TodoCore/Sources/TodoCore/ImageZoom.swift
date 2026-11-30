import CoreGraphics
import Foundation

/// Zoom geometry of the image viewer. Placeholder.
public enum ImageZoom {
    public static func fittedSize(image: CGSize, viewport: CGSize) -> CGSize { image }
    public static func maximumScale(image: CGSize, viewport: CGSize) -> CGFloat { 1 }
    public static func doubleTapScale(image: CGSize, viewport: CGSize) -> CGFloat { 1 }
    public static func zoomRect(around point: CGPoint, scale: CGFloat, viewport: CGSize) -> CGRect { .zero }
    public static func centeringInsets(content: CGSize, viewport: CGSize) -> (horizontal: CGFloat, vertical: CGFloat) { (0, 0) }
}
