#if canImport(CoreText)
import CoreText
import XCTest

/// Card 622FE789 (Doto for big titles and numbers): the display font ships inside the app with its license, covers the
/// letters of user names, draws the colon as two round dots and is never fetched from outside.
final class DisplayFontTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private let names = ["TodolinoDoto-ExtraBold", "TodolinoDoto-Black"]

    private func font(_ name: String) throws -> CTFont {
        let url = root.appendingPathComponent("App/Fonts/\(name).ttf")
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
        let descriptor = try XCTUnwrap(descriptors?.first, "font file \(name)")
        return CTFontCreateWithFontDescriptor(descriptor, 100, nil)
    }

    private func glyph(_ character: Character, _ font: CTFont) -> CGGlyph {
        var units = Array(String(character).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count)
        return glyphs[0]
    }

    func testBothWeightsShipWithLicenseAndAreRegistered() throws {
        for name in names {
            XCTAssertEqual(CTFontCopyPostScriptName(try font(name)) as String, name)
        }
        let license = try String(contentsOf: root.appendingPathComponent("App/Fonts/OFL-Doto.txt"), encoding: .utf8)
        XCTAssertTrue(license.contains("SIL OPEN FONT LICENSE"))
        XCTAssertTrue(license.contains("The Doto Project Authors"))
        let plist = try String(contentsOf: root.appendingPathComponent("App/Config/Todo-iOS-Info.plist"), encoding: .utf8)
        for name in names { XCTAssertTrue(plist.contains("\(name).ttf"), "UIAppFonts lists \(name)") }
    }

    func testCoversGermanAndLatinExtendedLetters() throws {
        for name in names {
            let font = try font(name)
            for character in "AaÄäÖöÜüßžŽłŁčśńő0123456789%€„“–" {
                XCTAssertNotEqual(glyph(character, font), 0, "\(name) lacks \(character)")
            }
        }
    }

    func testColonIsTwoRoundDots() throws {
        for name in names {
            let font = try font(name)
            let path = try XCTUnwrap(CTFontCreatePathForGlyph(font, glyph(":", font), nil))
            var subpaths = 0
            path.applyWithBlock { if $0.pointee.type == .moveToPoint { subpaths += 1 } }
            XCTAssertEqual(subpaths, 2, "\(name): two dots, not a cross")
        }
    }

    func testNoFontIsFetchedFromOutside() throws {
        for folder in ["App/Shared", "App/Watch", "TodoCore/Sources", "App/Config"] {
            let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            for case let url as URL in files ?? .init() where ["swift", "plist"].contains(url.pathExtension) {
                let text = try String(contentsOf: url, encoding: .utf8)
                for host in ["fonts.googleapis", "fonts.gstatic", "raw.githubusercontent.com/google/fonts", "jsdelivr.net"] {
                    XCTAssertFalse(text.contains(host), "\(url.lastPathComponent) fetches from \(host)")
                }
            }
        }
    }
}
#endif
