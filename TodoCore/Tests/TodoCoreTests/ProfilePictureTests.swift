import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import TodoCore

final class ProfilePictureTests: XCTestCase {
    func testUnzoomedSquareImageIsTakenWhole() {
        let crop = AvatarCrop(imageSize: CGSize(width: 800, height: 800), viewSide: 200)
        XCTAssertEqual(crop.sourceRect, CGRect(x: 0, y: 0, width: 800, height: 800))
    }

    func testLandscapeImageStartsCenteredAndPansOnlyAlongItsLongSide() {
        var crop = AvatarCrop(imageSize: CGSize(width: 1200, height: 800), viewSide: 200)
        XCTAssertEqual(crop.sourceRect, CGRect(x: 200, y: 0, width: 800, height: 800))
        crop.pan(by: CGSize(width: 1000, height: 1000))
        XCTAssertEqual(crop.sourceRect, CGRect(x: 0, y: 0, width: 800, height: 800), "stops at the edge")
        crop.pan(by: CGSize(width: -10, height: -10))
        XCTAssertEqual(crop.sourceRect.minX, 40, accuracy: 0.001, "10 pt on screen are 40 px of the image")
        XCTAssertEqual(crop.sourceRect.minY, 0)
    }

    func testZoomIsLimitedAndZoomingOutPullsTheCropBackInside() {
        var crop = AvatarCrop(imageSize: CGSize(width: 900, height: 900), viewSide: 300)
        crop.setZoom(9)
        XCTAssertEqual(crop.zoom, 3)
        XCTAssertEqual(crop.sourceRect, CGRect(x: 300, y: 300, width: 300, height: 300))
        crop.pan(by: CGSize(width: -1000, height: -1000))
        XCTAssertEqual(crop.sourceRect.origin, CGPoint(x: 600, y: 600))
        crop.setZoom(0.2)
        XCTAssertEqual(crop.zoom, 1)
        XCTAssertEqual(crop.sourceRect, CGRect(x: 0, y: 0, width: 900, height: 900))
    }

    func testRenderedPictureIsASquareJPEGOfTheChosenPartWithoutMetadata() throws {
        // Left half red, right half blue, with a GPS position in the file.
        let source = try image(width: 1600, height: 800) { context in
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 800))
            context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
            context.fill(CGRect(x: 800, y: 0, width: 800, height: 800))
        }
        let picked = try XCTUnwrap(ProfilePicture.decode(source))
        var crop = AvatarCrop(imageSize: CGSize(width: picked.width, height: picked.height), viewSide: 200)
        crop.pan(by: CGSize(width: -500, height: 0))
        let data = try XCTUnwrap(ProfilePicture.jpeg(picked, crop: crop))

        let result = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(result) as String?, UTType.jpeg.identifier)
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(result, 0, nil) as? [CFString: Any])
        XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, ProfilePicture.uploadSide)
        XCTAssertEqual(properties[kCGImagePropertyPixelHeight] as? Int, ProfilePicture.uploadSide)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        let (red, blue) = try centerColor(of: data)
        XCTAssertGreaterThan(blue, 200)
        XCTAssertLessThan(red, 60)
    }

    func testDataThatIsNoImageIsRejected() {
        XCTAssertNil(ProfilePicture.decode(Data("<svg/>".utf8)))
    }

    private func image(width: Int, height: Int, draw: (CGContext) -> Void) throws -> Data {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        draw(context)
        let output = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 52.5, kCGImagePropertyGPSLatitudeRef: "N"]
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), [kCGImagePropertyGPSDictionary: gps] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private func centerColor(of data: Data) throws -> (Int, Int) {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: -image.width / 2, y: -image.height / 2, width: image.width, height: image.height))
        return (Int(pixel[0]), Int(pixel[2]))
    }
}

final class ProfilePictureAPITests: XCTestCase {
    private let user = UUID()
    private let store = InMemoryTokenStore()
    private var client: APIClient!

    override func setUp() {
        MockURLProtocol.seen = []
        MockURLProtocol.handler = nil
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = APIClient(baseURL: URL(string: "http://test.invalid")!, session: URLSession(configuration: config), tokenStore: store)
        client.cache = ResponseCache()
    }

    func testVersionsListOnlyPeopleWithAPicture() async throws {
        MockURLProtocol.handler = { [user] _ in (200, Data(#"{"avatars":{"\#(user.uuidString.lowercased())":"0123456789abcdef"}}"#.utf8)) }
        let versions = try await client.avatarVersions()
        XCTAssertEqual(versions, [user: "0123456789abcdef"])
        XCTAssertEqual(MockURLProtocol.seen.first?.url?.path, "/v1/avatars")
    }

    func testUploadSendsBase64JSONAndReturnsTheVersion() async throws {
        MockURLProtocol.handler = { _ in (200, Data(#"{"version":"aa"}"#.utf8)) }
        let version = try await client.setAvatar(Data([1, 2, 3]))
        XCTAssertEqual(version, "aa")
        let request = try XCTUnwrap(MockURLProtocol.seen.first)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.path, "/v1/me/avatar")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: String])
        XCTAssertEqual(body, ["data": "AQID"])
    }

    func testRemoveDeletesOwnPicture() async throws {
        MockURLProtocol.handler = { _ in (204, Data()) }
        try await client.removeAvatar()
        XCTAssertEqual(MockURLProtocol.seen.first?.httpMethod, "DELETE")
        XCTAssertEqual(MockURLProtocol.seen.first?.url?.path, "/v1/me/avatar")
    }

    func testImageIsFetchedOncePerVersionAndStaysAvailableOffline() async throws {
        MockURLProtocol.handler = { _ in (200, Data("image".utf8)) }
        for _ in 0..<2 {
            let data = try await client.avatarImage(userID: user, version: "v1")
            XCTAssertEqual(data, Data("image".utf8))
        }
        let offline = try await client.remembered.avatarImage(userID: user, version: "v1")
        XCTAssertEqual(offline, Data("image".utf8))
        XCTAssertEqual(MockURLProtocol.seen.count, 1)
        XCTAssertEqual(MockURLProtocol.seen.first?.url?.path, "/v1/users/\(user.uuidString)/avatar")
        XCTAssertEqual(MockURLProtocol.seen.first?.url?.query, "v=v1")
        _ = try await client.avatarImage(userID: user, version: "v2")
        XCTAssertEqual(MockURLProtocol.seen.count, 2, "a new version is a new picture")
    }

    func testServerWithoutProfilePicturesAnswersNotFound() async {
        MockURLProtocol.handler = { _ in (404, Data()) }
        do { _ = try await client.avatarVersions(); XCTFail() } catch { XCTAssertEqual(error as? APIError, .notFound) }
    }
}
