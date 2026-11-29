#if DEBUG && NATIVE_VOICE_LIVEKIT_AEC3
import CryptoKit
import Darwin
import Foundation

@MainActor
final class NativeVoiceLiveKitLab {
    struct Result {
        let wav: Data
        let beforeWAV: Data
        let observation: Data?
        let playoutObservation: Data?
        let residentSHA256: String
        let evidence: Evidence
    }

    enum Measurement: Encodable, Sendable {
        case integer(UInt64)
        case signed(Int64)
        case label(String)

        nonisolated func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .integer(let value): try container.encode(value)
            case .signed(let value): try container.encode(value)
            case .label(let value): try container.encode(value)
            }
        }
    }

    struct Evidence: Encodable, Sendable {
        enum Status: String, Encodable, Sendable {
            case completed, failed, cancelled, simulated
        }

        let schemaVersion = 1
        let runID: String
        var status: Status
        let residentSHA256: String
        var wavSHA256: String?
        var beforeWAVSHA256: String? = nil
        var observationSHA256: String? = nil
        var playoutObservationSHA256: String? = nil
        let helperSHA256: String?
        let frameworkSHA256: String?
        let echoedRunIDVerified: Bool
        let phaseSequence: [String]
        let stopVerified: Bool
        let childExitStatus: Int32?
        let childSignal: Int32?
        let facts: [String: Measurement]
        var failures: [String]
        let redactedOutputLines: Int
    }

    struct TrialFailure: LocalizedError {
        let evidence: Evidence

        nonisolated var errorDescription: String? {
            evidence.status == .cancelled
                ? "录音已取消。"
                : "音频探针未完成录音和停机验证。"
        }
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
        var runID: String?
        var measurements: [String: Measurement] = [:]
        var failures: [String] = []
        var redactedLines = 0
    }

    private struct ChildExit: Sendable {
        let status: Int32
        let signalled: Bool
        var normal: Bool { !signalled && status == 0 }
    }

    private struct ChildResult: Sendable {
        let exit: ChildExit?
        let output: ChildOutput
        let errors: ChildOutput
        let sentControl: Bool

        var cleanExit: Bool { exit?.normal == true && sentControl }
    }

    private struct PreparedChild: Sendable {
        let helper: URL
        let library: URL
    }

    private struct BinaryIdentity: Sendable, Equatable {
        let helper: String
        let framework: String
    }

    private enum ChildControl {
        case device, microphone

        var token: String {
            switch self {
            case .device: "start-authorized-local-recording\n"
            case .microphone: "request-microphone-permission-only\n"
            }
        }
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

    private nonisolated static let labelMeasurements: [String: Set<String>] = [
        "fact_route_input": ["TinyUSB"],
        "fact_route_output": ["Mac_mini_speaker"],
        "fact_route_topology": ["direct", "shared_aggregate"],
        "fact_capture_before_source": ["adm_input_mixer_pre_apm"],
        "fact_vp_pre_scope": ["running", "stopped"],
        "fact_vp_post_scope": ["running", "stopped"]
    ]
    private nonisolated static let booleanMeasurements = Set([
        "fact_vp_input_node_active", "fact_route_input_default_match",
        "fact_route_output_default_match", "fact_standard_mic_mode",
        "fact_native_start_attempted", "fact_native_started", "fact_adm_stop_release",
        "fact_callbacks_drained", "fact_evidence_complete"
    ] + ["pre", "post"].flatMap { phase in
        ["aec3", "ns", "gc1", "gc2", "hpf", "factory_aec3"].map { "fact_apm_\(phase)_\($0)" } +
        ["allowed", "requested", "active"].map { "fact_vp_\(phase)_\($0)" }
    })
    private nonisolated static let integerMeasurements: Set<String> = [
        "fact_hw_input_rate_hz", "fact_hw_input_channels",
        "fact_hw_output_rate_hz", "fact_hw_output_channels"
    ]
    private nonisolated static let signedMeasurements: Set<String> = [
        "fact_native_start_status", "fact_native_stop_status", "fact_native_disable_fallback_status"
    ]
    private nonisolated static let groupedMeasurements = [
        "adm_stop_release": ["adm_stop_release", "admitted_probe_callbacks_drained"],
        "render_pre_rate": [
            "render_pre_rate", "blocks_during_playback", "resident_frames",
            "capture_post_rate", "mono_frames", "pcm16_clipped"
        ],
        "mixer_tap_rate": [
            "mixer_tap_rate", "channels", "frames", "nonzero_frames",
            "first_host_ticks", "first_frame_offset", "last_host_ticks", "last_frame_offset"
        ],
        "capture_before_rate": [
            "capture_before_rate", "capture_before_frames", "capture_before_first_host_ticks",
            "capture_before_first_frame_offset", "capture_post_first_callback_host_ticks", "trial_start_host_ticks"
        ]
    ]
    private nonisolated static let nativeFailures = [
        "UI microphone permission mode takes no arguments": "mic_request_arguments",
        "UI microphone permission mode requires the exact authorization line and EOF from its parent control pipe":
            "mic_request_control",
        "UI device mode requires a canonical run UUID": "run_id_invalid",
        "could not protect UI cleanup after the parent closes its pipes": "child_cleanup_protection_failed",
        "UI device mode requires the exact authorization line and EOF from its parent control pipe":
            "device_control_rejected",
        "UI device mode requires existing microphone authorization; no permission was requested":
            "mic_authorization_missing",
        "confirm Standard Mic Mode in Control Center": "mic_mode_nonstandard",
        "default input is not a live TinyUSB device": "default_input_mismatch",
        "default output is not the Mac mini internal speaker": "default_output_mismatch",
        "TinyUSB input level is unreadable or differs from 60.49%": "input_level_mismatch",
        "Mac mini speaker level is unreadable or differs from 59.86%": "output_level_mismatch",
        "device is muted or has an unreadable mute control": "mute_unverified",
        "actual audio unit input device read failed": "active_input_query_failed",
        "actual audio unit output device read failed": "active_output_query_failed",
        "actual audio unit input does not match TinyUSB": "active_input_mismatch",
        "shared audio unit is not a verified private aggregate without taps": "aggregate_topology_unverified",
        "shared aggregate active subdevice list could not be read as a pair": "aggregate_members_unverified",
        "shared aggregate active devices do not match the frozen routes": "aggregate_members_mismatch",
        "shared aggregate cannot prove separate physical input and output directions": "aggregate_directions_unverified",
        "actual audio unit output does not match the Mac mini speaker": "active_output_mismatch",
        "Apple voice processing is enabled in the device audio graph": "platform_voice_processing_enabled",
        "actual hardware format is unavailable": "hardware_format_unavailable",
        "system default audio route notification": "route_change_detected",
        "system default audio routes changed": "route_change_detected",
        "active device route, mode or native APM configuration did not qualify": "active_route_or_apm_unqualified",
        "device ADM policy or native APM configuration did not qualify before start": "idle_apm_unqualified",
        "native ADM start failed": "native_start_failed",
        "resident render-pre did not finish before quiet phase": "render_pre_incomplete",
        "did not collect a full 15 seconds of capture-post": "capture_post_incomplete",
        "missing SDK input mixer for before-APM capture": "capture_before_source_missing",
        "could not install passive ADM input mixer tap": "capture_before_tap_install_failed",
        "could not remove passive ADM input mixer tap": "capture_before_tap_remove_failed",
        "invalid ADM input mixer PCM or timestamp": "capture_before_format_or_time_invalid",
        "ADM input mixer PCM is discontinuous": "capture_before_discontinuous",
        "ADM input mixer PCM is nonfinite": "capture_before_nonfinite",
        "did not collect a full 15 seconds of ADM input mixer PCM": "capture_before_incomplete",
        "missing render-pre, capture-post or time-qualified same-graph playback witness":
            "digital_path_witness_missing",
        "resident asset SHA-256 mismatch": "resident_digest_mismatch",
        "capture path is unavailable for exclusive creation": "capture_output_unavailable",
        "capture write failed": "capture_write_failed",
        "same-image observation attachment failed": "observation_attachment_failed",
        "observation drain or record capacity failed": "observation_drain_or_capacity_failed",
        "observation export failed": "observation_export_failed",
        "playout observation attachment failed": "playout_observation_attachment_failed",
        "playout observation drain failed": "playout_observation_drain_failed",
        "playout observation incomplete": "playout_observation_incomplete",
        "playout observation export failed": "playout_observation_export_failed"
    ]

    private let probeDir: URL
    private let mode: Mode
    private var consumedAuthorization = false
    private var operationInProgress = false
    private var terminating = false
    private var child: Process?
    private var operationFinished: [CheckedContinuation<Void, Never>] = []

    var isSimulation: Bool { mode == .simulation }
    var recordsNativeObservation: Bool {
        !isSimulation && FileManager.default.isReadableFile(
            atPath: probeDir.appendingPathComponent("observation-build.txt").path)
    }
    var recordsPlayoutObservation: Bool {
        recordsNativeObservation && FileManager.default.isReadableFile(
            atPath: probeDir.appendingPathComponent("playout-observation-build.txt").path)
    }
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

    func requestMicrophoneAuthorization() async -> String {
        guard !terminating, !operationInProgress, !Task.isCancelled else { return "unknown" }
        if isSimulation { return "simulated" }
        operationInProgress = true
        defer { finishOperation() }
        guard let result = try? await execute(["--ui-request-mic"], control: .microphone),
              !terminating, !Task.isCancelled, result.sentControl, result.output.complete,
              let exit = result.exit, !exit.signalled, (0...1).contains(exit.status) else {
            return "unknown"
        }
        return result.output.facts["preflight_mic"] ?? "unknown"
    }

    func run(
        _ bookmark: Data, retainWAV: Bool, onCue: @escaping @MainActor (String) -> Void
    ) async throws -> Result {
        guard canStart, retainWAV else { throw LabError.unavailable }
        try Task.checkCancellation()
        operationInProgress = true
        defer { finishOperation() }
        let runID = UUID().uuidString

        if isSimulation {
            for phase in Self.phases {
                try await Task.sleep(for: .milliseconds(60))
                guard !terminating else { throw CancellationError() }
                onCue(phase)
            }
            let signal = makeSyntheticWAV()
            let evidence = Evidence(
                runID: runID, status: .simulated, residentSHA256: "SIMULATED",
                wavSHA256: Self.sha256(signal), beforeWAVSHA256: Self.sha256(signal),
                helperSHA256: nil, frameworkSHA256: nil,
                echoedRunIDVerified: false, phaseSequence: Self.phases, stopVerified: false,
                childExitStatus: nil, childSignal: nil, facts: [:], failures: [],
                redactedOutputLines: 0
            )
            return Result(wav: signal, beforeWAV: signal, observation: nil, playoutObservation: nil,
                          residentSHA256: "SIMULATED", evidence: evidence)
        }

        let folder = try makePrivateFolder()
        defer { removePrivateFolder(folder) }
        let staged = folder.appendingPathComponent("resident.wav")
        let digest = try stage(bookmark, to: staged)
        guard digest == Self.residentDigest else { throw LabError.resident }

        let prepared = try prepareChild()
        let identity = try await identity(of: prepared)
        let capture = folder.appendingPathComponent("capture.wav")
        try Task.checkCancellation()
        guard !terminating else { throw CancellationError() }
        consumedAuthorization = true
        let result = try await execute([
            "--device-ui", "--authorize-device", "--standard-mic-mode", staged.path, capture.path, runID
        ], control: .device, prepared: prepared, onCue: onCue)
        var evidence = summarize(runID: runID, residentSHA256: digest, identity: identity, result: result)
        return try await finishTrial(&evidence, result: result, prepared: prepared, identity: identity, capture: capture)
    }

    private func summarize(
        runID: String, residentSHA256: String, identity: BinaryIdentity, result: ChildResult
    ) -> Evidence {
        let exit = result.exit
        var failures = result.errors.failures
        if !result.sentControl { failures.append("control_not_delivered") }
        if exit?.normal != true { failures.append("child_not_successful") }
        if result.output.runID != runID { failures.append("run_id_unverified") }
        if !result.output.stopped { failures.append("stop_unverified") }
        if !result.output.complete || !result.errors.complete { failures.append("transcript_incomplete") }
        if !result.output.recorded { failures.append("child_completion_missing") }
        let nativeEvidenceComplete: Bool
        if case .integer(1) = result.output.measurements["fact_evidence_complete"] {
            nativeEvidenceComplete = true
        } else {
            nativeEvidenceComplete = false
        }
        if !nativeEvidenceComplete { failures.append("device_evidence_incomplete") }
        if result.output.phases != Self.phases { failures.append("phase_sequence_incomplete") }
        return Evidence(
            runID: runID, status: .failed, residentSHA256: residentSHA256, wavSHA256: nil,
            helperSHA256: identity.helper, frameworkSHA256: identity.framework,
            echoedRunIDVerified: result.output.runID == runID, phaseSequence: result.output.phases,
            stopVerified: result.output.stopped, childExitStatus: exit?.signalled == false ? exit?.status : nil,
            childSignal: exit?.signalled == true ? exit?.status : nil, facts: result.output.measurements,
            failures: failures, redactedOutputLines: result.output.redactedLines + result.errors.redactedLines
        )
    }

    private func finishTrial(
        _ evidence: inout Evidence, result: ChildResult, prepared: PreparedChild,
        identity: BinaryIdentity, capture: URL
    ) async throws -> Result {
        if terminating || Task.isCancelled || result.exit?.status == 130 {
            evidence.status = .cancelled
            throw TrialFailure(evidence: evidence)
        }
        guard evidence.failures.isEmpty else { throw TrialFailure(evidence: evidence) }
        let finalIdentity = try? await self.identity(of: prepared)
        if terminating || Task.isCancelled {
            evidence.status = .cancelled
            throw TrialFailure(evidence: evidence)
        }
        guard finalIdentity == identity else {
            evidence.failures.append("binary_identity_changed")
            throw TrialFailure(evidence: evidence)
        }

        guard let wav = try? Self.readRegularFile(capture, limit: 15 * 48_000 * 2 + 44),
              Self.isCompleteWAV(wav) else {
            evidence.failures.append("capture_wav_invalid")
            throw TrialFailure(evidence: evidence)
        }
        guard let before = try? Self.readRegularFile(capture.appendingPathExtension("pre.wav"),
                                                     limit: 15 * 48_000 * 2 + 44),
              case .label("adm_input_mixer_pre_apm")? = evidence.facts["fact_capture_before_source"],
              case .integer(let beforeRate)? = evidence.facts["capture_before_rate"],
              (8_000...48_000).contains(beforeRate),
              case .integer(let beforeFrames)? = evidence.facts["capture_before_frames"],
              beforeFrames == 15 * beforeRate, Self.isCompleteWAV(before, atRate: Int(beforeRate)) else {
            evidence.failures.append("capture_before_wav_invalid")
            throw TrialFailure(evidence: evidence)
        }
        let observation: Data?
        if recordsNativeObservation {
            let trace = capture.appendingPathExtension("observation.bin")
            guard let bytes = try? Self.readRegularFile(trace, limit: 16 + 1_984 * (90_000 + 8_000)),
                  Self.isCompleteObservation(bytes) else {
                evidence.failures.append("observation_invalid")
                throw TrialFailure(evidence: evidence)
            }
            observation = bytes
            evidence.observationSHA256 = Self.sha256(bytes)
        } else {
            observation = nil
        }
        let playoutObservation: Data?
        if recordsPlayoutObservation {
            let sidecar = capture.appendingPathExtension("playout.bin")
            let limit = 80 + 3 * (16_384 * 96 + 6 * 1_048_576)
            guard let bytes = try? Self.readRegularFile(sidecar, limit: limit),
                  Self.isCompletePlayoutObservation(bytes, runID: evidence.runID) else {
                evidence.failures.append("playout_observation_invalid")
                throw TrialFailure(evidence: evidence)
            }
            playoutObservation = bytes
            evidence.playoutObservationSHA256 = Self.sha256(bytes)
        } else {
            playoutObservation = nil
        }
        evidence.status = .completed
        evidence.wavSHA256 = Self.sha256(wav)
        evidence.beforeWAVSHA256 = Self.sha256(before)
        return Result(wav: wav, beforeWAV: before, observation: observation,
                      playoutObservation: playoutObservation, residentSHA256: evidence.residentSHA256, evidence: evidence)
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
        _ arguments: [String], control: ChildControl? = nil,
        prepared: PreparedChild? = nil, onCue: (@MainActor (String) -> Void)? = nil
    ) async throws -> ChildResult {
        let prepared = try prepared ?? prepareChild()
        guard !terminating else { throw CancellationError() }
        try Task.checkCancellation()

        let stdout = Pipe()
        let stderr = Pipe()
        let input = control != nil ? Pipe() : nil
        if let writer = input?.fileHandleForWriting,
           fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) < 0 {
            throw LabError.child
        }
        let process = Process()
        process.executableURL = prepared.helper
        process.currentDirectoryURL = probeDir
        process.arguments = [prepared.library.path] + arguments
        process.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("DYLD_") }
        process.standardOutput = stdout
        process.standardInput = input.map { $0 as Any } ?? FileHandle.nullDevice
        process.standardError = stderr

        let exit = AsyncStream<ChildExit>.makeStream(bufferingPolicy: .bufferingNewest(1))
        process.terminationHandler = { process in
            exit.continuation.yield(ChildExit(
                status: process.terminationStatus, signalled: process.terminationReason == .uncaughtSignal
            ))
            exit.continuation.finish()
        }
        do { try process.run() } catch { throw LabError.child }
        child = process
        defer { child = nil }
        try? stdout.fileHandleForWriting.close()
        try? stderr.fileHandleForWriting.close()
        try? input?.fileHandleForReading.close()

        let outReader = stdout.fileHandleForReading
        let errReader = stderr.fileHandleForReading
        let outputCollector = Task.detached { await Self.readChildOutput(outReader, onCue: onCue) }
        let errorCollector = Task.detached { await Self.readChildOutput(errReader, isError: true) }

        return await withTaskCancellationHandler {
            let sent = Self.sendControl(control, input: input, process: process)
            // A cancelled caller still needs the native termination witness and EOF from both pipes.
            let termination = Task.detached {
                var iterator = exit.stream.makeAsyncIterator()
                return await iterator.next()
            }
            return await ChildResult(
                exit: termination.value, output: outputCollector.value, errors: errorCollector.value,
                sentControl: sent
            )
        } onCancel: {
            if process.isRunning { process.interrupt() }
        }
    }

    private static func sendControl(_ control: ChildControl?, input: Pipe?, process: Process) -> Bool {
        guard let control, let writer = input?.fileHandleForWriting else { return true }
        defer { try? writer.close() }
        guard !Task.isCancelled else { return false }
        do {
            try writer.write(contentsOf: Data(control.token.utf8))
            return true
        } catch {
            if process.isRunning { process.interrupt() }
            return false
        }
    }

    private func prepareChild() throws -> PreparedChild {
        let helper = probeDir.appendingPathComponent("probe")
        let library = probeDir.appendingPathComponent("LiveKitWebRTC.framework/LiveKitWebRTC")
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
        return PreparedChild(helper: helper, library: library)
    }

    private func identity(of prepared: PreparedChild) async throws -> BinaryIdentity {
        do {
            return try await Task.detached {
                try BinaryIdentity(
                    helper: Self.hashBinary(prepared.helper),
                    framework: Self.hashBinary(prepared.library.resolvingSymlinksInPath())
                )
            }.value
        } catch {
            throw LabError.child
        }
    }

    private nonisolated static func hashBinary(_ url: URL) throws -> String {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw LabError.child }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size > 0, info.st_size <= 128 * 1_024 * 1_024 else { throw LabError.child }
        var hash = SHA256()
        var total = 0
        while let block = try file.read(upToCount: min(1_024 * 1_024, Int(info.st_size) + 1 - total)),
              !block.isEmpty {
            total += block.count
            guard total <= info.st_size else { throw LabError.child }
            hash.update(data: block)
        }
        guard total == info.st_size else { throw LabError.child }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func readChildOutput(
        _ handle: FileHandle, isError: Bool = false, onCue: (@MainActor (String) -> Void)? = nil
    ) async -> ChildOutput {
        defer { try? handle.close() }
        var result = ChildOutput()
        var chunk = [UInt8](repeating: 0, count: 4_096)
        var line = [UInt8]()
        var budget = 128 * 1_024
        var truncated = false
        while true {
            // A cue must be delivered while the writer still holds the pipe open.
            let count = chunk.withUnsafeMutableBytes { bytes in
                Darwin.read(handle.fileDescriptor, bytes.baseAddress, bytes.count)
            }
            if count == 0 { break }
            if count < 0 {
                if errno == EINTR { continue }
                result.complete = false
                break
            }
            for byte in chunk[..<count] {
                if budget == 0 { truncated = true }
                if budget > 0 { budget -= 1 }
                if byte != 10 {
                    if truncated || line.count == 2_048 { truncated = true } else { line.append(byte) }
                    continue
                }
                if truncated {
                    result.complete = false
                    result.redactedLines += 1
                } else if let text = String(bytes: line, encoding: .utf8) {
                    if isError {
                        if !recordFailure(text, in: &result) { result.redactedLines += 1 }
                    } else {
                        let parsed = recordLine(text, in: &result)
                        if !parsed.accepted { result.redactedLines += 1 }
                        if let phase = parsed.phase, let onCue { await onCue(phase) }
                    }
                } else {
                    result.redactedLines += 1
                }
                line.removeAll(keepingCapacity: true)
                truncated = false
            }
        }
        if !line.isEmpty || truncated {
            result.complete = false
            result.redactedLines += 1
        }
        return result
    }

    private nonisolated static func recordLine(
        _ line: String, in output: inout ChildOutput
    ) -> (accepted: Bool, phase: String?) {
        if line == "device_result=completed" {
            output.recorded = true
            return (true, nil)
        }
        guard let equals = line.firstIndex(of: "=") else { return (false, nil) }
        let key = String(line[..<equals])
        let value = String(line[line.index(after: equals)...])
        switch key {
        case "phase":
            guard phases.contains(value), output.phases.count < phases.count else {
                output.complete = false
                return (false, nil)
            }
            output.phases.append(value)
            return (true, value)
        case "run_id":
            guard UUID(uuidString: value) != nil, output.runID == nil else {
                output.complete = false
                return (false, nil)
            }
            output.runID = value
            return (true, nil)
        default:
            if preflightValues[key]?.contains(value) == true {
                if let previous = output.facts[key], previous != value { output.complete = false }
                output.facts[key] = value
                return (true, nil)
            }
            return (recordMeasurements(line, key: key, value: value, in: &output), nil)
        }
    }

    private nonisolated static func recordMeasurements(
        _ line: String, key: String, value: String, in output: inout ChildOutput
    ) -> Bool {
        if labelMeasurements[key]?.contains(value) == true {
            output.measurements[key] = .label(value)
            return true
        }
        if booleanMeasurements.contains(key), value == "0" || value == "1" {
            output.measurements[key] = .integer(value == "0" ? 0 : 1)
            return true
        }
        if integerMeasurements.contains(key), let value = UInt64(value) {
            output.measurements[key] = .integer(value)
            return true
        }
        if signedMeasurements.contains(key), let value = Int64(value) {
            output.measurements[key] = .signed(value)
            return true
        }
        guard let keys = groupedMeasurements[key] else { return false }
        let tokens = line.split(separator: " ")
        guard tokens.count == keys.count else { return false }
        var values: [String: UInt64] = [:]
        for (token, expected) in zip(tokens, keys) {
            let fields = token.split(separator: "=", maxSplits: 1)
            guard fields.count == 2, fields[0] == expected,
                  let amount = UInt64(fields[1]) else { return false }
            values[expected] = amount
        }
        for (key, amount) in values { output.measurements[key] = .integer(amount) }
        if key == "adm_stop_release" {
            output.stopped = values["adm_stop_release"] == 1 && values["admitted_probe_callbacks_drained"] == 1
        }
        return true
    }

    private nonisolated static func recordFailure(_ line: String, in output: inout ChildOutput) -> Bool {
        guard line.hasPrefix("FAIL "), let code = nativeFailures[String(line.dropFirst(5))] else { return false }
        if !output.failures.contains(code) { output.failures.append(code) }
        return true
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

    private nonisolated static func isCompleteObservation(_ bytes: Data) -> Bool {
        guard bytes.count >= 16 else { return false }
        let header = (0..<4).map { index in
            bytes[(4 * index)..<(4 * index + 4)].enumerated().reduce(0) {
                $0 | (Int($1.element) << (8 * $1.offset))
            }
        }
        return header[0] == 1 && header[1] == 1_984 && (1...90_000).contains(header[2]) &&
            (1...8_000).contains(header[3]) && bytes.count == 16 + header[1] * (header[2] + header[3])
    }

    nonisolated static func isCompletePlayoutObservation(_ bytes: Data, runID: String) -> Bool {
        let start = bytes.startIndex
        guard bytes.count >= 80, bytes[(start + 20)..<(start + 56)].elementsEqual(runID.utf8) else { return false }
        func word(_ offset: Int) -> Int {
            let index = start + offset
            return bytes[index..<index + 4].enumerated().reduce(0) { $0 | (Int($1.element) << (8 * $1.offset)) }
        }
        guard word(0) == 0x4c504641, word(4) == 1, word(8) == 96, word(12) > 0, word(16) > 0 else {
            return false
        }
        var expected = 80
        for lane in 0..<3 {
            let count = word(56 + 8 * lane)
            let pcmBytes = word(60 + 8 * lane)
            guard (1...16_384).contains(count), (1...(6 * 1_048_576)).contains(pcmBytes) else { return false }
            expected += count * 96 + pcmBytes
        }
        return bytes.count == expected
    }

    private nonisolated static func isCompleteWAV(_ wav: Data, atRate expectedRate: Int? = nil) -> Bool {
        guard wav.count > 44, wav.prefix(4) == Data("RIFF".utf8),
              wav[8..<16] == Data("WAVEfmt ".utf8),
              wav[36..<40] == Data("data".utf8) else { return false }
        func littleEndian(_ range: Range<Int>) -> Int {
            wav[range].enumerated().reduce(0) { $0 | (Int($1.element) << (8 * $1.offset)) }
        }
        let sampleRate = littleEndian(24..<28)
        let sampleBytes = sampleRate * 15 * 2
        return (expectedRate == nil || expectedRate == sampleRate) &&
            (8_000...48_000).contains(sampleRate) && littleEndian(16..<20) == 16 &&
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
