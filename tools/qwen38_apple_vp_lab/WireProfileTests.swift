#if DEBUG
import Foundation

@main
enum WireProfileTests {
    typealias Profile = Qwen38AppleVPWireProfile

    private static func rejects(_ expected: Profile.Rejection, _ operation: () throws -> Void) {
        do {
            try operation()
            fatalError("Expected rejection: \(expected)")
        } catch {
            precondition(error as? Profile.Rejection == expected, "Unexpected rejection: \(error)")
        }
    }

    private static func enrollment(
        voiceID: String = "fixture-clone", target: String = Profile.modelID,
        region: Profile.Region = .beijing, workspace: String = "fixture-workspace"
    ) -> Profile.Enrollment {
        .init(voiceID: voiceID, targetModel: target, region: region, workspaceID: workspace)
    }

    static func main() throws {
        let profile = try Profile(region: .beijing, workspaceID: "fixture-workspace", enrollment: enrollment())
        precondition(profile.endpoint.absoluteString ==
            "wss://fixture-workspace.cn-beijing.maas.aliyuncs.com/api-ws/v1/realtime?model=qwen3.8-omni-flash-realtime")
        let singapore = try Profile(
            region: .singapore, workspaceID: "fixture-workspace", enrollment: enrollment(region: .singapore)
        )
        precondition(singapore.endpoint.host == "fixture-workspace.ap-southeast-1.maas.aliyuncs.com")

        rejects(.invalidWorkspace) {
            _ = try Profile(region: .beijing, workspaceID: "fixture.evil", enrollment: enrollment())
        }
        for invalid in [nil, enrollment(voiceID: " "), enrollment(target: "qwen3.5-omni-flash-realtime"),
                        enrollment(region: .singapore), enrollment(workspace: "other-workspace")] {
            rejects(.unverifiedResidentClone) {
                _ = try Profile(region: .beijing, workspaceID: "fixture-workspace", enrollment: invalid)
            }
        }

        let update = try profile.sessionUpdate()
        let request = try JSONSerialization.jsonObject(with: update) as! [String: Any]
        let session = request["session"] as! [String: Any]
        let vad = session["turn_detection"] as! [String: Any]
        precondition(request["type"] as? String == "session.update")
        precondition(session["voice"] as? String == "fixture-clone")
        precondition(session["modalities"] as? [String] == ["text", "audio"])
        precondition(session["input_audio_format"] as? String == "pcm")
        precondition(session["output_audio_format"] as? String == "pcm")
        precondition(vad["type"] as? String == "semantic_vad_ec")
        precondition(vad["threshold"] as? Double == 0.2)
        precondition(vad["silence_duration_ms"] as? Int == 800)
        precondition(vad["create_response"] as? Bool == false)
        precondition(vad["interrupt_response"] as? Bool == false)

        func acknowledge(_ session: [String: Any], type: String = "session.updated") throws {
            try profile.validateSessionUpdated(JSONSerialization.data(withJSONObject: [
                "type": type, "session": session
            ]))
        }

        try acknowledge(session)
        rejects(.sessionNotAcknowledged) { try acknowledge(session, type: "session.created") }
        rejects(.sessionNotAcknowledged) {
            try profile.validateSessionUpdated(Data(#"{"type":"error","error":{"code":"invalid_value"}}"#.utf8))
        }
        for (field, value) in ["voice": "unexpected-voice", "output_audio_format": "wav"] {
            var changed = session
            changed[field] = value
            rejects(.voiceOrFormatMismatch) { try acknowledge(changed) }
        }

        let vadChanges: [(String, Any?)] = [
            ("type", "semantic_vad"), ("threshold", 0.5), ("silence_duration_ms", 600),
            ("create_response", nil), ("create_response", true),
            ("interrupt_response", nil), ("interrupt_response", true)
        ]
        for (field, value) in vadChanges {
            var changedVAD = vad
            changedVAD[field] = value
            var changed = session
            changed["turn_detection"] = changedVAD
            rejects(.modelVADAuthorityUnverified) { try acknowledge(changed) }
        }
        var missingVAD = session
        missingVAD.removeValue(forKey: "turn_detection")
        rejects(.modelVADAuthorityUnverified) { try acknowledge(missingVAD) }

        print("Qwen3.8 offline WSS, enrollment and session acknowledgement checks passed.")
    }
}
#endif
