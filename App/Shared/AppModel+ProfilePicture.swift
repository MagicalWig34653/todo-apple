import CoreGraphics
import Foundation
import TodoCore

/// The signed-in person's profile picture (B05C5E03).
extension AppModel {
    /// Shows the remembered picture at once, then what the server has now. Offline the remembered one stays.
    func loadProfilePicture() async {
        #if os(iOS)
        guard let client, let id = user?.id else { return }
        profilePictureTurn += 1
        let turn = profilePictureTurn
        if profilePicture == nil, let remembered = try? await Self.picture(of: id, client.remembered), turn == profilePictureTurn {
            profilePicturesAvailable = true
            profilePicture = remembered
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
