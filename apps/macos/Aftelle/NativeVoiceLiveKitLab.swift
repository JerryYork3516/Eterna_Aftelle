#if DEBUG && NATIVE_VOICE_LIVEKIT_AEC3
import CryptoKit
import Darwin
import Foundation

@MainActor
final class NativeVoiceLiveKitLab {
    struct Result {
        let wav: Data
        let residentSHA256: String
    }

    private enum Mode { case preflight, simulation, oneDeviceRun }

    private enum LabError: LocalizedError {
        case unavailable, resident, storage, child
        nonisolated var errorDescription: String? {
            switch self {
            case .unavailable: "当前启动方式无法开始录音。"
            case .resident: "无法读取核准的居民 WAV，或素材校验未通过。"
            case .storage: "无法准备私有临时目录或读取录音。"
            case .child: "音频探针未完成录音和停机验证。"
            }
        }
    }

    private struct ChildOutput: Sendable {
        var facts: [String: String] = [:]
        var phases: [String] = []
        var stopped = false
        var recorded = false
        var complete = true
    }

    private struct ChildResult: Sendable {
        let cleanExit: Bool
        let output: ChildOutput
    }

    private static let residentDigest = "774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea"
    private nonisolated static let phases = ["solo", "overlap", "recovery", "quiet", "stopping"]
    private nonisolated static let preflightValues: [String: Set<String>] = [
        "preflight_route": ["ready", "blocked"],
        "preflight_mic": ["authorized", "not_determined", "denied", "restricted", "unknown"],
        "preflight_mic_mode": ["standard", "nonstandard"],
        "preflight_resident": ["ready", "missing", "invalid"],
        "preflight_storage": ["ready", "blocked"],
        "preflight_apm": ["verified_stopped", "failed"],
        "preflight_apm_scope": ["standalone_factory_rechecked_at_device_start"]
    ]

    private let probeDir: URL
    private let mode: Mode
    private var consumedAuthorization = false
    private var operationInProgress = false
    private var terminating = false
    private var child: Process?
    private var operationFinished: [CheckedContinuation<Void, Never>] = []

    var isSimulation: Bool { mode == .simulation }
    var canStart: Bool {
        !terminating && !operationInProgress &&
            (isSimulation || (mode == .oneDeviceRun && !consumedAuthorization))
    }

    private init(probeDir: URL, mode: Mode) {
        self.probeDir = probeDir
        self.mode = mode
    }

    static func parse(_ arguments: [String]) -> NativeVoiceLiveKitLab? {
        guard (3...4).contains(arguments.count), arguments[1] == "--livekit-aec3-lab",
              arguments[2].hasPrefix("/") else { return nil }
        let mode: Mode
        switch arguments.dropFirst(3).first {
        case nil: mode = .preflight
        case "--simulate": mode = .simulation
        case "--authorize-one-device-run": mode = .oneDeviceRun
        default: return nil
        }
        return NativeVoiceLiveKitLab(
            probeDir: URL(fileURLWithPath: arguments[2], isDirectory: true).resolvingSymlinksInPath(),
            mode: mode
        )
    }

    func preflight(_ bookmark: Data?) async -> [String: String] {
        while operationInProgress, !terminating, !Task.isCancelled {
            await waitForOperation()
        }
        guard !terminating, !Task.isCancelled else { return [:] }
        if isSimulation {
            return [
                "preflight_route": "ready", "preflight_mic": "authorized",
                "preflight_mic_mode": "standard", "preflight_resident": "ready",
                "preflight_storage": "ready", "preflight_apm": "verified_stopped",
                "preflight_apm_scope": "simulated"
            ]
        }

        operationInProgress = true
        defer { finishOperation() }
        guard let folder = try? makePrivateFolder() else { return ["preflight_storage": "blocked"] }
        defer { removePrivateFolder(folder) }

        let staged = folder.appendingPathComponent("resident.wav")
        let mediaAvailable = bookmark.flatMap { try? stage($0, to: staged) } != nil
        let capture = folder.appendingPathComponent("capture.wav")
        guard let result = try? await execute([
            "--ui-preflight", mediaAvailable ? staged.path : "-", capture.path
        ]), result.cleanExit, result.output.complete, !terminating, !Task.isCancelled else {
            return [:]
        }
        var facts = result.output.facts
        if bookmark != nil && !mediaAvailable { facts["preflight_resident"] = "invalid" }
        return facts
    }

    func run(
        _ bookmark: Data, retainWAV: Bool, onCue: @escaping @MainActor (String) -> Void
    ) async throws -> Result {
        guard canStart, retainWAV else { throw LabError.unavailable }
        try Task.checkCancellation()
        operationInProgress = true
        defer { finishOperation() }

        if isSimulation {
            for phase in Self.phases {
                try await Task.sleep(for: .milliseconds(60))
                guard !terminating else { throw CancellationError() }
                onCue(phase)
            }
            let signal = makeSyntheticWAV()
            return Result(wav: signal, residentSHA256: "SIMULATED")
        }

        let folder = try makePrivateFolder()
        defer { removePrivateFolder(folder) }
        let staged = folder.appendingPathComponent("resident.wav")
        let digest = try stage(bookmark, to: staged)
        guard digest == Self.residentDigest else { throw LabError.resident }

        let capture = folder.appendingPathComponent("capture.wav")
        try Task.checkCancellation()
        consumedAuthorization = true
        let result = try await execute([
            "--device-ui", "--authorize-device", "--standard-mic-mode", staged.path, capture.path
        ], onCue: onCue)

        try Task.checkCancellation()
        guard !terminating, result.cleanExit, result.output.complete, result.output.stopped,
              result.output.recorded, result.output.phases == Self.phases else { throw LabError.child }
        let wav: Data
        do {
            wav = try Self.readRegularFile(capture, limit: 15 * 48_000 * 2 + 44)
            guard Self.isCompleteWAV(wav) else { throw LabError.storage }
        } catch {
            throw LabError.storage
        }
        return Result(wav: wav, residentSHA256: digest)
    }

    func stopForTermination() async {
        terminating = true
        if let child, child.isRunning { child.interrupt() }
        guard operationInProgress else { return }
        await waitForOperation()
    }

    private func waitForOperation() async {
        await withCheckedContinuation { operationFinished.append($0) }
    }

    private func finishOperation() {
        operationInProgress = false
        for continuation in operationFinished { continuation.resume() }
        operationFinished.removeAll()
    }

    private func execute(
        _ arguments: [String], onCue: (@MainActor (String) -> Void)? = nil
    ) async throws -> ChildResult {
        let helper = probeDir.appendingPathComponent("probe")
        let library = probeDir.appendingPathComponent("LiveKitWebRTC.framework/LiveKitWebRTC")
        try validatePreparedChild(helper: helper, library: library)
        guard !terminating else { throw CancellationError() }
        try Task.checkCancellation()

        let live = arguments.first == "--device-ui"
        let output = Pipe()
        let input = live ? Pipe() : nil
        if let writer = input?.fileHandleForWriting,
           fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) < 0 {
            throw LabError.child
        }
        let process = Process()
        process.executableURL = helper
        process.currentDirectoryURL = probeDir
        process.arguments = [library.path] + arguments
        process.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("DYLD_") }
        process.standardOutput = output
        process.standardInput = input.map { $0 as Any } ?? FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let exit = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
        process.terminationHandler = { process in
            exit.continuation.yield(process.terminationReason == .exit && process.terminationStatus == 0)
            exit.continuation.finish()
        }
        do { try process.run() } catch { throw LabError.child }
        child = process
        defer { child = nil }
        try? output.fileHandleForWriting.close()
        try? input?.fileHandleForReading.close()

        let readHandle = output.fileHandleForReading
        let reader = Task.detached {
            await Self.readChildOutput(readHandle, onCue: onCue)
        }
        let completion = Task.detached {
            var events = exit.stream.makeAsyncIterator()
            let cleanExit = await events.next() ?? false
            let output = await reader.value
            return ChildResult(cleanExit: cleanExit, output: output)
        }

        return await withTaskCancellationHandler {
            var sentHandshake = !live
            if let writer = input?.fileHandleForWriting {
                if !Task.isCancelled {
                    do {
                        try writer.write(contentsOf: Data("start-authorized-local-recording\n".utf8))
                        sentHandshake = true
                    } catch {
                        if process.isRunning { process.interrupt() }
                    }
                }
                try? writer.close()
            }
            let result = await completion.value
            return ChildResult(cleanExit: result.cleanExit && sentHandshake, output: result.output)
        } onCancel: {
            if process.isRunning { process.interrupt() }
        }
    }

    private func validatePreparedChild(helper: URL, library: URL) throws {
        let directory = probeDir.path == "/" ? "/" : probeDir.path + "/"
        let helperResolved = helper.resolvingSymlinksInPath()
        let libraryResolved = library.resolvingSymlinksInPath()
        guard helperResolved.path == helper.path,
              libraryResolved.path.hasPrefix(directory + "LiveKitWebRTC.framework/"),
              FileManager.default.isExecutableFile(atPath: helper.path),
              (try? helper.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              (try? libraryResolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            throw LabError.child
        }
    }

    private nonisolated static func readChildOutput(
        _ handle: FileHandle, onCue: (@MainActor (String) -> Void)?
    ) async -> ChildOutput {
        defer { try? handle.close() }
        var result = ChildOutput()
        var line = [UInt8]()
        var bytesSeen = 0
        do {
            while let bytes = try handle.read(upToCount: 4_096), !bytes.isEmpty {
                if bytesSeen + bytes.count > 128 * 1_024 {
                    result.complete = false
                    continue
                }
                bytesSeen += bytes.count
                for byte in bytes {
                    if byte != 10 {
                        if line.count < 2_048 { line.append(byte) } else { result.complete = false }
                        continue
                    }
                    if result.complete, let text = String(bytes: line, encoding: .utf8),
                       let phase = recordLine(text, in: &result), let onCue {
                        await onCue(phase)
                    }
                    line.removeAll(keepingCapacity: true)
                }
            }
        } catch {
            result.complete = false
        }
        if !line.isEmpty { result.complete = false }
        return result
    }

    private nonisolated static func recordLine(_ line: String, in output: inout ChildOutput) -> String? {
        if line == "adm_stop_release=1 admitted_probe_callbacks_drained=1" {
            output.stopped = true
        } else if line == "device_result=completed" {
            output.recorded = true
        } else if let equals = line.firstIndex(of: "=") {
            let key = String(line[..<equals])
            let value = String(line[line.index(after: equals)...])
            if key == "phase" {
                guard output.phases.count < phases.count, phases[output.phases.count] == value else {
                    output.complete = false
                    return nil
                }
                output.phases.append(value)
                return value
            }
            if preflightValues[key]?.contains(value) == true {
                if let previous = output.facts[key], previous != value { output.complete = false }
                output.facts[key] = value
            }
        }
        return nil
    }

    private func makePrivateFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("aftelle-livekit-ui-" + UUID().uuidString, isDirectory: true)
        guard mkdir(folder.path, 0o700) == 0 else { throw LabError.storage }
        return folder
    }

    private func removePrivateFolder(_ folder: URL) {
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            // Keep path details out of both UI and logs.
            fputs("livekit_lab_staging_cleanup_failed\n", stderr)
        }
    }

    private func stage(_ bookmark: Data, to destination: URL) throws -> String {
        do {
            var stale = false
            let source = try URL(
                resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI],
                relativeTo: nil, bookmarkDataIsStale: &stale
            )
            guard !stale, source.isFileURL, source.startAccessingSecurityScopedResource() else {
                throw LabError.resident
            }
            defer { source.stopAccessingSecurityScopedResource() }

            let bytes = try Self.readRegularFile(source, limit: 1_024 * 1_024)
            let fd = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw LabError.storage }
            let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            try file.write(contentsOf: bytes)
            try file.close()
            return Self.sha256(bytes)
        } catch {
            throw LabError.resident
        }
    }

    private nonisolated static func readRegularFile(_ url: URL, limit: Int) throws -> Data {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw LabError.storage }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size > 0, info.st_size <= limit else { throw LabError.storage }
        var bytes = Data()
        bytes.reserveCapacity(Int(info.st_size))
        while let chunk = try file.read(upToCount: min(16_384, limit + 1 - bytes.count)), !chunk.isEmpty {
            bytes.append(chunk)
            guard bytes.count <= limit else { throw LabError.storage }
        }
        guard bytes.count == info.st_size else { throw LabError.storage }
        return bytes
    }

    private nonisolated static func sha256(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func isCompleteWAV(_ wav: Data) -> Bool {
        guard wav.count > 44, wav.prefix(4) == Data("RIFF".utf8),
              wav[8..<16] == Data("WAVEfmt ".utf8),
              wav[36..<40] == Data("data".utf8) else { return false }
        func littleEndian(_ range: Range<Int>) -> Int {
            wav[range].enumerated().reduce(0) { $0 | (Int($1.element) << (8 * $1.offset)) }
        }
        let sampleRate = littleEndian(24..<28)
        let sampleBytes = sampleRate * 15 * 2
        return (8_000...48_000).contains(sampleRate) && littleEndian(16..<20) == 16 &&
            littleEndian(20..<22) == 1 && littleEndian(22..<24) == 1 &&
            littleEndian(28..<32) == sampleRate * 2 && littleEndian(32..<34) == 2 &&
            littleEndian(34..<36) == 16 && littleEndian(40..<44) == sampleBytes &&
            littleEndian(4..<8) + 8 == wav.count && wav.count == sampleBytes + 44
    }

    private func makeSyntheticWAV() -> Data {
        let rate: UInt32 = 24_000
        let samples = (0..<2_400).map { frame in
            Int16(1_500 * sin(Double(frame) * 2 * .pi * 440 / Double(rate)))
        }
        func littleEndian<T: FixedWidthInteger>(_ number: T) -> Data {
            var value = number.littleEndian
            return withUnsafeBytes(of: &value) { Data($0) }
        }
        let dataBytes = 15 * rate * UInt32(MemoryLayout<Int16>.size)
        var wav = Data("RIFF".utf8)
        wav.append(littleEndian(dataBytes + 36))
        wav.append(Data("WAVEfmt ".utf8))
        wav.append(littleEndian(UInt32(16)))
        wav.append(littleEndian(UInt16(1)))
        wav.append(littleEndian(UInt16(1)))
        wav.append(littleEndian(rate))
        wav.append(littleEndian(rate * 2))
        wav.append(littleEndian(UInt16(2)))
        wav.append(littleEndian(UInt16(16)))
        wav.append(Data("data".utf8))
        wav.append(littleEndian(dataBytes))
        for sample in samples { wav.append(littleEndian(sample)) }
        wav.append(Data(repeating: 0, count: Int(dataBytes) - samples.count * MemoryLayout<Int16>.size))
        return wav
    }
}
#endif
