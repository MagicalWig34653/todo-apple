#if os(macOS)
import Security
import XCTest
@testable import TodoCore

/// Card 2ED1127F: the Mac share extension can only read the data protection keychain, so the app keeps the session there.
/// A stand-in keychain: the real one of the Mac's user is never touched (card 162EDA41).
final class SharedKeychainTests: XCTestCase {
    private final class Fake: @unchecked Sendable {
        var shared: Data?, login: Data?
        var entitled = true

        var access: KeychainAccess {
            KeychainAccess(
                copy: { query, out in
                    let isShared = Self.isShared(query)
                    if isShared, !self.entitled { return errSecMissingEntitlement }
                    guard let data = isShared ? self.shared : self.login else { return errSecItemNotFound }
                    out?.pointee = data as CFData
                    return errSecSuccess
                },
                add: { query, _ in
                    let isShared = Self.isShared(query)
                    if isShared, !self.entitled { return errSecMissingEntitlement }
                    let data = (query as NSDictionary)[kSecValueData as String] as? Data
                    if isShared { self.shared = data } else { self.login = data }
                    return errSecSuccess
                },
                delete: { query in
                    let isShared = Self.isShared(query)
                    if isShared, !self.entitled { return errSecMissingEntitlement }
                    if isShared { self.shared = nil } else { self.login = nil }
                    return errSecSuccess
                })
        }

        static func isShared(_ query: CFDictionary) -> Bool {
            (query as NSDictionary)[kSecUseDataProtectionKeychain as String] as? Bool == true
        }
    }

    private let fake = Fake()
    private var store: KeychainTokenStore { KeychainTokenStore(account: "a", keychain: fake.access) }

    func testAnExistingSessionMovesToTheSharedKeychainWithoutSigningOut() throws {
        fake.login = Data("old".utf8)
        XCTAssertEqual(try store.load(), "old")
        XCTAssertEqual(fake.shared, Data("old".utf8))
        XCTAssertNil(fake.login, "a second copy would outlive sign-out in an older build")
    }

    func testSaveAndClearReachBothPlaces() throws {
        fake.login = Data("old".utf8)
        try store.save("new")
        XCTAssertEqual(fake.shared, Data("new".utf8))
        XCTAssertNil(fake.login)
        fake.login = Data("stray".utf8)
        try store.clear()
        XCTAssertNil(fake.shared)
        XCTAssertNil(fake.login)
        XCTAssertNil(try store.load())
    }

    func testWithoutTheEntitlementTheLoginKeychainKeepsWorking() throws {
        fake.entitled = false
        try store.save("token")
        XCTAssertEqual(fake.login, Data("token".utf8))
        XCTAssertEqual(try store.load(), "token")
        try store.clear()
        XCTAssertNil(try store.load())
    }
}
#endif
