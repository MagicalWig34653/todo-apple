import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The square the person picks out of an image: `zoom` 1 fits the shorter side into the crop view, panning moves the
/// image under it and never past an edge. View lengths are points, `sourceRect` is in image pixels.
public struct AvatarCrop: Equatable, Sendable {
    public static let zoomRange: ClosedRange<Double> = 1...3

    public let imageSize: CGSize
    public private(set) var viewSide: Double
    public private(set) var zoom: Double = 1
    /// How far the image center is moved away from the view center.
    public private(set) var offset: CGSize = .zero

    public init(imageSize: CGSize, viewSide: Double) {
        self.imageSize = imageSize
        self.viewSide = viewSide
    }

    /// Points per image pixel.
    private var scale: Double { viewSide / min(imageSize.width, imageSize.height) * zoom }

    public var displaySize: CGSize { CGSize(width: imageSize.width * scale, height: imageSize.height * scale) }

    public mutating func setZoom(_ value: Double) {
        zoom = min(max(value, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        pan(by: .zero)
    }

    public mutating func pan(by delta: CGSize) {
        let size = displaySize
        let x = max(0, (size.width - viewSide) / 2), y = max(0, (size.height - viewSide) / 2)
        offset = CGSize(width: min(max(offset.width + delta.width, -x), x), height: min(max(offset.height + delta.height, -y), y))
    }

    public var sourceRect: CGRect {
        let side = min(imageSize.width, imageSize.height) / zoom
        return CGRect(x: (imageSize.width - side) / 2 - offset.width / scale,
                      y: (imageSize.height - side) / 2 - offset.height / scale, width: side, height: side)
    }
}

/// Turns a picked photo into what is uploaded.
public enum ProfilePicture {
    public static let uploadSide = 512

    /// The image upright (orientation applied) and no larger than needed; nil for anything that is not a raster image.
    public static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3 * uploadSide * 2,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// The chosen square on white, as a new JPEG: nothing of the file's metadata (place, camera) survives.
    public static func jpeg(_ image: CGImage, crop: AvatarCrop) -> Data? {
        let rect = crop.sourceRect.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let side = uploadSide
        guard let part = image.cropping(to: rect),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.draw(part, in: CGRect(x: 0, y: 0, width: side, height: side))
        let output = NSMutableData()
        guard let result = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, result, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}

/// REST contract: docs/PROFILBILD-API.md in the server repository.
extension APIClient {
    private struct AvatarList: Decodable { let avatars: [String: String] }
    private struct AvatarUpload: Encodable { let data: Data }  // `Data` encodes as base64
    private struct AvatarVersion: Decodable { let version: String }

    /// Everyone with a picture this account may see, with the version of each picture. 404: server without pictures.
    public func avatarVersions() async throws -> [UUID: String] {
        let list: AvatarList = try await send("GET", "v1/avatars")
        return Dictionary(list.avatars.compactMap { key, version in UUID(uuidString: key).map { ($0, version) } },
                          uniquingKeysWith: { first, _ in first })
    }

    /// A version never changes its content, so it is fetched once and then served from the account's cache.
    public func avatarImage(userID: UUID, version: String) async throws -> Data {
        let request = try makeRequest("GET", "v1/users/\(userID.uuidString)/avatar", query: [URLQueryItem(name: "v", value: version)],
                                      body: nil, auth: true, headers: ["Accept": "image/jpeg"])
        let key = request.url?.absoluteString
        if let key, let data = cache?.data(for: key) { return data }
        let data = try await performWithStatus(request).0
        if let key { cache?.store(data, for: key) }
        return data
    }

    /// Replaces the own picture; returns its version.
    public func setAvatar(_ image: Data) async throws -> String {
        let result: AvatarVersion = try await send("PUT", "v1/me/avatar", body: AvatarUpload(data: image))
        return result.version
    }

    public func removeAvatar() async throws {
        try await sendNoContent("DELETE", "v1/me/avatar")
    }
}
