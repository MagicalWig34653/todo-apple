import Foundation
import Security

/// Persists the session bearer token.
public protocol TokenStore: Sendable {
    func load() throws -> String?
    func save(_ token: String) throws
    func clear() throws
}

public struct KeychainError: Error, Equatable, Sendable {
    public let status: Int32
}

/// Keychain-backed token store (generic password item, available after first unlock, this device only).
/// The three Security calls, so tests can stand in for the keychain.
struct KeychainAccess: Sendable {
    var copy: @Sendable (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus = { SecItemCopyMatching($0, $1) }
    var add: @Sendable (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus = { SecItemAdd($0, $1) }
    var delete: @Sendable (CFDictionary) -> OSStatus = { SecItemDelete($0) }
}

public struct KeychainTokenStore: TokenStore {
    private let service: String
    private let account: String
    private let keychain: KeychainAccess

    public init(service: String = "todo.session", account: String = "bearer-token") {
        self.init(service: service, account: account, keychain: KeychainAccess())
    }

    init(service: String = "todo.session", account: String = "bearer-token", keychain: KeychainAccess) {
        self.service = service
        self.account = account
        self.keychain = keychain
    }

    /// Where the session may live, the preferred place first. On the Mac the share extension can only read the data
    /// protection keychain (card 2ED1127F); the login keychain holds sessions of older builds and unsigned ones.
    /// On iOS there is only the one keychain.
    private var places: [[String: Any]] {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        #if os(macOS)
        return [base.merging([kSecUseDataProtectionKeychain as String: true]) { $1 }, base]
        #else
        return [base]
        #endif
    }

    public func load() throws -> String? {
        for (index, place) in places.enumerated() {
            var query = place
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var item: CFTypeRef?
            let status = keychain.copy(query as CFDictionary, &item)
            if status == errSecItemNotFound || (status == errSecMissingEntitlement && index < places.count - 1) { continue }
            guard status == errSecSuccess, let data = item as? Data, let token = String(data: data, encoding: .utf8) else {
                throw KeychainError(status: status)
            }
            if index > 0 { try? save(token) }  // Moves it where the extension can read it.
            return token
        }
        return nil
    }

    public func save(_ token: String) throws {
        try clear()
        var status = errSecMissingEntitlement
        for place in places {
            var query = place
            query[kSecValueData as String] = Data(token.utf8)
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = keychain.add(query as CFDictionary, nil)
            if status != errSecMissingEntitlement { break }
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public func clear() throws {
        for place in places {
            let status = keychain.delete(place as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound || status == errSecMissingEntitlement else {
                throw KeychainError(status: status)
            }
        }
    }
}

/// The one place the app gets its session store from.
///
/// Debug builds on the Mac keep the session in memory: to macOS every new build is a new app, so reading the login
/// keychain asked the user for permission on every agent build and test run (card 162EDA41). They ask to sign in
/// again after a restart. Release builds (TestFlight) and iOS (the simulator has its own keychain) use the keychain.
public enum SessionStores {
    #if DEBUG && os(macOS)
    private static let lock = NSLock()
    nonisolated(unsafe) private static var memory: [String: InMemoryTokenStore] = [:]
    #endif

    public static func forServer(_ account: String) -> any TokenStore {
        #if DEBUG && os(macOS)
        return lock.withLock {
            if let store = memory[account] { return store }
            let store = InMemoryTokenStore()
            memory[account] = store
            return store
        }
        #else
        return KeychainTokenStore(account: account)
        #endif
    }
}

/// Non-persistent store for tests and previews.
public final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    public init(token: String? = nil) { self.token = token }

    public func load() throws -> String? { lock.withLock { token } }
    public func save(_ token: String) throws { lock.withLock { self.token = token } }
    public func clear() throws { lock.withLock { token = nil } }
}
