import CoreGraphics
import Foundation
import TodoCore

/// The signed-in person's profile picture (B05C5E03).
extension AppModel {
    /// Asks the server for the current picture; offline the shown one stays. `fromCache` (app start) first shows what
    /// was remembered, never after a change: the remembered version list may still be the one from before it.
    func loadProfilePicture(fromCache: Bool = false) async {
        #if os(iOS)
        guard let client, let id = user?.id else { return }
        profilePictureTurn += 1
        let turn = profilePictureTurn
        if fromCache {
            do {
                let remembered = try await Self.picture(of: id, client.remembered)
                guard turn == profilePictureTurn else { return }
                profilePicturesAvailable = true
                profilePicture = remembered
            } catch {}  // nothing remembered yet
        }
        do {
            let fresh = try await Self.picture(of: id, client)
            guard turn == profilePictureTurn else { return }
            profilePicturesAvailable = true
            profilePicture = fresh
        } catch APIError.notFound {
            guard turn == profilePictureTurn else { return }
            profilePicturesAvailable = false
            profilePicture = nil
        } catch {}
        #endif
    }

    /// nil: this person has no picture.
    private static func picture(of id: UUID, _ client: APIClient) async throws -> CGImage? {
        guard let version = try await client.avatarVersions()[id] else { return nil }
        return ProfilePicture.decode(try await client.avatarImage(userID: id, version: version))
    }

    func saveProfilePicture(_ jpeg: Data) async throws {
        guard let client else { throw CancellationError() }
        _ = try await client.setAvatar(jpeg)
        profilePictureTurn += 1
        // What was sent is what the server stores, only smaller: show it now, then take the stored one.
        profilePicture = ProfilePicture.decode(jpeg)
        await loadProfilePicture()
    }

    func removeProfilePicture() async throws {
        guard let client else { throw CancellationError() }
        try await client.removeAvatar()
        profilePictureTurn += 1
        profilePicture = nil
        await loadProfilePicture()
    }
}
