import Foundation

@main
struct LiveKitLabTests {
    @MainActor
    static func main() async throws {
        let arguments = ["lab", "--livekit-aec3-lab", "/unused"]
        precondition(NativeVoiceLiveKitLab.parse(arguments + ["--simulate", "--authorize-one-device-run"]) == nil)
        let standby = NativeVoiceLiveKitLab.parse(arguments)!
        precondition(!standby.canStart)
        precondition(NativeVoiceLiveKitLab.parse(arguments + ["--authorize-one-device-run"])?.canStart == true)

        let simulated = NativeVoiceLiveKitLab.parse(arguments + ["--simulate"])!
        precondition(simulated.isSimulation && simulated.canStart)
        let simulatedPermission = await simulated.requestMicrophoneAuthorization()
        precondition(simulatedPermission == "simulated" && simulated.canStart)
        do {
            _ = try await simulated.run(Data(), retainWAV: false) { _ in
                preconditionFailure("an unconfirmed recording emitted a cue")
            }
            preconditionFailure("retain confirmation was bypassed")
        } catch {}

        var cues = [String]()
        let result = try await simulated.run(Data(), retainWAV: true) { cues.append($0) }
        precondition(cues == ["solo", "overlap", "recovery", "quiet", "stopping"])
        precondition(result.residentSHA256 == "SIMULATED")
        precondition(result.wav.count == 44 + 15 * 24_000 * 2)
        precondition(result.beforeWAV.count == result.wav.count)
        precondition(result.observation == nil && result.evidence.observationSHA256 == nil)
        precondition(result.playoutObservation == nil && result.evidence.playoutObservationSHA256 == nil)
        precondition(result.evidence.status == .simulated)
        precondition(UUID(uuidString: result.evidence.runID) != nil)
        precondition(result.evidence.wavSHA256?.count == 64)
        precondition(result.evidence.beforeWAVSHA256?.count == 64)
        precondition(result.evidence.helperSHA256 == nil && result.evidence.frameworkSHA256 == nil)
        let encoded = try JSONEncoder().encode(result.evidence)
        let record = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        precondition(record?["schemaVersion"] as? Int == 1)
        precondition(record?["runID"] as? String == result.evidence.runID)
        precondition(record?["beforeWAVSHA256"] as? String == result.evidence.beforeWAVSHA256)

        let run = Task {
            try await simulated.run(Data(), retainWAV: true) { _ in }
        }
        await Task.yield()
        run.cancel()
        do {
            _ = try await run.value
            preconditionFailure("cancelled run exposed a recording")
        } catch is CancellationError {}
        precondition(simulated.canStart)
        await simulated.stopForTermination()
        precondition(!simulated.canStart)
        if CommandLine.arguments.count == 2 {
            let trace = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
            let runID = "19C93D77-B459-4AC5-8003-FDE6EF438615"
            precondition(NativeVoiceLiveKitLab.isCompletePlayoutObservation(trace, runID: runID))
            precondition(!NativeVoiceLiveKitLab.isCompletePlayoutObservation(trace, runID: result.evidence.runID))
            precondition(!NativeVoiceLiveKitLab.isCompletePlayoutObservation(Data(trace.dropLast()), runID: runID))
            var missingLane = trace
            missingLane.replaceSubrange(56..<60, with: [0, 0, 0, 0])
            precondition(!NativeVoiceLiveKitLab.isCompletePlayoutObservation(missingLane, runID: runID))
            print("playout_archive_run_identity_and_bounds=PASS")
        }
        print("livekit_ui_simulated_cues_consent_stop_and_retention=PASS device_io_attempted=0")
    }
}
