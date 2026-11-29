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
        print("livekit_ui_simulated_cues_consent_stop_and_retention=PASS device_io_attempted=0")
    }
}
