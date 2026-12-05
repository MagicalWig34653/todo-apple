import XCTest
@testable import TodoCore

/// Telefon T3 against a real backend (`TODO_LIVE_BASE_URL`, same fixture as `LiveEtappe2Tests`): the app's VoIP
/// registration and outcome calls against the server part of card 385ECBD5. A local backend has no APNs key, so a call
/// reaches no device and is `missed` at once; real ringing needs a device (docs/STATUS.md).
extension LiveEtappe2Tests {
    /// `POST /v1/calls` as the brain does it (MCP `start_call`); the app itself never starts a call.
    private func startCall(_ f: Fixture, reason: String) async throws -> CallRecord {
        var request = URLRequest(url: f.admin.baseURL.appending(path: "v1/calls"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(try XCTUnwrap(try f.adminStore.load()))", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["reason": reason])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 404 { throw XCTSkip("server without calls (before card 385ECBD5)") }
        if status == 409, String(decoding: data, as: UTF8.self).contains("quiet_hours") {
            throw XCTSkip("server quiet hours (22:00 to 07:00 Berlin): no call can be started now")
        }
        XCTAssertEqual(status, 201, String(decoding: data, as: UTF8.self))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { d in
            let raw = try d.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: raw) ?? ISO8601DateFormatter().date(from: raw) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: raw))
        }
        return try decoder.decode(CallRecord.self, from: data)
    }

    func testLiveVoIPRegistrationAndCallOutcome() async throws {
        let f = try await fixture(); let a = f.admin
        let token = String(repeating: UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(), count: 2)
        let registration = VoIPRegistration(token: token, bundleId: "de.linolaske.todo", environment: .sandbox, appVersion: "0.1.1")
        let d1: VoIPDevice
        do { d1 = try await a.registerVoIPDevice(registration) }
        catch { if APIClient.isPushUnavailable(error) { throw XCTSkip("server without VoIP endpoints") }; throw error }
        let d2 = try await a.registerVoIPDevice(registration)
        XCTAssertEqual(d1.id, d2.id, "registration is idempotent per token")
        XCTAssertEqual(d1.environment, .sandbox); XCTAssertEqual(d1.bundleId, "de.linolaske.todo")
        do { try await f.bob.revokeVoIPDevice(d1.id); XCTFail("foreign device") } catch { XCTAssertEqual(error as? APIError, .notFound) }

        // Without an APNs key no device is reached: the server marks the call missed at once.
        let call = try await startCall(f, reason: "Live-Test \(f.suffix)")
        XCTAssertEqual(call.deliveredDevices, 0); XCTAssertEqual(call.status, .missed)
        do { _ = try await a.reportCallOutcome(call.id, .answered); XCTFail("call is no longer ringing") }
        catch { XCTAssertEqual(error as? APIError, .conflict(reason: "call_not_ringing")) }
        // What the app reports when answering finds no conversation (Abnahme f-e98633bf B1): missed, accepted as is.
        let missed = try await a.reportCallOutcome(call.id, .missed)
        XCTAssertEqual(missed.status, .missed)

        // The reason reaches the app only through the session, never through the push (B3).
        let read = try await a.call(call.id)
        XCTAssertEqual(read.reason, "Live-Test \(f.suffix)")
        let list = try await a.listCalls(limit: 5)
        XCTAssertEqual(list.first?.id, call.id, "newest first")
        XCTAssertEqual(list.first?.reason, "Live-Test \(f.suffix)")
        do { _ = try await f.bob.call(call.id); XCTFail("foreign call") } catch { XCTAssertEqual(error as? APIError, .notFound) }
        do { _ = try await f.bob.reportCallOutcome(call.id, .declined); XCTFail("foreign call") }
        catch { XCTAssertEqual(error as? APIError, .notFound) }

        try await a.revokeVoIPDevice(d1.id)
        do { try await a.revokeVoIPDevice(d1.id); XCTFail("already revoked") } catch { XCTAssertEqual(error as? APIError, .notFound) }
    }
}
