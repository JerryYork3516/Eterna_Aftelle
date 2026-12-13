#if DEBUG
import Foundation

struct Qwen38AppleVPWireProfile {
    static let modelID = "qwen3.8-omni-flash-realtime"

    enum Region: String {
        case beijing = "cn-beijing"
        case singapore = "ap-southeast-1"
    }

    enum Rejection: Error, Equatable {
        case invalidWorkspace
        case unverifiedResidentClone
        case sessionNotAcknowledged
        case voiceOrFormatMismatch
        case modelVADAuthorityUnverified
    }

    /// Metadata from a verified enrollment lookup and the resident's voice binding.
    struct Enrollment {
        let voiceID: String
        let targetModel: String
        let region: Region
        let workspaceID: String
    }

    private struct VAD: Codable, Equatable {
        let type: String
        let threshold: Double
        let silenceDurationMs: Int
        let createResponse: Bool
        let interruptResponse: Bool
    }

    private struct Session: Encodable {
        let voice: String
        let modalities: [String]
        let inputAudioFormat: String
        let outputAudioFormat: String
        let turnDetection: VAD
    }

    private struct Event: Encodable {
        let type: String
        let session: Session
    }

    private struct Acknowledgement: Decodable {
        struct Session: Decodable {
            let voice: String?
            let modalities: [String]?
            let inputAudioFormat: String?
            let outputAudioFormat: String?
            let turnDetection: TurnDetection?
        }

        struct TurnDetection: Decodable {
            let type: String?
            let threshold: Double?
            let silenceDurationMs: Int?
            let createResponse: Bool?
            let interruptResponse: Bool?
        }

        let type: String
        let session: Session
    }

    let endpoint: URL
    private let voiceID: String

    // Authority flags are a compatibility probe carried over from 3.5.
    // The public 3.8 contract does not promise to apply or echo them.
    private let vad = VAD(
        type: "semantic_vad_ec", threshold: 0.2, silenceDurationMs: 800,
        createResponse: false, interruptResponse: false
    )

    init(region: Region, workspaceID: String, enrollment: Enrollment?) throws {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = "\(workspaceID).\(region.rawValue).maas.aliyuncs.com"
        components.path = "/api-ws/v1/realtime"
        components.queryItems = [URLQueryItem(name: "model", value: Self.modelID)]
        guard workspaceID.range(of: "\\A[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\\z",
                                options: .regularExpression) != nil,
              let endpoint = components.url else {
            throw Rejection.invalidWorkspace
        }
        guard let enrollment,
              enrollment.targetModel == Self.modelID,
              enrollment.region == region,
              enrollment.workspaceID == workspaceID,
              !enrollment.voiceID.isEmpty,
              enrollment.voiceID == enrollment.voiceID.trimmingCharacters(in: .whitespacesAndNewlines) else {
            throw Rejection.unverifiedResidentClone
        }
        self.endpoint = endpoint
        voiceID = enrollment.voiceID
    }

    func sessionUpdate() throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(Event(type: "session.update", session: Session(
            voice: voiceID, modalities: ["text", "audio"],
            inputAudioFormat: "pcm", outputAudioFormat: "pcm", turnDetection: vad
        )))
    }

    /// A matching echo is a prerequisite. Event behavior still needs a live check.
    func validateSessionUpdated(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let acknowledgement = try? decoder.decode(Acknowledgement.self, from: data),
              acknowledgement.type == "session.updated" else {
            throw Rejection.sessionNotAcknowledged
        }
        let session = acknowledgement.session
        guard session.voice == voiceID,
              session.modalities.map(Set.init) == ["text", "audio"],
              session.inputAudioFormat == "pcm", session.outputAudioFormat == "pcm" else {
            throw Rejection.voiceOrFormatMismatch
        }
        guard let policy = session.turnDetection,
              policy.type == vad.type, policy.threshold == vad.threshold,
              policy.silenceDurationMs == vad.silenceDurationMs,
              policy.createResponse == false, policy.interruptResponse == false else {
            throw Rejection.modelVADAuthorityUnverified
        }
    }
}
#endif
