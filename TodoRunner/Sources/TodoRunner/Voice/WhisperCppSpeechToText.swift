import Foundation

/// Local whisper.cpp (`whisper-cli`) as a separate process. The recording is converted to 16 kHz mono WAV with the system tool
/// `afconvert` next to the input (same per-job folder, removed afterwards). No network: the model is a local file.
public struct WhisperCppSpeechToText: SpeechToText {
    public let binary: URL
    public let model: URL
    public let timeout: TimeInterval
    public init(binary: URL, model: URL, timeout: TimeInterval = 120) { self.binary = binary; self.model = model; self.timeout = timeout }

    public var isReady: Bool {
        FileManager.default.isExecutableFile(atPath: binary.path) && FileManager.default.fileExists(atPath: model.path)
    }

    public func transcribe(audioFile: URL) async throws -> String {
        guard isReady else { throw VoiceEngineError.engineUnavailable }
        let wav = audioFile.deletingPathExtension().appendingPathExtension("16k.wav")
        defer { try? FileManager.default.removeItem(at: wav) }
        _ = try await Self.run(URL(fileURLWithPath: "/usr/bin/afconvert"),
                               ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", audioFile.path, wav.path], timeout: timeout)
        let text = try await Self.run(binary, ["-m", model.path, "-f", wav.path, "-l", "de", "-nt", "-np"], timeout: timeout)
        let transcript = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        guard !transcript.isEmpty else { throw VoiceEngineError.emptyResult }
        return transcript
    }

    /// Runs a process to completion (killed after `timeout`) and returns its standard output. Non-zero exit throws.
    static func run(_ executable: URL, _ arguments: [String], timeout: TimeInterval) async throws -> String {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let exited = AsyncStream<Void> { continuation in process.terminationHandler = { _ in continuation.finish() } }
        do { try process.run() } catch { throw VoiceEngineError.processFailed("start") }
        let reader = Task.detached { output.fileHandleForReading.readDataToEndOfFile() }
        let killer = Task.detached { [process] in
            try? await Task.sleep(for: .seconds(timeout))
            if process.isRunning { process.terminate() }
        }
        await withTaskCancellationHandler {
            for await _ in exited {}
        } onCancel: { if process.isRunning { process.terminate() } }
        killer.cancel()
        let data = await reader.value
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            throw VoiceEngineError.processFailed("exit \(process.terminationStatus)")
        }
        return String(decoding: data, as: UTF8.self)
    }
}
