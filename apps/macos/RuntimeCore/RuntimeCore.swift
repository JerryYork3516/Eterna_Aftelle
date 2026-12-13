import Foundation

public struct RuntimeStepRequest {
    public var residentID: String
    public var inputText: String

    public init(residentID: String, inputText: String) {
        self.residentID = residentID
        self.inputText = inputText
    }
}

public struct RuntimeLoadRequest {
    public var drData: Data

    public init(drData: Data) {
        self.drData = drData
    }
}

public enum RuntimeInterruptReason: String {
    case cancelled
    case interrupted
}

public struct RuntimeCancellationRequest {
    public var reason: RuntimeInterruptReason

    public init(reason: RuntimeInterruptReason) {
        self.reason = reason
    }
}

public struct RuntimeCancellationState {
    public var isCancelled: Bool
    public var reason: RuntimeInterruptReason?

    public init(isCancelled: Bool = false, reason: RuntimeInterruptReason? = nil) {
        self.isCancelled = isCancelled
        self.reason = reason
    }

    public static let none = RuntimeCancellationState()
}

enum SpeechRouteTurnError: Error, Equatable {
    case invalidASREvent
    case emptyTranscript
    case finalAlreadySubmitted
    case staleGeneration
    case runtime(ProviderRequestError)
}

struct SpeechRouteTurnResult: Equatable {
    let generation: UInt64
    let reply: RuntimeResidentReply

    var canonicalResponseText: String { reply.replyText }
}

public struct AvatarState {
    public var residentID: String
    public var displayName: String
    public var mode: String
    public var presence: String
    public var moodHint: String
    public var activityHint: String
    public var particleHint: String
    public var updatedAt: Date

    public init(
        residentID: String,
        displayName: String,
        mode: String,
        presence: String,
        moodHint: String,
        activityHint: String,
        particleHint: String,
        updatedAt: Date = Date()
    ) {
        self.residentID = residentID
        self.displayName = displayName
        self.mode = mode
        self.presence = presence
        self.moodHint = moodHint
        self.activityHint = activityHint
        self.particleHint = particleHint
        self.updatedAt = updatedAt
    }
}

public struct RuntimeResidentState {
    public var residentID: String
    public var sessionID: String
    public var lifecycleStatus: String
    public var presence: String
    public var lastActivitySummary: String
    public var lastUpdatedAt: Date
    public var avatarMode: String?

    public init(
        residentID: String,
        sessionID: String,
        lifecycleStatus: String,
        presence: String,
        lastActivitySummary: String,
        lastUpdatedAt: Date = Date(),
        avatarMode: String? = nil
    ) {
        self.residentID = residentID
        self.sessionID = sessionID
        self.lifecycleStatus = lifecycleStatus
        self.presence = presence
        self.lastActivitySummary = lastActivitySummary
        self.lastUpdatedAt = lastUpdatedAt
        self.avatarMode = avatarMode
    }
}

public struct RuntimeStepResponse {
    public var outputText: String
    public var visualState: VisualState
    public var avatarState: AvatarState
    public var residentState: RuntimeResidentState
    public var cancellationState: RuntimeCancellationState
    public var traceEvents: [TraceEvent]
    public var diagnostics: RuntimeDiagnostics

    public init(
        outputText: String,
        visualState: VisualState,
        avatarState: AvatarState,
        residentState: RuntimeResidentState,
        cancellationState: RuntimeCancellationState = .none,
        traceEvents: [TraceEvent],
        diagnostics: RuntimeDiagnostics
    ) {
        self.outputText = outputText
        self.visualState = visualState
        self.avatarState = avatarState
        self.residentState = residentState
        self.cancellationState = cancellationState
        self.traceEvents = traceEvents
        self.diagnostics = diagnostics
    }
}

public struct RuntimeDiagnostics {
    public var runtimeStepCount: Int
    public var providerMode: String
    public var providerProfileID: String?
    public var providerSecretRefPresent: Bool
    public var providerKeyRefPresent: Bool
    public var cancellationState: String

    public init(
        runtimeStepCount: Int = 0,
        providerMode: String = "mock",
        providerProfileID: String? = nil,
        providerSecretRefPresent: Bool = false,
        providerKeyRefPresent: Bool = false,
        cancellationState: String = "none"
    ) {
        self.runtimeStepCount = runtimeStepCount
        self.providerMode = providerMode
        self.providerProfileID = providerProfileID
        self.providerSecretRefPresent = providerSecretRefPresent
        self.providerKeyRefPresent = providerKeyRefPresent
        self.cancellationState = cancellationState
    }
}

public enum RuntimeStepEventType: String {
    case runtimeStep = "runtime.step"
    case providerMock = "provider.mock"
    case visualStateChanged = "visual_state.changed"
}

public struct TraceEvent {
    public var type: RuntimeStepEventType
    public var message: String

    public init(type: RuntimeStepEventType, message: String) {
        self.type = type
        self.message = message
    }
}

public enum VisualStateMode: String {
    case idle
    case thinking
    case speaking
}

public struct VisualState {
    public var mode: VisualStateMode

    public init(mode: VisualStateMode) {
        self.mode = mode
    }
}

public struct RuntimeSessionID: Equatable {
    public var rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static func make() -> RuntimeSessionID {
        RuntimeSessionID(rawValue: UUID().uuidString)
    }
}

public struct RuntimeSessionContext: Equatable {
    public var residentID: String
    public var sessionID: RuntimeSessionID

    public init(residentID: String, sessionID: RuntimeSessionID) {
        self.residentID = residentID
        self.sessionID = sessionID
    }
}

struct RuntimeResidentIdentityProjection: Equatable {
    let residentID: String
    let displayName: String
    let primaryLanguage: String
    let citySymbol: String?
    let personalitySummary: String?
    let domainFocus: [String]
    let residentDescription: String?
    let residentDisclosure: String?

    init(loadedDR: LoadedDR) {
        residentID = loadedDR.residentID
        displayName = loadedDR.displayName
        primaryLanguage = loadedDR.primaryLanguage
        citySymbol = loadedDR.citySymbol
        personalitySummary = loadedDR.personalitySummary
        domainFocus = loadedDR.domainFocus
        residentDescription = loadedDR.residentDescription
        residentDisclosure = loadedDR.residentDisclosure
    }
}

enum RuntimeMemorySupportLevel: String, Equatable {
    case none
    case supported
    case supportedMinimalKV = "supported_minimal_kv"
    case policyOnly = "policy_only"
    case displayCacheOnly = "display_cache_only"
}

struct RuntimeMemoryPolicyProjection: Equatable {
    let source: String
    let shortTermMemory: RuntimeMemorySupportLevel
    let preferenceMemory: RuntimeMemorySupportLevel
    let eventMemory: RuntimeMemorySupportLevel
    let relationshipMemory: RuntimeMemorySupportLevel
    let interactionLog: RuntimeMemorySupportLevel

    init(loadedDR: LoadedDR) {
        source = loadedDR.memoryPolicySource
        shortTermMemory = Self.level(for: "short_term_memory", in: loadedDR)
        preferenceMemory = Self.level(for: "preference_memory", in: loadedDR)
        eventMemory = Self.level(for: "event_memory", in: loadedDR)
        relationshipMemory = Self.level(for: "relationship_memory", in: loadedDR)
        interactionLog = Self.level(for: "interaction_log", in: loadedDR)
    }

    private static func level(for capability: String, in loadedDR: LoadedDR) -> RuntimeMemorySupportLevel {
        guard let rawValue = loadedDR.memorySupportLevels[capability] else { return .none }
        return RuntimeMemorySupportLevel(rawValue: rawValue) ?? .none
    }
}

struct RuntimeFirstAppearanceProjection: Equatable {
    let interaction: FirstInteractionPolicy?
    let greeting: FirstGreetingConfig?
    let presence: FirstPresenceConfig?
    let relationship: InitialRelationshipConfig?

    init?(loadedDR: LoadedDR) {
        guard loadedDR.firstInteractionPolicy != nil
                || loadedDR.firstGreetingConfig != nil
                || loadedDR.firstPresenceConfig != nil
                || loadedDR.initialRelationshipConfig != nil else {
            return nil
        }
        interaction = loadedDR.firstInteractionPolicy
        greeting = loadedDR.firstGreetingConfig
        presence = loadedDR.firstPresenceConfig
        relationship = loadedDR.initialRelationshipConfig
    }
}

struct RuntimeFirstAppearanceResult: Equatable {
    let residentID: String
    let greetingText: String
    let particleState: String?
    let motion: String?
    let energy: String?
    let subtitleMode: String?
}

struct ResidentDialogueMessage: Equatable {
    let role: String
    let text: String
    let timestamp: Date
}

struct ResidentDialogueFewShotReference: Equatable {
    let exampleID: String
    let kind: String
}

private struct ResidentDialogueFewShotSelection {
    let example: RuntimeDialogueFewShotExample
    let kind: String
}

struct ResidentDialogueContextSummary: Equatable {
    let instructionCount: Int
    let scenarioCount: Int
    let selectedFewShotCount: Int
    let recentMessageCount: Int
    let approvedPreferenceCount: Int
    let narrativeMemoryCount: Int
    let prohibitedPatternCount: Int
    let estimatedCharacterCount: Int
}

struct RuntimeNarrativeMemoryContextItem: Equatable {
    let type: RuntimeNarrativeMemoryType
    let summary: String
    let temporalContext: String
}

struct RuntimeRelationshipDialogueContext: Equatable {
    let stageID: String
    let stageBoundary: RuntimeRelationshipStageBoundary
    let allowedEvidenceTypes: [String]

    nonisolated var instruction: String {
        """
        Current relationship stage: \(stageID).
        Stage semantics: \(stageBoundary.stageSemantics)
        Initiative boundary: \(stageBoundary.initiativeLevel)
        Familiarity boundary: \(stageBoundary.familiarityLevel)
        Address style: \(stageBoundary.addressStyle)
        Self-disclosure boundary: \(stageBoundary.selfDisclosureLevel)
        Follow-up boundary: \(stageBoundary.followUpBoundary)
        Advice boundary: \(stageBoundary.adviceBoundary)
        Stay within these boundaries. Relationship stage decisions belong to RuntimeCore.
        """
    }
}

struct ResidentDialogueContext: Equatable {
    let identity: RuntimeResidentIdentityProjection
    let locale: String
    let systemInstruction: String
    let languagePolicy: RuntimeDialogueInstruction
    let responseStyle: RuntimeDialogueInstruction
    let responseOrder: RuntimeDialogueInstruction
    let followUpPolicy: RuntimeDialogueInstruction
    let advicePolicy: RuntimeDialogueInstruction
    let silencePolicy: RuntimeDialogueInstruction
    let endingPolicy: RuntimeDialogueInstruction
    let relationshipPolicy: RuntimeDialogueInstruction
    let selfDisclosurePolicy: RuntimeDialogueInstruction
    let memoryUsagePolicy: RuntimeDialogueInstruction
    let initialRelationship: InitialRelationshipConfig?
    let relationshipProgression: RuntimeRelationshipDialogueContext?
    let memoryPolicy: RuntimeMemoryPolicyProjection
    let scenarios: [RuntimeDialogueScenario]
    let selectedFewShots: [RuntimeDialogueFewShotExample]
    let selectedFewShotReferences: [ResidentDialogueFewShotReference]
    let requestedFewShotSelectionMode: String
    let appliedFewShotSelectionMode: String
    let prohibitedPatterns: [RuntimeDialogueProhibitedPattern]
    let contextUsagePolicy: RuntimeDialogueContextUsagePolicy
    let recentMessages: [ResidentDialogueMessage]
    let approvedPreferences: [String: String]
    let narrativeMemories: [RuntimeNarrativeMemoryContextItem]
    let currentUserInput: String
    let fallbackText: String
    let summary: ResidentDialogueContextSummary
}

struct ResidentDialogueContextSource: Equatable {
    let identity: RuntimeResidentIdentityProjection
    let projection: RuntimeDialogueProjection
    let memoryPolicy: RuntimeMemoryPolicyProjection
    let initialRelationship: InitialRelationshipConfig?

    func compile(
        currentUserInput: String,
        recentMessages: [ResidentDialogueMessage],
        recentMessageLimit: Int,
        fewShotLimit: Int,
        relationshipProgression:
            RuntimeRelationshipDialogueContext? = nil,
        narrativeMemories:
            [RuntimeNarrativeMemoryContextItem] = []
    ) -> ResidentDialogueContext {
        let emotionalDialogue = projection.emotionalDialogue.flatMap { $0.enabled ? $0 : nil }
        let configuredFewShotLimit = max(
            0,
            min(
                fewShotLimit,
                projection.fewShotSelection.recommendedMaxExamplesPerRequest,
                emotionalDialogue?.fewShotSelection.base.recommendedMaxExamplesPerRequest ?? Int.max
            )
        )
        let selectedFewShotSelection = selectFewShots(
            base: eligibleFewShots(projection.fewShotExamples),
            emotional: eligibleFewShots(emotionalDialogue?.fewShotExamples ?? []),
            limit: configuredFewShotLimit
        )
        let selectedFewShots = selectedFewShotSelection.map(\.example)
        let selectedFewShotReferences = selectedFewShotSelection.map {
            ResidentDialogueFewShotReference(exampleID: $0.example.exampleID, kind: $0.kind)
        }
        let prohibitedPatterns = projection.prohibitedPatterns.filter { $0.status == "forbidden" }
            + (emotionalDialogue?.prohibitedPatterns.enumerated().map { index, reason in
                RuntimeDialogueProhibitedPattern(
                    patternID: "emotional_dialogue.prohibited.\(index)",
                    reason: reason,
                    examples: [],
                    sourceRuleRefs: [],
                    status: "forbidden"
                )
            } ?? [])
        let scenarios = projection.scenarios + (emotionalDialogue?.scenarios.map {
            RuntimeDialogueScenario(
                sceneID: $0.sceneID,
                intent: $0.intent,
                responseStrategy: $0.responseStrategy,
                followUpAllowed: $0.followUpAllowed,
                adviceAllowed: $0.adviceAllowed,
                recommendedLength: $0.recommendedLength,
                prohibitedBehaviors: $0.prohibitedBehaviors,
                linkedPolicyIDs: $0.linkedPolicyIDs,
                sourceRuleRefs: $0.authorityReferenceIDs
            )
        } ?? [])
        let systemInstruction = mergedText(
            [projection.systemInstruction] + emotionalSystemInstructions(emotionalDialogue)
        )
        let responseStyle = mergedInstruction(
            projection.responseStyle,
            additions: emotionalDialogue.map {
                [$0.policies.acknowledgementInstruction, $0.policies.listeningOrAdviceInstruction]
            } ?? []
        )
        let responseOrder = mergedInstruction(
            projection.responseOrder,
            additions: emotionalDialogue?.responseSequence.map(\.instruction) ?? []
        )
        let followUpPolicy = mergedInstruction(
            projection.followUpPolicy,
            additions: emotionalDialogue.map {
                [
                    "Emotional dialogue follow-up question limit per response: \($0.policies.maxFollowUpQuestions).",
                    "Stop emotional follow-up when the user declines: \($0.policies.stopWhenUserDeclines)."
                ]
            } ?? []
        )
        let advicePolicy = mergedInstruction(
            projection.advicePolicy,
            additions: emotionalDialogue.map {
                [
                    $0.policies.adviceStyle,
                    "Confirm that emotional advice is wanted before advising: \($0.policies.confirmAdviceNeedFirst).",
                    "Preserve the user's choice in emotional advice: \($0.policies.preserveUserChoice)."
                ]
            } ?? []
        )
        let boundedRecentMessages = Array(recentMessages.suffix(max(0, recentMessageLimit)))
        let instructionTexts = [
            systemInstruction,
            projection.languagePolicy.instruction,
            responseStyle.instruction,
            responseOrder.instruction,
            followUpPolicy.instruction,
            advicePolicy.instruction,
            projection.silencePolicy.instruction,
            projection.endingPolicy.instruction,
            projection.relationshipPolicy.instruction,
            projection.selfDisclosurePolicy.instruction,
            projection.memoryUsagePolicy.instruction,
            relationshipProgression?.instruction
        ]
        .compactMap { $0 }
        let estimatedCharacterCount = contextCharacterCount(
            instructionTexts: instructionTexts,
            selectedFewShots: selectedFewShots,
            prohibitedPatterns: prohibitedPatterns,
            scenarios: scenarios,
            recentMessages: boundedRecentMessages,
            narrativeMemories: narrativeMemories,
            currentUserInput: currentUserInput
        )

        return ResidentDialogueContext(
            identity: identity,
            locale: projection.locale,
            systemInstruction: systemInstruction,
            languagePolicy: projection.languagePolicy,
            responseStyle: responseStyle,
            responseOrder: responseOrder,
            followUpPolicy: followUpPolicy,
            advicePolicy: advicePolicy,
            silencePolicy: projection.silencePolicy,
            endingPolicy: projection.endingPolicy,
            relationshipPolicy: projection.relationshipPolicy,
            selfDisclosurePolicy: projection.selfDisclosurePolicy,
            memoryUsagePolicy: projection.memoryUsagePolicy,
            initialRelationship: initialRelationship,
            relationshipProgression: relationshipProgression,
            memoryPolicy: memoryPolicy,
            scenarios: scenarios,
            selectedFewShots: selectedFewShots,
            selectedFewShotReferences: selectedFewShotReferences,
            requestedFewShotSelectionMode: projection.fewShotSelection.selectionMode,
            appliedFewShotSelectionMode: emotionalDialogue == nil
                ? "deterministic_baseline"
                : "deterministic_balanced_baseline",
            prohibitedPatterns: prohibitedPatterns,
            contextUsagePolicy: projection.contextUsagePolicy,
            recentMessages: boundedRecentMessages,
            approvedPreferences: [:],
            narrativeMemories: narrativeMemories,
            currentUserInput: currentUserInput,
            fallbackText: projection.fallbackBehavior.text,
            summary: ResidentDialogueContextSummary(
                instructionCount: instructionTexts.count,
                scenarioCount: scenarios.count,
                selectedFewShotCount: selectedFewShots.count,
                recentMessageCount: boundedRecentMessages.count,
                approvedPreferenceCount: 0,
                narrativeMemoryCount: narrativeMemories.count,
                prohibitedPatternCount: prohibitedPatterns.count,
                estimatedCharacterCount: estimatedCharacterCount
            )
        )
    }

    private func contextCharacterCount(
        instructionTexts: [String],
        selectedFewShots: [RuntimeDialogueFewShotExample],
        prohibitedPatterns: [RuntimeDialogueProhibitedPattern],
        scenarios: [RuntimeDialogueScenario],
        recentMessages: [ResidentDialogueMessage],
        narrativeMemories: [RuntimeNarrativeMemoryContextItem],
        currentUserInput: String
    ) -> Int {
        let identityTexts = [
            identity.residentID,
            identity.displayName,
            identity.primaryLanguage,
            identity.citySymbol,
            identity.personalitySummary,
            identity.residentDescription,
            identity.residentDisclosure
        ].compactMap { $0 } + identity.domainFocus
        let scenarioTexts = scenarios.flatMap {
            [$0.sceneID, $0.intent, $0.responseStrategy, $0.recommendedLength]
                + $0.prohibitedBehaviors
        }
        let fewShotTexts = selectedFewShots.flatMap { example in
            [example.exampleID, example.label, example.sceneID]
                + example.turns.flatMap { [$0.role, $0.text] }
        }
        let prohibitedTexts = prohibitedPatterns.flatMap {
            [$0.patternID, $0.reason] + $0.examples
        }
        let relationshipTexts = [
            initialRelationship?.defaultMode,
            initialRelationship?.intimacyLevel,
            initialRelationship?.trustBuilding
        ].compactMap { $0 }
        let contextBoundaryTexts = (
            projection.contextUsagePolicy.allowedSources
                + projection.contextUsagePolicy.forbiddenSources
        ).flatMap { [$0.sourceID, $0.instruction] }
        let allTexts = identityTexts
            + instructionTexts
            + scenarioTexts
            + fewShotTexts
            + prohibitedTexts
            + relationshipTexts
            + contextBoundaryTexts
            + recentMessages.flatMap { [$0.role, $0.text] }
            + narrativeMemories.flatMap {
                [$0.type.rawValue, $0.summary, $0.temporalContext]
            }
            + [currentUserInput, projection.fallbackBehavior.text]
        return allTexts.reduce(0) { $0 + $1.count }
    }

    private func eligibleFewShots(
        _ examples: [RuntimeDialogueFewShotExample]
    ) -> [RuntimeDialogueFewShotExample] {
        examples.filter {
            $0.usage == "behavior_guidance_only"
                && $0.notFixedResponse
                && $0.notKeywordMatching
        }
    }

    private func selectFewShots(
        base: [RuntimeDialogueFewShotExample],
        emotional: [RuntimeDialogueFewShotExample],
        limit: Int
    ) -> [ResidentDialogueFewShotSelection] {
        guard limit > 0 else { return [] }
        let baseSelections = base.map { ResidentDialogueFewShotSelection(example: $0, kind: "daily") }
        let emotionalSelections = emotional.map {
            ResidentDialogueFewShotSelection(example: $0, kind: "emotional")
        }
        guard !emotionalSelections.isEmpty else { return Array(baseSelections.prefix(limit)) }
        guard !baseSelections.isEmpty else { return Array(emotionalSelections.prefix(limit)) }

        let baseCount = min(baseSelections.count, (limit + 1) / 2)
        let emotionalCount = min(emotionalSelections.count, limit / 2)
        var selected = Array(baseSelections.prefix(baseCount))
            + Array(emotionalSelections.prefix(emotionalCount))
        let remaining = Array(baseSelections.dropFirst(baseCount))
            + Array(emotionalSelections.dropFirst(emotionalCount))
        selected.append(contentsOf: remaining.prefix(max(0, limit - selected.count)))
        return selected
    }

    private func mergedInstruction(
        _ base: RuntimeDialogueInstruction,
        additions: [String]
    ) -> RuntimeDialogueInstruction {
        RuntimeDialogueInstruction(
            instruction: mergedText([base.instruction] + additions),
            sourceRuleRefs: base.sourceRuleRefs
        )
    }

    private func mergedText(_ values: [String]) -> String {
        values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private func emotionalSystemInstructions(
        _ emotional: RuntimeEmotionalDialogueProjection?
    ) -> [String] {
        guard let emotional else { return [] }
        let riskPolicy = emotional.policies
        let riskInstruction = [
            "Emotional safety priority: \(riskPolicy.riskPriority).",
            "Emotional safety support targets: \(riskPolicy.riskSupportTargets.joined(separator: ", ")).",
            "Bypass ordinary advice confirmation for high-risk safety: \(riskPolicy.bypassAdviceConfirmationForRisk).",
            "Do not escalate ordinary low mood as high risk: \(riskPolicy.doNotEscalateOrdinaryLowMood)."
        ].joined(separator: " ")
        let scenarios = emotional.scenarios.map { scenario in
            [
                "Emotional scenario: \(scenario.sceneID).",
                "Risk level: \(scenario.riskLevel).",
                "Intent: \(scenario.intent).",
                "Response strategy: \(scenario.responseStrategy).",
                "Follow-up allowed: \(scenario.followUpAllowed).",
                "Advice allowed: \(scenario.adviceAllowed).",
                "Recommended length: \(scenario.recommendedLength).",
                "Prohibited behaviors: \(scenario.prohibitedBehaviors.joined(separator: "; "))."
            ].joined(separator: " ")
        }
        return [emotional.systemInstructionAddendum, riskInstruction] + scenarios
    }
}

public struct RuntimeClockState: Equatable {
    public var tickCount: Int
    public var lastTickAt: Date?

    public init(tickCount: Int = 0, lastTickAt: Date? = nil) {
        self.tickCount = tickCount
        self.lastTickAt = lastTickAt
    }
}

public struct RuntimeTickRequest {
    public var reason: String

    public init(reason: String = "noop") {
        self.reason = reason
    }
}

public struct RuntimeTickResponse {
    public var clockState: RuntimeClockState
    public var traceEvent: TraceEvent
    public var diagnostics: RuntimeDiagnostics

    public init(clockState: RuntimeClockState, traceEvent: TraceEvent, diagnostics: RuntimeDiagnostics) {
        self.clockState = clockState
        self.traceEvent = traceEvent
        self.diagnostics = diagnostics
    }
}

public struct RuntimeLoadResult {
    public let isLoaded: Bool
    public let residentID: String
    public let sessionID: RuntimeSessionID?
    public let displayName: String
    public let statusMessage: String
    public let diagnostics: String
    public let avatarState: AvatarState?
    public let residentState: RuntimeResidentState?
}

public struct RuntimeDialogueEntryState {
    public var role: String
    public var text: String
    public var timestamp: Date

    public init(role: String, text: String, timestamp: Date) {
        self.role = role
        self.text = text
        self.timestamp = timestamp
    }
}

public struct RuntimeSessionRestoreResult {
    public let didRestore: Bool
    public let residentID: String
    public let sessionID: String
    public let lastUserInput: String
    public let lastResidentOutput: String
    public let lastActivity: String
    public let avatarMode: String
    public let avatarPresence: String
    public let avatarMoodHint: String
    public let avatarActivityHint: String
    public let avatarParticleHint: String
    public let shutdownState: SessionShutdownState
    public let recoveryRequired: Bool
    public let recoveredAt: Date?
    public let dialogueEntries: [RuntimeDialogueEntryState]

    public init(
        didRestore: Bool,
        residentID: String = "",
        sessionID: String = "",
        lastUserInput: String = "",
        lastResidentOutput: String = "",
        lastActivity: String = "",
        avatarMode: String = "idle",
        avatarPresence: String = "unknown",
        avatarMoodHint: String = "",
        avatarActivityHint: String = "",
        avatarParticleHint: String = "",
        shutdownState: SessionShutdownState = .unclean,
        recoveryRequired: Bool = false,
        recoveredAt: Date? = nil,
        dialogueEntries: [RuntimeDialogueEntryState] = []
    ) {
        self.didRestore = didRestore
        self.residentID = residentID
        self.sessionID = sessionID
        self.lastUserInput = lastUserInput
        self.lastResidentOutput = lastResidentOutput
        self.lastActivity = lastActivity
        self.avatarMode = avatarMode
        self.avatarPresence = avatarPresence
        self.avatarMoodHint = avatarMoodHint
        self.avatarActivityHint = avatarActivityHint
        self.avatarParticleHint = avatarParticleHint
        self.shutdownState = shutdownState
        self.recoveryRequired = recoveryRequired
        self.recoveredAt = recoveredAt
        self.dialogueEntries = dialogueEntries
    }
}

struct RuntimeRelationshipDecision: Equatable {
    let stageID: String?
    let evidenceIDs: [String]
    let decision: String
    let reason: String

    static let unavailable = RuntimeRelationshipDecision(
        stageID: nil,
        evidenceIDs: [],
        decision: "feature_unavailable",
        reason: "projection_missing"
    )
}

#if DEBUG
struct RuntimeRelationshipDebugSnapshot: Equatable {
    let isAvailable: Bool
    let stageID: String?
    let evidenceIDs: [String]
    let lastTransitionReason: String?
    let enabled: Bool
    let revision: Int?
}

enum RuntimeOrchestrationStepKind: String, CaseIterable {
    case inputReceived = "input_received"
    case residentSessionConfirmed = "resident_session_confirmed"
    case contextCompiled = "context_compiled"
    case contextSelected = "context_selected"
    case memoryChecked = "memory_checked"
    case providerRouted = "provider_routed"
    case requestCompleted = "request_completed"
    case sessionPersisted = "session_persisted"
    case presentationUpdated = "presentation_updated"
}

enum RuntimeOrchestrationStepStatus: String {
    case pending
    case completed
    case failed
    case cancelled
    case skipped
}

enum RuntimeOrchestrationResultStatus: String {
    case success
    case failure
    case cancelled
}

enum RuntimeOrchestrationSessionWriteStatus: String {
    case saved
    case failed
    case skipped
}

enum RuntimeLifecycleState: String, Equatable {
    case idle
    case thinking
    case speaking
    case loading
    case error
    case exit
}

struct RuntimeOrchestrationProviderMetadata: Equatable {
    let providerID: String
    let modelID: String
    let adapterType: String
}

struct RuntimeOrchestrationFewShotReference: Equatable {
    let exampleID: String
    let kind: String
}

struct RuntimeOrchestrationStep: Equatable {
    let kind: RuntimeOrchestrationStepKind
    var status: RuntimeOrchestrationStepStatus
    var durationMilliseconds: Int
}

struct RuntimeNarrativeMemoryOrchestrationMetadata: Equatable {
    static let none = RuntimeNarrativeMemoryOrchestrationMetadata(
        retrievalCount: 0,
        retrievedMemoryIDs: [],
        affectedMemoryIDs: [],
        userOperation: "none",
        decision: "no_change",
        reason: "no_user_control"
    )

    let retrievalCount: Int
    let retrievedMemoryIDs: [String]
    let affectedMemoryIDs: [String]
    let userOperation: String
    let decision: String
    let reason: String
}

struct RuntimeOrchestrationInteraction: Equatable, Identifiable {
    let id: UUID
    let residentID: String
    let sessionID: String
    let startedAt: Date
    var endedAt: Date
    let dailyRulesEnabled: Bool
    let emotionalRulesEnabled: Bool
    let recentMessageCount: Int
    let fewShotReferences: [RuntimeOrchestrationFewShotReference]
    let approvedPreferenceCount: Int
    let provider: RuntimeOrchestrationProviderMetadata?
    var result: RuntimeOrchestrationResultStatus
    var errorCategory: String?
    var sessionWriteStatus: RuntimeOrchestrationSessionWriteStatus
    var subtitleState: String
    var particleState: String
    var lifecycleState: RuntimeLifecycleState
    let expressionState: String
    let expressionIntensity: Double
    let expressionFallbackOccurred: Bool
    let expressionMapping: RuntimeExpressionMultipliers
    let expressionMappingSource: String
    let relationshipStageID: String?
    let relationshipEvidenceIDs: [String]
    let relationshipDecision: String
    let relationshipReason: String
    let narrativeMemoryDecisions:
        [RuntimeNarrativeMemoryDecision]
    let narrativeMemoryActivity:
        RuntimeNarrativeMemoryOrchestrationMetadata
    var steps: [RuntimeOrchestrationStep]

    var durationMilliseconds: Int {
        max(0, Int(endedAt.timeIntervalSince(startedAt) * 1_000))
    }
}
#endif

private struct RuntimeNormalizedNarrativeMemoryCandidate {
    let candidateID: String
    let memoryType: RuntimeNarrativeMemoryType
    let summary: String
    let sourceTurnIDs: [String]
    let consentSignal: String
    let sensitivityFlags: Set<String>
}

private struct RuntimeNarrativeMemoryCandidateOutcome {
    let decision: RuntimeNarrativeMemoryDecision
    let didMutateStore: Bool
}

private enum RuntimeNarrativeMemoryUserControl: String {
    case remember
    case doNotRemember = "do_not_remember"
    case correct
    case forget
    case clearAll = "clear_all"
}

private struct RuntimeNarrativeMemoryControlResult {
    let control: RuntimeNarrativeMemoryUserControl?
    let affectedMemoryIDs: [String]
    let decision: String
    let reason: String
}

private struct RuntimeNarrativeMemoryRetrieval {
    let memoryID: String
    let item: RuntimeNarrativeMemoryContextItem
}

private struct RuntimeCompiledDialogueContext {
    let context: ResidentDialogueContext
    let retrievedMemoryIDs: [String]
}

nonisolated enum NativeSpeechEventDisposition: Equatable {
    case accepted(NativeSpeechEvent)
    case rejectedStale
    case rejectedLate
    case rejectedOutOfOrder
}

nonisolated enum RuntimeBrainRoute: String, Sendable, Hashable {
    case textConversation
    case cascadedSpeech
    case nativeSpeech
    case realtimeResidentBrain
}

nonisolated enum RuntimeBrainGeneration: Sendable, Hashable {
    case textRequest(UUID)
    case speechRoute(UInt64)
    case nativeInteraction(NativeSpeechInteractionID)
    case realtimeResidentBrain(UInt64)
}

nonisolated enum RuntimeBrainLeaseState: String, Sendable, Equatable {
    case active
    case settling
}

nonisolated struct ActiveBrainLease: Sendable, Equatable {
    let brainLeaseID: UUID
    let runtimeSessionID: String
    let residentID: String
    let route: RuntimeBrainRoute
    let routeEpoch: UInt64
    let generation: RuntimeBrainGeneration
    let state: RuntimeBrainLeaseState
}

nonisolated enum CanonicalResidentTurnCompletionState:
    String,
    Sendable,
    Equatable {
    case semanticCompleted
    case deliveryCompleted
}

nonisolated struct CanonicalResidentTurnIdentity: Sendable, Hashable {
    let residentID: String
    let runtimeSessionID: String
    let brainLeaseID: UUID
    let route: RuntimeBrainRoute
    let routeEpoch: UInt64
    let generation: RuntimeBrainGeneration
    let turnID: String
    let responseID: String
}

nonisolated struct CanonicalResidentTurn: Sendable, Equatable {
    let identity: CanonicalResidentTurnIdentity
    let userInputReference: String
    let residentResponseText: String
    let completionState: CanonicalResidentTurnCompletionState
    let contextRevision: UInt64?
    let providerEventSequence: UInt64?
}

nonisolated final class RuntimeActiveBrainLeaseGate:
    @unchecked Sendable {
    private let lock = NSLock()
    private var activeLease: ActiveBrainLease?
    private var routeEpoch: UInt64 = 0
    private var providerStartCounts: [UUID: Int] = [:]
    private var providerStartWaiters:
        [UUID: [CheckedContinuation<Void, Never>]] = [:]

    func acquire(
        residentID: String,
        runtimeSessionID: String,
        route: RuntimeBrainRoute,
        generation: RuntimeBrainGeneration,
        replacingCurrentRoute: Bool = false
    ) -> ActiveBrainLease? {
        lock.withLock {
            if let activeLease {
                guard replacingCurrentRoute,
                      activeLease.state == .active,
                      activeLease.residentID == residentID,
                      activeLease.runtimeSessionID == runtimeSessionID,
                      activeLease.route == route,
                      providerStartCounts[
                        activeLease.brainLeaseID,
                        default: 0
                      ] == 0 else {
                    return nil
                }
            }
            routeEpoch &+= 1
            let lease = ActiveBrainLease(
                brainLeaseID: UUID(),
                runtimeSessionID: runtimeSessionID,
                residentID: residentID,
                route: route,
                routeEpoch: routeEpoch,
                generation: generation,
                state: .active
            )
            activeLease = lease
            return lease
        }
    }

    func current() -> ActiveBrainLease? {
        lock.withLock { activeLease }
    }

    func isCurrent(_ lease: ActiveBrainLease) -> Bool {
        lock.withLock {
            activeLease == lease && lease.state == .active
        }
    }

    func current(
        residentID: String,
        runtimeSessionID: String,
        route: RuntimeBrainRoute,
        generation: RuntimeBrainGeneration
    ) -> ActiveBrainLease? {
        lock.withLock {
            guard let activeLease,
                  activeLease.state == .active,
                  activeLease.residentID == residentID,
                  activeLease.runtimeSessionID == runtimeSessionID,
                  activeLease.route == route,
                  activeLease.generation == generation else {
                return nil
            }
            return activeLease
        }
    }

    func advanceGeneration(
        for lease: ActiveBrainLease,
        to generation: RuntimeBrainGeneration
    ) -> ActiveBrainLease? {
        lock.withLock {
            guard activeLease == lease,
                  lease.state == .active else { return nil }
            let advanced = ActiveBrainLease(
                brainLeaseID: lease.brainLeaseID,
                runtimeSessionID: lease.runtimeSessionID,
                residentID: lease.residentID,
                route: lease.route,
                routeEpoch: lease.routeEpoch,
                generation: generation,
                state: .active
            )
            activeLease = advanced
            return advanced
        }
    }

    func beginProviderStart(for lease: ActiveBrainLease) -> Bool {
        lock.withLock {
            guard activeLease == lease,
                  lease.state == .active else { return false }
            providerStartCounts[lease.brainLeaseID, default: 0] += 1
            return true
        }
    }

    func finishProviderStart(for lease: ActiveBrainLease) {
        let waiters: [CheckedContinuation<Void, Never>] = lock.withLock {
            let leaseID = lease.brainLeaseID
            guard let count = providerStartCounts[leaseID], count > 0 else {
                return []
            }
            if count > 1 {
                providerStartCounts[leaseID] = count - 1
                return []
            }
            providerStartCounts.removeValue(forKey: leaseID)
            return providerStartWaiters.removeValue(forKey: leaseID) ?? []
        }
        waiters.forEach { $0.resume() }
    }

    func finishTextProviderRequestAndRelease(for lease: ActiveBrainLease) {
        let waiters: [CheckedContinuation<Void, Never>] = lock.withLock {
            guard lease.route == .textConversation else { return [] }
            let leaseID = lease.brainLeaseID
            guard let count = providerStartCounts[leaseID], count > 0 else {
                return []
            }
            if count > 1 {
                providerStartCounts[leaseID] = count - 1
                return []
            }
            providerStartCounts.removeValue(forKey: leaseID)
            if activeLease?.brainLeaseID == leaseID {
                activeLease = nil
            }
            return providerStartWaiters.removeValue(forKey: leaseID) ?? []
        }
        waiters.forEach { $0.resume() }
    }

    func beginSettlement(
        for lease: ActiveBrainLease
    ) -> ActiveBrainLease? {
        lock.withLock {
            guard activeLease == lease,
                  lease.state == .active else { return nil }
            let settling = ActiveBrainLease(
                brainLeaseID: lease.brainLeaseID,
                runtimeSessionID: lease.runtimeSessionID,
                residentID: lease.residentID,
                route: lease.route,
                routeEpoch: lease.routeEpoch,
                generation: lease.generation,
                state: .settling
            )
            activeLease = settling
            return settling
        }
    }

    func waitForProviderStartsToFinish(
        for lease: ActiveBrainLease
    ) async {
        await withCheckedContinuation { continuation in
            let resumeImmediately = lock.withLock {
                guard providerStartCounts[lease.brainLeaseID, default: 0] > 0
                else {
                    return true
                }
                providerStartWaiters[
                    lease.brainLeaseID,
                    default: []
                ].append(continuation)
                return false
            }
            if resumeImmediately {
                continuation.resume()
            }
        }
    }

    @discardableResult
    func release(_ lease: ActiveBrainLease) -> Bool {
        lock.withLock {
            guard activeLease == lease,
                  providerStartCounts[lease.brainLeaseID, default: 0] == 0
            else {
                return false
            }
            activeLease = nil
            return true
        }
    }

    @discardableResult
    func releaseCurrent(route: RuntimeBrainRoute) -> ActiveBrainLease? {
        lock.withLock {
            guard let activeLease,
                  activeLease.route == route,
                  providerStartCounts[activeLease.brainLeaseID, default: 0]
                    == 0 else { return nil }
            let released = activeLease
            self.activeLease = nil
            return released
        }
    }

    @discardableResult
    func invalidate() -> ActiveBrainLease? {
        lock.withLock {
            guard let activeLease,
                  providerStartCounts[activeLease.brainLeaseID, default: 0]
                    == 0 else { return nil }
            let invalidated = activeLease
            self.activeLease = nil
            return invalidated
        }
    }

}

private struct RuntimeNativeSpeechPendingInterrupt: Equatable {
    let interactionID: NativeSpeechInteractionID
    let turnNumber: UInt64
    let turnGeneration: UInt64
}

nonisolated final class RuntimeNativeSpeechInteractionGate:
    @unchecked Sendable {
    private let lock = NSLock()
    private var interaction: NativeSpeechInteraction?
    private var contextProjection: RealtimeSpeechContextProjection?
    private var compilationKey: RealtimeSpeechContextCompilationKey?
    private var pendingInterrupt: RuntimeNativeSpeechPendingInterrupt?

    func current() -> NativeSpeechInteraction? {
        lock.withLock { interaction }
    }

    func reserve(
        _ interaction: NativeSpeechInteraction,
        contextProjection: RealtimeSpeechContextProjection,
        compilationKey: RealtimeSpeechContextCompilationKey
    ) -> Bool {
        lock.withLock {
            guard self.interaction == nil else { return false }
            self.interaction = interaction
            self.contextProjection = contextProjection
            self.compilationKey = compilationKey
            return true
        }
    }

    func activate(_ interaction: NativeSpeechInteraction) -> Bool {
        lock.withLock {
            guard self.interaction?.id == interaction.id else {
                return false
            }
            self.interaction = interaction
            return true
        }
    }

    func setPendingInterrupt(
        interactionID: NativeSpeechInteractionID,
        turnNumber: UInt64,
        turnGeneration: UInt64
    ) -> Bool {
        lock.withLock {
            guard interaction?.id == interactionID else { return false }
            pendingInterrupt = RuntimeNativeSpeechPendingInterrupt(
                interactionID: interactionID,
                turnNumber: turnNumber,
                turnGeneration: turnGeneration
            )
            return true
        }
    }

    func claimPendingInterrupt(
        interactionID: NativeSpeechInteractionID,
        turnNumber: UInt64,
        turnGeneration: UInt64
    ) -> Bool {
        lock.withLock {
            let expected = RuntimeNativeSpeechPendingInterrupt(
                interactionID: interactionID,
                turnNumber: turnNumber,
                turnGeneration: turnGeneration
            )
            guard pendingInterrupt == expected,
                  interaction?.id == interactionID else {
                return false
            }
            pendingInterrupt = nil
            return true
        }
    }

    func currentContextProjection(
        matching interactionID: NativeSpeechInteractionID
    ) -> RealtimeSpeechContextProjection? {
        lock.withLock {
            guard interaction?.id == interactionID else { return nil }
            return contextProjection
        }
    }

    func hasCompilationKey(
        _ key: RealtimeSpeechContextCompilationKey
    ) -> Bool {
        lock.withLock {
            interaction?.id == key.interactionID
                && compilationKey == key
        }
    }

    @discardableResult
    func updateContextProjection(
        _ projection: RealtimeSpeechContextProjection,
        compilationKey: RealtimeSpeechContextCompilationKey
    ) -> Bool {
        lock.withLock {
            guard interaction?.id == projection.interactionID else {
                return false
            }
            contextProjection = projection
            self.compilationKey = compilationKey
            return true
        }
    }

    @discardableResult
    func updateCompilationKey(
        _ key: RealtimeSpeechContextCompilationKey
    ) -> Bool {
        lock.withLock {
            guard interaction?.id == key.interactionID else {
                return false
            }
            compilationKey = key
            return true
        }
    }

    @discardableResult
    func clear(
        matching interactionID: NativeSpeechInteractionID? = nil
    ) -> NativeSpeechInteraction? {
        lock.withLock {
            guard interactionID == nil
                    || interaction?.id == interactionID else {
                return nil
            }
            let cleared = interaction
            interaction = nil
            contextProjection = nil
            compilationKey = nil
            pendingInterrupt = nil
            return cleared
        }
    }
}

nonisolated final class RuntimeNativeSpeechTimeoutHandler:
    @unchecked Sendable {
    private let stateMachine: RealtimeSpeechStateMachine
    private let subtitleStateMachine: RealtimeSpeechSubtitleStateMachine
    private let interactionGate: RuntimeNativeSpeechInteractionGate
    private let inputGate: NativeSpeechInputGate
    private let executionEngine: ExecutionEngine
    private let onTerminal: (NativeSpeechInteractionID, Bool) -> Void

    init(
        stateMachine: RealtimeSpeechStateMachine,
        subtitleStateMachine: RealtimeSpeechSubtitleStateMachine,
        interactionGate: RuntimeNativeSpeechInteractionGate,
        inputGate: NativeSpeechInputGate,
        executionEngine: ExecutionEngine,
        onTerminal: @escaping (NativeSpeechInteractionID, Bool) -> Void
    ) {
        self.stateMachine = stateMachine
        self.subtitleStateMachine = subtitleStateMachine
        self.interactionGate = interactionGate
        self.inputGate = inputGate
        self.executionEngine = executionEngine
        self.onTerminal = onTerminal
    }

    func handle(_ request: RealtimeSpeechGuardRequest) async {
        let result = stateMachine.applyTimeout(request)
        guard result.disposition == .applied,
              let interaction = interactionGate.clear(
                matching: request.identity.interactionID
              ) else {
            return
        }
        _ = subtitleStateMachine.terminate(
            interactionID: interaction.id,
            reason: .failed
        )
        inputGate.invalidate(interactionID: interaction.id)
        try? await executionEngine.cancelNativeSpeech(
            interactionID: interaction.id,
            reason: .interrupted
        )
        let providerSettled: Bool
        do {
            try await executionEngine.closeNativeSpeech(
                interactionID: interaction.id
            )
            providerSettled = true
        } catch NativeSpeechError.unavailable {
            providerSettled = true
        } catch {
            providerSettled = false
        }
        onTerminal(interaction.id, providerSettled)
    }
}

#if DEBUG
nonisolated struct NativeSpeechToolLifecycleDebugSnapshot: Equatable {
    let executionTaskCount: Int
    let permissionTaskCount: Int
    let pendingPermissionCount: Int
    let handledCallCount: Int
    let hasTurnState: Bool
    let playbackIdentityCount: Int
    let continuationClaimed: Bool
}
#endif

nonisolated struct RuntimeToolAuditRecord: Sendable, Equatable {
    let route: String
    let category: String
    let toolName: String?
    let disposition: String
    let generation: UInt64
}

nonisolated struct RealtimeAcousticObservationTraceRecord:
    Sendable,
    Equatable {
    let observation: RealtimeAcousticObservation
    let disposition: RealtimeAcousticObservationDisposition
    let receivedAtNanoseconds: UInt64
}

#if DEBUG
nonisolated struct RealtimeAcousticObservationDebugSnapshot:
    Sendable,
    Equatable {
    let capacity: Int
    let records: [RealtimeAcousticObservationTraceRecord]
    let droppedRecordCount: UInt64
    let activeSession: RealtimeBrainSessionIdentity?
    let lastSequence: UInt64
}

nonisolated struct RealtimeInterruptionEvidenceDebugSnapshot:
    Sendable,
    Equatable {
    let session: RealtimeBrainSessionIdentity?
    let playbackTarget: RealtimeBrainEventIdentity?
    let hasAcousticEvidence: Bool
    let hasSemanticEvidence: Bool
    let lastAcousticSequence: UInt64
    let lastAcousticTimestampNanoseconds: UInt64
    let acousticReceivedAtNanoseconds: UInt64
}

nonisolated struct RealtimeInterruptionTimingDebugSnapshot:
    Sendable,
    Equatable {
    let decisionID: UUID
    let interruptedIdentity: RealtimeBrainSessionIdentity
    let confirmedAtNanoseconds: UInt64
}

nonisolated enum RealtimeUtteranceCompletionDebugPhase:
    String,
    Sendable,
    Equatable {
    case idle
    case speaking
    case candidatePause = "candidate_pause"
    case completionCandidate = "completion_candidate"
}

nonisolated struct RealtimeUtteranceCompletionDebugSnapshot:
    Sendable,
    Equatable {
    let phase: RealtimeUtteranceCompletionDebugPhase
    let session: RealtimeBrainSessionIdentity?
    let turnID: RealtimeBrainTurnID?
    let sourceTurnID: RealtimeBrainTurnID?
    let contextRevision: UInt64?
    let completionWindowNanoseconds: UInt64
    let speechStartedAtNanoseconds: UInt64
    let pauseStartedAtNanoseconds: UInt64
    let stoppedEventSequence: UInt64
    let completionCandidateAtNanoseconds: UInt64
    let completionCandidateCount: UInt64
    let resumedPauseCount: UInt64
    let claimedAcousticSequence: UInt64
    let claimedListeningAudioSequence: UInt64
    let providerListeningAuthorizationCount: UInt64
    let responseAuthorizationCount: UInt64
    let pendingStartTurnID: RealtimeBrainTurnID?
    let pendingStartAtNanoseconds: UInt64
}

nonisolated struct RealtimeUserTurnDispositionDebugSnapshot:
    Sendable,
    Equatable {
    let passiveBackchannelCount: UInt64
    let substantiveCount: UInt64
    let lastCanonicalTranscript: String?
    let lastDisposition: String?
}
#endif

nonisolated struct RealtimePassiveBackchannelPresentation:
    Sendable,
    Equatable {
    let session: RealtimeBrainSessionIdentity
    let contextRevision: UInt64
    let turnIDs: Set<RealtimeBrainTurnID>

    func contains(_ identity: RealtimeBrainEventIdentity) -> Bool {
        guard identity.session == session,
              identity.contextRevision == contextRevision,
              let turnID = identity.turnID else { return false }
        return turnIDs.contains(turnID)
    }
}

public final class RuntimeCore {
    private static let runtimeToolExecutionCapacity = 8
    private static let runtimeToolAuditCapacity = 256
    private static let realtimeInterruptionEvidenceWindowNanoseconds:
        UInt64 = 2_000_000_000
    private static let realtimeInterruptionTriggerDecisionCapacity = 8
    private static let realtimeAcousticObservationCapacity = 32
    private static let realtimeAcousticObservationFreshnessNanoseconds:
        UInt64 = 500_000_000
    // The 200 ms source-gate hangover remains an acoustic fact. Runtime owns
    // this separate provider-neutral continuation grace after a formal stop.
    private static let realtimeUtteranceCompletionWindowNanoseconds:
        UInt64 = 800_000_000
    private static let realtimeUtteranceMissingStopExpiryNanoseconds:
        UInt64 = 1_000_000_000
    private static let realtimeListeningProviderActivityMinimumFrameAdvance:
        UInt64 = 3
    private static let realtimeListeningProviderActivityMinimumNanoseconds:
        UInt64 = 40_000_000
    private static let realtimeListeningProviderReconciliationInterval:
        Duration = .milliseconds(20)

    private struct SpeechRouteASRFinalState {
        let generation: UInt64
        let transcript: String
        let session: RuntimeSessionContext
        var isSubmitted: Bool
    }

    private struct SpeechRoutePendingTurn {
        let generation: UInt64
        let inputText: String
        let reply: RuntimeResidentReply
        let session: RuntimeSessionContext
        let interactionID: UUID?
        let canonicalTurnID: String
        let canonicalResponseID: String
    }

    private struct RealtimeBrainContextBridgeState {
        var identity: RealtimeBrainSessionIdentity
        var contextRevision: UInt64
        var sectionsByScope: [RealtimeBrainContextScope: String]
        var sourceRevision: UInt64
        var currentUserInput: String
    }

    private struct RealtimeBrainPendingTurnKey: Hashable {
        let session: RealtimeBrainSessionIdentity
        let turnID: RealtimeBrainTurnID
        let contextRevision: UInt64
    }

    private struct RealtimeBrainPendingUserInput {
        let transcript: String
        let event: RealtimeResidentBrainEvent
    }

    private struct RealtimeUtteranceCompletionKey: Hashable {
        let session: RealtimeBrainSessionIdentity
        let turnID: RealtimeBrainTurnID
        let contextRevision: UInt64
    }

    private enum RealtimeUtteranceCompletionPhase: Equatable {
        case speaking
        case candidatePause
        case completionCandidate
    }

    private struct RealtimeUtteranceCompletionCandidate {
        let stoppedEventSequence: UInt64
        let speechStartedAtNanoseconds: UInt64
        let pauseStartedAtNanoseconds: UInt64
        let completedAtNanoseconds: UInt64
    }

    private struct RealtimeUtteranceCompletionState {
        let key: RealtimeUtteranceCompletionKey
        var sourceTurnID: RealtimeBrainTurnID
        var sourceTurnIDs: Set<RealtimeBrainTurnID>
        var phase: RealtimeUtteranceCompletionPhase
        let speechStartedAtNanoseconds: UInt64
        var pauseStartedAtNanoseconds: UInt64 = 0
        var pauseAudioInputSequence: UInt64 = 0
        var pauseAudioInputBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary?
        var stoppedEventSequence: UInt64 = 0
        var resumePauseStartedAtNanoseconds: UInt64 = 0
        var resumeReceivedAtNanoseconds: UInt64 = 0
        var resumeSourceGateEpoch: UInt64 = 0
        var awaitsResumeAcousticAuthorization = false
        var completionCandidate:
            RealtimeUtteranceCompletionCandidate?
        var responseAuthorizationToken: UUID? = nil
    }

    private struct RealtimeUtteranceSemanticFusionClaim {
        let completionKey: RealtimeUtteranceCompletionKey
        let token: UUID
        let event: RealtimeResidentBrainEvent
        let lease: ActiveBrainLease
        let responseAuthorization:
            RealtimeBrainResponseCreateAuthorization
        let semanticInputKeys: [RealtimeBrainPendingTurnKey]
        let responseInputKey: RealtimeBrainPendingTurnKey
    }

    private enum RealtimeUserTurnDisposition: String {
        case substantive
        case passiveBackchannel = "passive_backchannel"
    }

    private enum RealtimeBrainResponseCreateAuthorization {
        case provider(
            RealtimeBrainCreateResponseCommand,
            UUID,
            Set<RealtimeBrainTurnID>
        )
        case completed
    }

    private final class RealtimePendingAnswer {
        let id = UUID()
        let logicalTurnID: RealtimeBrainTurnID
        let event: RealtimeResidentBrainEvent
        let lease: ActiveBrainLease
        var token: UUID
        let sourceTurnIDs: Set<RealtimeBrainTurnID>
        let deadline = ContinuousClock.now.advanced(by: .seconds(15))
        var command: RealtimeBrainCreateResponseCommand
        var task: Task<Bool, Never>?
        var expiryTask: Task<Void, Never>?
        var providerCallInFlight = false
        var needsFailureSettlement = false

        init(command: RealtimeBrainCreateResponseCommand, token: UUID,
             sourceTurnIDs: Set<RealtimeBrainTurnID>, event: RealtimeResidentBrainEvent,
             lease: ActiveBrainLease, logicalTurnID: RealtimeBrainTurnID) {
            self.command = command
            self.token = token
            self.sourceTurnIDs = sourceTurnIDs
            self.event = event
            self.lease = lease
            self.logicalTurnID = logicalTurnID
        }
    }

    private struct RealtimeUtterancePendingStart {
        let event: RealtimeResidentBrainEvent
        let receivedAtNanoseconds: UInt64
        var audioInputSequenceAtStart: UInt64
        var startedAudioInputBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary?
        var sourceStartEvent: RealtimeResidentBrainEvent?
        var sourceStartedAtNanoseconds: UInt64 = 0
        var sourceTurnIDs: Set<RealtimeBrainTurnID> = []
        var resumeAfterStoppedEvent: RealtimeResidentBrainEvent?
        var resumeAfterStoppedAtNanoseconds: UInt64 = 0
        var resumeAfterAudioInputSequence: UInt64 = 0
        var resumeAfterAudioInputBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary?
        var stoppedEvent: RealtimeResidentBrainEvent?
        var stoppedAtNanoseconds: UInt64 = 0
        var stoppedAudioInputSequence: UInt64 = 0
        var stoppedAudioInputBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary? = nil

        var sourceTurnID: RealtimeBrainTurnID? {
            sourceStartEvent?.identity.turnID ?? event.identity.turnID
        }
    }

    private struct RealtimeUtterancePendingResume {
        let key: RealtimeUtteranceCompletionKey
        let event: RealtimeResidentBrainEvent
        let receivedAtNanoseconds: UInt64
        let startedAudioInputBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary?
        var stoppedEvent: RealtimeResidentBrainEvent?
        var stoppedAtNanoseconds: UInt64 = 0
        var stoppedAudioInputSequence: UInt64 = 0
        var stoppedAudioInputBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary? = nil
    }

    private struct RealtimeUtteranceAcousticAuthorization {
        let session: RealtimeBrainSessionIdentity
        var claimedThroughSequence: UInt64
    }

    private struct RealtimeUtteranceListeningAuthorization {
        let session: RealtimeBrainSessionIdentity
        var claimedThroughAudioSequence: UInt64
    }

    private struct RealtimeUtteranceEligibleAcousticMarker {
        let evidence: RealtimeInterruptionEvidence
        let receivedAtNanoseconds: UInt64
    }

    private struct RealtimeInterruptionEvidenceState {
        let session: RealtimeBrainSessionIdentity
        var acoustic: RealtimeInterruptionEvidence?
        var semantic: RealtimeInterruptionEvidence?
        var acousticReceivedAtNanoseconds: UInt64 = 0
        var semanticReceivedAtNanoseconds: UInt64 = 0
        var lastAcousticSequence: UInt64 = 0
        var lastAcousticTimestamp: UInt64 = 0
        var lastSemanticSequence: UInt64 = 0
        var lastSemanticTimestamp: UInt64 = 0
    }

    private enum RealtimeInterruptionTriggerKind: Hashable {
        case providerProposal
        case userSpeechStarted
    }

    private struct RealtimeInterruptionTriggerKey: Hashable {
        let identity: RealtimeBrainEventIdentity
        let sequence: UInt64
        let kind: RealtimeInterruptionTriggerKind
    }

    private struct RealtimeAcousticObservationLedger {
        let session: RealtimeBrainSessionIdentity
        let captureGeneration: UInt64
        var lastSequence: UInt64
        var lastTimestampNanoseconds: UInt64
        var lastObservation: RealtimeAcousticObservation?
    }

    private struct RealtimeBrainGenerationTransition {
        let identity: RealtimeBrainSessionIdentity
        let lease: ActiveBrainLease
        let nextIdentity: RealtimeBrainSessionIdentity
        let token: UUID
    }

    private struct PendingRealtimeInterruption {
        let decision: RealtimeConfirmedInterruption
        let task: Task<
            Result<RealtimeBrainSessionIdentity, RealtimeResidentBrainError>,
            Never
        >
    }

    private struct RealtimeConfirmedInterruptionUserTurnHandoff {
        let interruptedSession: RealtimeBrainSessionIdentity
        let nextSession: RealtimeBrainSessionIdentity
        var contextRevision: UInt64
        var expectedTurnID: RealtimeBrainTurnID?
    }

    private struct CanonicalResidentResponseKey: Hashable {
        let residentID: String
        let runtimeSessionID: String
        let turnID: String
        let responseID: String
    }

    private enum CanonicalResidentTurnCommitOutcome {
        case committed
        case persistenceFailed
    }

    private struct RuntimeRealtimeGrowthObservationDecision: Equatable {
        let observation: String
        let confidence: Double
        let decision: String
        let reason: String
    }

    private struct NativeSpeechTurnCommitIdentity: Equatable {
        let interactionID: NativeSpeechInteractionID
        let turnNumber: UInt64
        let turnGeneration: UInt64
    }

    private struct NativeSpeechToolTurnState {
        let identity: NativeSpeechToolTurnIdentity
        var outputs: [NativeSpeechToolOutput]
        var pendingCallIDs: Set<String>
        var responseBoundaryReceived: Bool
        var waitsForPlaybackDrain: Bool
        var playbackDrained: Bool
        var continuationRequested: Bool
    }

    private enum RuntimeToolCallContext: Sendable, Equatable {
        case nativeSpeech(
            request: NativeSpeechToolRequest,
            interaction: NativeSpeechInteraction,
            turn: NativeSpeechToolTurnIdentity
        )
        case realtimeResidentBrain(RealtimeBrainToolCallCandidate)

        var identity: RuntimeToolCallIdentity {
            switch self {
            case .nativeSpeech(let request, _, let turn):
                RuntimeToolCallIdentity(
                    turn: turn,
                    callID: request.callID
                )
            case .realtimeResidentBrain(let candidate):
                RuntimeToolCallIdentity(
                    realtime: candidate.identity,
                    callID: candidate.callID
                )
            }
        }

        var toolName: String {
            switch self {
            case .nativeSpeech(let request, _, _): request.toolName
            case .realtimeResidentBrain(let candidate): candidate.toolName
            }
        }

        var arguments: Data {
            switch self {
            case .nativeSpeech(let request, _, _): request.arguments
            case .realtimeResidentBrain(let candidate): candidate.arguments
            }
        }

        var correlationHash: String? {
            guard case .nativeSpeech(let request, _, _) = self else {
                return nil
            }
            return request.correlationHash
        }
    }

    private enum RuntimeToolRouteScope {
        case all
        case nativeSpeech
        case realtimeResidentBrain

        func contains(_ identity: RuntimeToolCallIdentity) -> Bool {
            switch (self, identity.route) {
            case (.all, _),
                 (.nativeSpeech, .nativeSpeech),
                 (.realtimeResidentBrain, .realtimeResidentBrain):
                true
            default:
                false
            }
        }
    }

    private struct RuntimeToolPermissionContext {
        let permissionRequest: RuntimeToolPermissionRequest
        let call: RuntimeToolCallContext
        let definition: RuntimeToolDefinition
    }

    private struct PendingRealtimeToolResult {
        let candidate: RealtimeBrainToolCallCandidate
        let output: String
        let isError: Bool
    }

    private nonisolated enum RuntimeToolExecutionOutcome: Sendable {
        case success(String)
        case timedOut
        case failed
    }

    private struct RuntimeToolExecutionAttempt {
        let id: UUID
        let worker: Task<Void, Never>
        let timeout: Task<Void, Never>

        func cancel() {
            worker.cancel()
            timeout.cancel()
        }
    }

    private actor RuntimeToolTaskStartGate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            guard !isOpen else { return }
            await withCheckedContinuation { continuation in
                if isOpen {
                    continuation.resume()
                } else {
                    waiters.append(continuation)
                }
            }
        }

        func open() {
            guard !isOpen else { return }
            isOpen = true
            let pendingWaiters = waiters
            waiters.removeAll(keepingCapacity: true)
            pendingWaiters.forEach { $0.resume() }
        }
    }

    static let recentDialogueMessageLimit = 8
    static let fewShotSelectionLimit = 4
    static let narrativeMemoryRetrievalLimit = 3

    private let drLoader: DRLoader
    private nonisolated let executionEngine: ExecutionEngine
    private let providerRouter: ProviderRouter
    private let hostEnv: HostEnv
    private let sessionStore: SessionStore
    private let memoryController: MemoryController
    private let realtimeSpeechContextCompiler =
        RealtimeSpeechContextCompiler()
    private var relationshipStateStore = RelationshipStateStore()
    private var narrativeMemoryStore = NarrativeMemoryStore()
    private var cancellationState = RuntimeCancellationState.none
    private var sessionContext: RuntimeSessionContext?
    private(set) var currentResidentIdentity: RuntimeResidentIdentityProjection?
    private(set) var currentMemoryPolicy: RuntimeMemoryPolicyProjection?
    private(set) var currentFirstAppearance: RuntimeFirstAppearanceProjection?
    private(set) var currentDialogueContextSource: ResidentDialogueContextSource?
    private(set) var currentExpressionResult = RuntimeExpressionResult.neutral(
        source: .compatibilityFallback,
        fallbackOccurred: true
    )
    private var currentVisualExpressionMapping =
        RuntimeVisualExpressionMapping.compatibilityFallback
    private var currentRelationshipProgressionProjection:
        RuntimeRelationshipProgressionProjection?
    private(set) var currentRelationshipState:
        RuntimeRelationshipInstanceState?
    private(set) var currentNarrativeMemoryProjection:
        RuntimeNarrativeMemoryProjection?
    private var activeExpressionRequestID: UUID?
    private nonisolated let activeBrainLeaseGate =
        RuntimeActiveBrainLeaseGate()
    private nonisolated let realtimeBrainSessionGate =
        RuntimeRealtimeBrainSessionGate()
    private var runtimeSessionReplacementCleanupTask: Task<Void, Never>?
    private var realtimeBrainGeneration: UInt64 = 0
    private var realtimeBrainToolResultSequence: UInt64 = 0
    private var pendingRealtimeToolResults: [PendingRealtimeToolResult] = []
    private var realtimeToolResultDeliveryTask: Task<Void, Never>?
    private var realtimeToolResultDeliveryID: UUID?
    private var realtimeBrainContextBridgeState:
        RealtimeBrainContextBridgeState?
    private var realtimeBrainPendingUserInputs:
        [RealtimeBrainPendingTurnKey: RealtimeBrainPendingUserInput] = [:]
    private var realtimePendingAnswer: RealtimePendingAnswer?
    private var realtimePendingAnswerDrain: Task<Bool, Never>?
    private var realtimePendingAnswerPresentation: (
        @MainActor @Sendable (RealtimeBrainEventIdentity, RealtimeResidentBrainError?) -> Void
    )?
    private var realtimeUtteranceConsumedSemanticTurns:
        Set<RealtimeBrainPendingTurnKey> = []
    private var realtimeUtteranceTrackedSemanticTurns:
        Set<RealtimeBrainPendingTurnKey> = []
    private var realtimeUtteranceCompletionState:
        RealtimeUtteranceCompletionState?
    private var realtimeUtterancePendingStart:
        RealtimeUtterancePendingStart?
    private var realtimeUtterancePendingResume:
        RealtimeUtterancePendingResume?
    private var realtimeUtteranceCompletionTask: Task<Void, Never>?
    private var realtimeUtteranceProviderReconciliationTask:
        Task<Void, Never>?
    private var realtimeUtteranceMissingStopTask: Task<Void, Never>?
    private var realtimeUtteranceMissingStopIdentity:
        RealtimeBrainEventIdentity?
    private var realtimeUtteranceMissingStopToken: UUID?
    private var realtimeUtteranceCompletionToken: UUID?
    private var realtimeUtteranceAcousticAuthorization:
        RealtimeUtteranceAcousticAuthorization?
    private var realtimeUtteranceListeningAuthorization:
        RealtimeUtteranceListeningAuthorization?
    private var realtimeUtteranceEligibleAcousticMarker:
        RealtimeUtteranceEligibleAcousticMarker?
    private var realtimeInterruptionEvidenceState:
        RealtimeInterruptionEvidenceState?
    private var realtimePlaybackInterruptionTarget:
        RealtimeBrainEventIdentity?
    private var realtimeInterruptionTriggerDecisions: [
        RealtimeInterruptionTriggerKey:
            Result<RealtimeInterruptionDecision, RealtimeResidentBrainError>
    ] = [:]
    private var realtimeInterruptionTriggerDecisionOrder:
        [RealtimeInterruptionTriggerKey] = []
    private var pendingRealtimeInterruption: PendingRealtimeInterruption?
    private var realtimeConfirmedInterruptionUserTurnHandoff:
        RealtimeConfirmedInterruptionUserTurnHandoff?
    private var realtimePassiveBackchannelHandler: (
        @MainActor @Sendable (RealtimePassiveBackchannelPresentation) -> Void
    )?
    #if DEBUG
    private var realtimeInterruptionTimingDebugSnapshot:
        RealtimeInterruptionTimingDebugSnapshot?
    private var realtimeUtteranceCompletionCandidateCount: UInt64 = 0
    private var realtimeUtteranceResumedPauseCount: UInt64 = 0
    private var realtimeProviderListeningAuthorizationCount: UInt64 = 0
    private var realtimeUtteranceResponseAuthorizationCount: UInt64 = 0
    private var realtimePassiveBackchannelDispositionCount: UInt64 = 0
    private var realtimeSubstantiveDispositionCount: UInt64 = 0
    private var realtimeLastCanonicalTranscript: String?
    private var realtimeLastUserTurnDisposition: String?
    #endif
    private var realtimeAcousticObservationLedger:
        RealtimeAcousticObservationLedger?
    private var realtimeAcousticObservationTrace:
        [RealtimeAcousticObservationTraceRecord] = []
    private var realtimeAcousticObservationDroppedRecordCount: UInt64 = 0
    private var canonicalTurnCommitSessionID: String?
    private var canonicalResponseCommitClaims:
        Set<CanonicalResidentResponseKey> = []
    private var canonicalResponseCommitOutcomes:
        [CanonicalResidentResponseKey:
            CanonicalResidentTurnCommitOutcome] = [:]
    private var lastRealtimeGrowthObservationDecisions:
        [RuntimeRealtimeGrowthObservationDecision] = []
    private var speechRouteGeneration: UInt64 = 0
    private var speechRouteASRFinalState: SpeechRouteASRFinalState?
    private var speechRoutePendingTurn: SpeechRoutePendingTurn?
    private var speechRouteASRActive = false
    private var speechRouteTTSActive = false
    private let nativeSpeechInteractionGate =
        RuntimeNativeSpeechInteractionGate()
    private nonisolated let nativeSpeechInputGate = NativeSpeechInputGate()
    private let realtimeSpeechStateMachine = RealtimeSpeechStateMachine()
    private let realtimeSpeechSubtitleStateMachine =
        RealtimeSpeechSubtitleStateMachine()
    private var lastCommittedNativeSpeechTurn:
        NativeSpeechTurnCommitIdentity?
    private var lastAppliedNativeSpeechUserControls:
        NativeSpeechTurnCommitIdentity?
    private var nativeSpeechDiagnosticBuffer:
        NativeSpeechDiagnosticBuffer?
    private var runtimeToolDefinitions: [RuntimeToolDefinition] = []
    private var runtimeToolExecutor: any RuntimeToolExecuting =
        UnavailableRuntimeToolExecutor()
    private var runtimeToolPermissionResolver:
        any RuntimeToolPermissionResolving =
            UnavailableRuntimeToolPermissionResolver()
    private var handledRuntimeToolCalls: Set<RuntimeToolCallIdentity> = []
    private var runtimeToolExecutionTasks:
        [RuntimeToolCallIdentity: RuntimeToolExecutionAttempt] = [:]
    private var runtimeToolPermissionTasks:
        [RuntimeToolCallIdentity: Task<Void, Never>] = [:]
    private var pendingRuntimeToolPermissions:
        [RuntimeToolCallIdentity: RuntimeToolPermissionContext] = [:]
    private var runtimeToolAuditRecords: [RuntimeToolAuditRecord] = []
    private var nativeSpeechToolTurnState: NativeSpeechToolTurnState?
    private let nativeSpeechToolContinuationClaimLock = NSLock()
    private var nativeSpeechTurnsWithOutputAudio:
        Set<NativeSpeechToolTurnIdentity> = []
    private let realtimeSpeechGuardScheduler =
        RealtimeSpeechGuardScheduler()
    private lazy var realtimeSpeechTimeoutHandler =
        RuntimeNativeSpeechTimeoutHandler(
            stateMachine: realtimeSpeechStateMachine,
            subtitleStateMachine: realtimeSpeechSubtitleStateMachine,
            interactionGate: nativeSpeechInteractionGate,
            inputGate: nativeSpeechInputGate,
            executionEngine: executionEngine,
            onTerminal: { [weak self] interactionID, providerSettled in
                if providerSettled {
                    self?.releaseNativeSpeechBrainLease(
                        interactionID: interactionID
                    )
                }
                self?.resetRuntimeToolState(route: .nativeSpeech)
            }
        )
    private var realtimeSpeechContextSourceRevision: UInt64 = 0
    private var handledFirstAppearanceResidentIDs: Set<String> = []
    private var clockState = RuntimeClockState()
    #if DEBUG
    private static let runtimeOrchestrationCapacity = 50
    private var runtimeOrchestrationRecords: [RuntimeOrchestrationInteraction] = []
    private var runtimeOrchestrationProviderMetadata: RuntimeOrchestrationProviderMetadata?
    #endif

    public init(
        drLoader: DRLoader = DRLoader(),
        executionEngine: ExecutionEngine = ExecutionEngine(),
        providerRouter: ProviderRouter = ProviderRouter(),
        hostEnv: HostEnv = DefaultHostEnv(),
        sessionStore: SessionStore = SessionStore(),
        memoryController: MemoryController = MemoryController()
    ) {
        self.drLoader = drLoader
        self.executionEngine = executionEngine
        self.providerRouter = providerRouter
        self.hostEnv = hostEnv
        self.sessionStore = sessionStore
        self.memoryController = memoryController
    }

    @MainActor
    func setRealtimePassiveBackchannelHandler(
        _ handler: (
            @MainActor @Sendable (
                RealtimePassiveBackchannelPresentation
            ) -> Void
        )?
    ) {
        realtimePassiveBackchannelHandler = handler
    }

    convenience init(providerCredentialReader: ProviderCredentialReading) {
        let router = ProviderRouter(credentialReader: providerCredentialReader)
        self.init(
            executionEngine: ExecutionEngine(providerRouter: router),
            providerRouter: router
        )
    }

    private func currentBrainLease(
        session: RuntimeSessionContext,
        route: RuntimeBrainRoute,
        generation: RuntimeBrainGeneration
    ) -> ActiveBrainLease? {
        activeBrainLeaseGate.current(
            residentID: session.residentID,
            runtimeSessionID: session.sessionID.rawValue,
            route: route,
            generation: generation
        )
    }

    private func currentSpeechRouteBrainLease(
        generation: UInt64
    ) -> ActiveBrainLease? {
        guard let sessionContext else { return nil }
        return currentBrainLease(
            session: sessionContext,
            route: .cascadedSpeech,
            generation: .speechRoute(generation)
        )
    }

    private func currentNativeSpeechBrainLease(
        interaction: NativeSpeechInteraction
    ) -> ActiveBrainLease? {
        activeBrainLeaseGate.current(
            residentID: interaction.residentID,
            runtimeSessionID: interaction.sessionID,
            route: .nativeSpeech,
            generation: .nativeInteraction(interaction.id)
        )
    }

    private nonisolated func currentRealtimeBrainLease(
        identity: RealtimeBrainSessionIdentity,
        allowsSettling: Bool = false
    ) -> ActiveBrainLease? {
        guard let lease = activeBrainLeaseGate.current(),
              lease.residentID == identity.residentID,
              lease.runtimeSessionID == identity.runtimeSessionID,
              lease.brainLeaseID == identity.brainLeaseID,
              lease.route == .realtimeResidentBrain,
              lease.routeEpoch == identity.routeEpoch,
              lease.generation
                == .realtimeResidentBrain(identity.generation),
              allowsSettling || lease.state == .active else {
            return nil
        }
        return lease
    }

    private nonisolated static func realtimeBrainIdentity(
        from lease: ActiveBrainLease
    ) -> RealtimeBrainSessionIdentity? {
        guard lease.route == .realtimeResidentBrain,
              case .realtimeResidentBrain(let generation) =
                lease.generation else {
            return nil
        }
        return RealtimeBrainSessionIdentity(
            residentID: lease.residentID,
            runtimeSessionID: lease.runtimeSessionID,
            brainLeaseID: lease.brainLeaseID,
            routeEpoch: lease.routeEpoch,
            generation: generation
        )
    }

    private func canonicalResidentTurn(
        lease: ActiveBrainLease,
        turnID: String,
        responseID: String,
        userInputReference: String,
        residentResponseText: String,
        completionState: CanonicalResidentTurnCompletionState,
        contextRevision: UInt64? = nil,
        providerEventSequence: UInt64? = nil
    ) -> CanonicalResidentTurn {
        CanonicalResidentTurn(
            identity: CanonicalResidentTurnIdentity(
                residentID: lease.residentID,
                runtimeSessionID: lease.runtimeSessionID,
                brainLeaseID: lease.brainLeaseID,
                route: lease.route,
                routeEpoch: lease.routeEpoch,
                generation: lease.generation,
                turnID: turnID,
                responseID: responseID
            ),
            userInputReference: userInputReference,
            residentResponseText: residentResponseText,
            completionState: completionState,
            contextRevision: contextRevision,
            providerEventSequence: providerEventSequence
        )
    }

    private func resetCanonicalTurnCommitState(
        for runtimeSessionID: String?
    ) {
        guard canonicalTurnCommitSessionID != runtimeSessionID else {
            return
        }
        canonicalTurnCommitSessionID = runtimeSessionID
        canonicalResponseCommitClaims.removeAll(keepingCapacity: true)
        canonicalResponseCommitOutcomes.removeAll(keepingCapacity: true)
    }

    @discardableResult
    private func commitCanonicalResidentTurn(
        _ turn: CanonicalResidentTurn,
        lease: ActiveBrainLease,
        session: RuntimeSessionContext,
        lastActivity: String? = nil,
        avatarState: AvatarState? = nil
    ) -> Bool {
        let userInput = turn.userInputReference.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let residentResponse = turn.residentResponseText
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userInput.isEmpty,
              !residentResponse.isEmpty,
              sessionContext == session,
              session.residentID == turn.identity.residentID,
              session.sessionID.rawValue == turn.identity.runtimeSessionID,
              turn.identity.brainLeaseID == lease.brainLeaseID,
              turn.identity.route == lease.route,
              turn.identity.routeEpoch == lease.routeEpoch,
              turn.identity.generation == lease.generation,
              activeBrainLeaseGate.isCurrent(lease) else {
            return false
        }
        resetCanonicalTurnCommitState(
            for: session.sessionID.rawValue
        )
        let responseKey = CanonicalResidentResponseKey(
            residentID: turn.identity.residentID,
            runtimeSessionID: turn.identity.runtimeSessionID,
            turnID: turn.identity.turnID,
            responseID: turn.identity.responseID
        )
        guard canonicalResponseCommitOutcomes[responseKey] == nil,
              !canonicalResponseCommitClaims.contains(responseKey) else {
            return false
        }
        canonicalResponseCommitClaims.insert(responseKey)
        defer {
            canonicalResponseCommitClaims.remove(responseKey)
        }
        let persisted = persistResidentDialogueExchange(
            userInput: userInput,
            residentReply: residentResponse,
            session: session,
            lastActivity: lastActivity,
            avatarState: avatarState
        )
        let outcome: CanonicalResidentTurnCommitOutcome = persisted
            ? .committed : .persistenceFailed
        canonicalResponseCommitOutcomes[responseKey] = outcome
        guard persisted else {
            return false
        }
        realtimeSpeechContextSourceRevision &+= 1
        return true
    }

    private func releaseNativeSpeechBrainLease(
        interactionID: NativeSpeechInteractionID
    ) {
        guard let lease = activeBrainLeaseGate.current(),
              lease.state == .active,
              lease.route == .nativeSpeech,
              lease.generation == .nativeInteraction(interactionID) else {
            return
        }
        activeBrainLeaseGate.release(lease)
    }

    private func settleSpeechRouteProviders(
        generation: UInt64
    ) async -> Bool {
        var settled = true
        do {
            try await executionEngine.closeASR(generation: generation)
        } catch SpeechRouteError.unavailable {
        } catch {
            settled = false
        }
        do {
            try await executionEngine.closeTTS(generation: generation)
        } catch SpeechRouteError.unavailable {
        } catch {
            settled = false
        }
        return settled
    }

    private func settleNativeSpeechProvider(
        interactionID: NativeSpeechInteractionID
    ) async -> Bool {
        do {
            try await executionEngine.closeNativeSpeech(
                interactionID: interactionID
            )
            return true
        } catch NativeSpeechError.unavailable {
            return true
        } catch {
            return false
        }
    }

    private nonisolated static func closeRealtimeResidentBrainProvider(
        identity: RealtimeBrainSessionIdentity,
        executionEngine: ExecutionEngine,
        sessionGate: RuntimeRealtimeBrainSessionGate
    ) async -> RuntimeRealtimeBrainProviderCloseOutcome {
        switch sessionGate.claimClose(identity) {
        case .closed:
            return .closed
        case .invalid:
            return .failed(.invalidIdentity)
        case .wait(let attemptID):
            return await sessionGate.waitForClose(
                attemptID: attemptID
            )
        case .perform(let attemptID, let closeIdentities):
            await sessionGate.waitForProviderOperationsToFinish()
            var ambiguousError: RealtimeResidentBrainError?
            for closeIdentity in closeIdentities {
                do {
                    try await executionEngine
                        .closeRealtimeResidentBrainSession(
                            RealtimeBrainCloseSessionCommand(
                                identity: closeIdentity
                            )
                        )
                } catch RealtimeResidentBrainError.unavailable {
                } catch RealtimeResidentBrainError.invalidIdentity {
                } catch {
                    ambiguousError = realtimeBrainError(error)
                }
            }
            let outcome: RuntimeRealtimeBrainProviderCloseOutcome =
                ambiguousError.map {
                    .failed($0)
                } ?? .closed
            sessionGate.finishClose(
                identity: identity,
                attemptID: attemptID,
                outcome: outcome
            )
            return outcome
        }
    }

    private func beginRuntimeSessionReplacement() {
        resetRuntimeToolState(route: .all)
        guard let lease = activeBrainLeaseGate.current() else { return }
        guard runtimeSessionReplacementCleanupTask == nil else { return }
        let settlingLease: ActiveBrainLease
        if lease.state == .settling {
            settlingLease = lease
        } else {
            guard let lease = activeBrainLeaseGate.beginSettlement(
                for: lease
            ) else { return }
            settlingLease = lease
        }
        let executionEngine = executionEngine
        let activeBrainLeaseGate = activeBrainLeaseGate
        let realtimeBrainSessionGate = realtimeBrainSessionGate
        runtimeSessionReplacementCleanupTask = Task {
            await activeBrainLeaseGate.waitForProviderStartsToFinish(
                for: settlingLease
            )
            let settled: Bool
            switch settlingLease.generation {
            case .speechRoute(let generation):
                var providersSettled = true
                for providerGeneration in [generation, generation &- 1] {
                    try? await executionEngine.cancelASR(
                        generation: providerGeneration
                    )
                    try? await executionEngine.cancelTTS(
                        generation: providerGeneration
                    )
                    do {
                        try await executionEngine.closeASR(
                            generation: providerGeneration
                        )
                    } catch SpeechRouteError.unavailable {
                    } catch {
                        providersSettled = false
                    }
                    do {
                        try await executionEngine.closeTTS(
                            generation: providerGeneration
                        )
                    } catch SpeechRouteError.unavailable {
                    } catch {
                        providersSettled = false
                    }
                }
                settled = providersSettled
            case .nativeInteraction(let interactionID):
                try? await executionEngine.cancelNativeSpeech(
                    interactionID: interactionID,
                    reason: .superseded
                )
                do {
                    try await executionEngine.closeNativeSpeech(
                        interactionID: interactionID
                    )
                    settled = true
                } catch NativeSpeechError.unavailable {
                    settled = true
                } catch {
                    settled = false
                }
            case .realtimeResidentBrain:
                guard let identity = Self.realtimeBrainIdentity(
                    from: settlingLease
                ) else {
                    settled = false
                    break
                }
                settled = await Self.closeRealtimeResidentBrainProvider(
                    identity: identity,
                    executionEngine: executionEngine,
                    sessionGate: realtimeBrainSessionGate
                ) == .closed
            case .textRequest:
                settled = true
            }
            if settled {
                activeBrainLeaseGate.release(settlingLease)
            }
        }
    }

    private func settleActiveTextBrainLease() {
        guard let lease = activeBrainLeaseGate.current(),
              lease.route == .textConversation else {
            return
        }
        let settlingLease: ActiveBrainLease
        if lease.state == .settling {
            settlingLease = lease
        } else {
            guard let settling = activeBrainLeaseGate.beginSettlement(
                for: lease
            ) else {
                return
            }
            settlingLease = settling
        }
        activeBrainLeaseGate.release(settlingLease)
    }

    private func waitForRuntimeSessionReplacementCleanup() async {
        guard let task = runtimeSessionReplacementCleanupTask else { return }
        await task.value
        runtimeSessionReplacementCleanupTask = nil
    }

    #if DEBUG
    func activeBrainLeaseForTesting() -> ActiveBrainLease? {
        activeBrainLeaseGate.current()
    }

    #endif

    private static let realtimeBrainContextScopeOrder:
        [RealtimeBrainContextScope] = [
            .stableResident,
            .dynamicSession,
            .memoryDelta,
            .relationshipDelta
        ]

    private func resetRealtimeBrainRuntimeBridge() {
        terminateRealtimePendingAnswer(reason: "identity_invalidated")
        realtimeBrainContextBridgeState = nil
        realtimeBrainPendingUserInputs.removeAll(keepingCapacity: true)
        realtimeUtteranceConsumedSemanticTurns.removeAll(
            keepingCapacity: true
        )
        realtimeUtteranceTrackedSemanticTurns.removeAll(
            keepingCapacity: true
        )
        resetRealtimeUtteranceCompletionState()
        realtimeUtteranceAcousticAuthorization = nil
        realtimeUtteranceListeningAuthorization = nil
        realtimeUtteranceEligibleAcousticMarker = nil
        resetRealtimeAcousticObservationState()
        realtimeInterruptionEvidenceState = nil
        realtimePlaybackInterruptionTarget = nil
        realtimeConfirmedInterruptionUserTurnHandoff = nil
        #if DEBUG
        realtimeInterruptionTimingDebugSnapshot = nil
        #endif
        realtimeInterruptionTriggerDecisions.removeAll(keepingCapacity: true)
        realtimeInterruptionTriggerDecisionOrder.removeAll(
            keepingCapacity: true
        )
        lastRealtimeGrowthObservationDecisions.removeAll(
            keepingCapacity: true
        )
    }

    private func resetRealtimeUtteranceCompletionState(
        matching identity: RealtimeBrainSessionIdentity? = nil
    ) {
        if identity == nil
            || realtimeUtteranceMissingStopIdentity?.session == identity {
            cancelRealtimeUtteranceMissingStopExpiry()
        }
        if identity == nil
            || realtimeUtteranceCompletionState?.key.session == identity {
            realtimeUtteranceCompletionTask?.cancel()
            realtimeUtteranceCompletionTask = nil
            realtimeUtteranceProviderReconciliationTask?.cancel()
            realtimeUtteranceProviderReconciliationTask = nil
            realtimeUtteranceCompletionToken = nil
            realtimeUtteranceCompletionState = nil
        }
        if identity == nil
            || realtimeUtterancePendingStart?.event.identity.session
                == identity {
            realtimeUtterancePendingStart = nil
        }
        if identity == nil
            || realtimeUtterancePendingResume?.key.session == identity {
            realtimeUtteranceProviderReconciliationTask?.cancel()
            realtimeUtteranceProviderReconciliationTask = nil
            realtimeUtterancePendingResume = nil
        }
    }

    private func resetRealtimeUtteranceAcousticAuthorization(
        matching identity: RealtimeBrainSessionIdentity? = nil
    ) {
        guard let identity else {
            realtimeUtteranceAcousticAuthorization = nil
            realtimeUtteranceListeningAuthorization = nil
            realtimeUtteranceEligibleAcousticMarker = nil
            return
        }
        if realtimeUtteranceAcousticAuthorization?.session == identity {
            realtimeUtteranceAcousticAuthorization = nil
        }
        if realtimeUtteranceListeningAuthorization?.session == identity {
            realtimeUtteranceListeningAuthorization = nil
        }
        if realtimeUtteranceEligibleAcousticMarker?.evidence.identity.session
            == identity {
            realtimeUtteranceEligibleAcousticMarker = nil
        }
    }

    private func resetRealtimeUtteranceCompletionState(
        matching eventIdentity: RealtimeBrainEventIdentity
    ) {
        cancelRealtimeUtteranceMissingStopExpiry(
            matching: eventIdentity
        )
        if let state = realtimeUtteranceCompletionState,
           state.key.session == eventIdentity.session,
           state.key.contextRevision == eventIdentity.contextRevision,
           Self.realtimeUtteranceTurnMatches(
                eventIdentity.turnID,
                logicalTurnID: state.key.turnID,
                sourceTurnIDs: state.sourceTurnIDs
           ) {
            realtimeUtteranceCompletionTask?.cancel()
            realtimeUtteranceCompletionTask = nil
            realtimeUtteranceProviderReconciliationTask?.cancel()
            realtimeUtteranceProviderReconciliationTask = nil
            realtimeUtteranceCompletionToken = nil
            realtimeUtteranceCompletionState = nil
        }
        if let pending = realtimeUtterancePendingStart,
           pending.event.identity.session == eventIdentity.session,
           pending.event.identity.contextRevision
                == eventIdentity.contextRevision,
           Self.realtimeUtteranceTurnMatches(
                eventIdentity.turnID,
                logicalTurnID: pending.event.identity.turnID,
                sourceTurnIDs: pending.sourceTurnIDs
           ) {
            realtimeUtterancePendingStart = nil
        }
        if let pendingResume = realtimeUtterancePendingResume,
           pendingResume.key.session == eventIdentity.session,
           pendingResume.key.contextRevision
                == eventIdentity.contextRevision,
           eventIdentity.turnID == nil
                || eventIdentity.turnID == pendingResume.key.turnID
                || eventIdentity.turnID
                    == pendingResume.event.identity.turnID {
            realtimeUtteranceProviderReconciliationTask?.cancel()
            realtimeUtteranceProviderReconciliationTask = nil
            realtimeUtterancePendingResume = nil
        }
    }

    private func cancelRealtimeUtteranceMissingStopExpiry() {
        realtimeUtteranceMissingStopTask?.cancel()
        realtimeUtteranceMissingStopTask = nil
        realtimeUtteranceMissingStopIdentity = nil
        realtimeUtteranceMissingStopToken = nil
    }

    private func cancelRealtimeUtteranceMissingStopExpiry(
        matching identity: RealtimeBrainEventIdentity
    ) {
        guard let pendingIdentity = realtimeUtteranceMissingStopIdentity,
              pendingIdentity == identity
        else { return }
        cancelRealtimeUtteranceMissingStopExpiry()
    }

    @discardableResult
    private func retireRealtimeUtteranceSemanticKeys(
        _ keys: Set<RealtimeBrainPendingTurnKey>,
        session: RealtimeBrainSessionIdentity,
        contextRevision: UInt64,
        afterCommittedTerminalEvent: Bool = false
    ) -> Bool {
        guard !keys.isEmpty else { return false }
        guard realtimeBrainSessionGate.retireUserActivityTurns(
            Set(keys.map { $0.turnID }),
            session: session,
            contextRevision: contextRevision,
            afterCommittedTerminalEvent: afterCommittedTerminalEvent
        ) else { return false }
        realtimeUtteranceConsumedSemanticTurns.formUnion(keys)
        keys.forEach {
            realtimeBrainPendingUserInputs.removeValue(forKey: $0)
        }
        return true
    }

    private func retireRealtimeUtteranceSemanticTurns(
        matching eventIdentity: RealtimeBrainEventIdentity
    ) {
        var keys: Set<RealtimeBrainPendingTurnKey> = []
        var completionResetIdentity = eventIdentity
        func insert(_ turnID: RealtimeBrainTurnID) {
            keys.insert(RealtimeBrainPendingTurnKey(
                session: eventIdentity.session,
                turnID: turnID,
                contextRevision: eventIdentity.contextRevision
            ))
        }
        if let state = realtimeUtteranceCompletionState,
           state.key.session == eventIdentity.session,
           state.key.contextRevision == eventIdentity.contextRevision,
           Self.realtimeUtteranceTurnMatches(
                eventIdentity.turnID,
                logicalTurnID: state.key.turnID,
                sourceTurnIDs: state.sourceTurnIDs
           ) {
            insert(state.key.turnID)
            state.sourceTurnIDs.forEach(insert)
        }
        if let pending = realtimeUtterancePendingStart,
           pending.event.identity.session == eventIdentity.session,
           pending.event.identity.contextRevision
                == eventIdentity.contextRevision,
           Self.realtimeUtteranceTurnMatches(
                eventIdentity.turnID,
                logicalTurnID: pending.event.identity.turnID,
                sourceTurnIDs: pending.sourceTurnIDs
           ) {
            if let turnID = pending.event.identity.turnID {
                insert(turnID)
            }
            pending.sourceTurnIDs.forEach(insert)
        }
        if let pending = realtimeUtterancePendingResume,
           pending.key.session == eventIdentity.session,
           pending.key.contextRevision == eventIdentity.contextRevision,
           eventIdentity.turnID == nil
                || eventIdentity.turnID == pending.key.turnID
                || eventIdentity.turnID
                    == pending.event.identity.turnID {
            insert(pending.key.turnID)
            if let turnID = pending.event.identity.turnID {
                insert(turnID)
            }
            completionResetIdentity = RealtimeBrainEventIdentity(
                session: pending.key.session,
                turnID: pending.key.turnID,
                responseID: nil,
                contextRevision: pending.key.contextRevision
            )
        }
        if keys.isEmpty, let turnID = eventIdentity.turnID {
            insert(turnID)
        }
        retireRealtimeUtteranceSemanticKeys(
            keys,
            session: eventIdentity.session,
            contextRevision: eventIdentity.contextRevision,
            afterCommittedTerminalEvent: true
        )
        resetRealtimeUtteranceCompletionState(
            matching: completionResetIdentity
        )
    }

    private static func realtimeUtteranceTurnMatches(
        _ turnID: RealtimeBrainTurnID?,
        logicalTurnID: RealtimeBrainTurnID?,
        sourceTurnIDs: Set<RealtimeBrainTurnID>
    ) -> Bool {
        guard let turnID else { return true }
        return logicalTurnID == turnID || sourceTurnIDs.contains(turnID)
    }

    private func realtimeUtteranceCompletionTracksTranscriptFinal(
        _ identity: RealtimeBrainEventIdentity
    ) -> Bool {
        guard let finalTurnID = identity.turnID else { return false }
        if let state = realtimeUtteranceCompletionState,
           state.key.session == identity.session,
           state.key.contextRevision == identity.contextRevision,
           finalTurnID == state.key.turnID
                || state.sourceTurnIDs.contains(finalTurnID) {
            return true
        }
        if let pendingResume = realtimeUtterancePendingResume,
           pendingResume.key.session == identity.session,
           pendingResume.key.contextRevision == identity.contextRevision,
           finalTurnID == pendingResume.key.turnID
                || finalTurnID
                    == pendingResume.event.identity.turnID {
            return true
        }
        guard let pending = realtimeUtterancePendingStart else {
            return false
        }
        return pending.event.identity.session == identity.session
            && pending.event.identity.contextRevision
                == identity.contextRevision
            && (pending.event.identity.turnID == finalTurnID
                || pending.sourceTurnIDs.contains(finalTurnID))
    }

    private func realtimeUtteranceAwaitsProviderSpeechStop(
        _ identity: RealtimeBrainEventIdentity
    ) -> Bool {
        guard let turnID = identity.turnID else { return false }
        if let state = realtimeUtteranceCompletionState,
           state.key.session == identity.session,
           state.key.contextRevision == identity.contextRevision,
           state.phase == .speaking,
           Self.realtimeUtteranceTurnMatches(
               turnID,
               logicalTurnID: state.key.turnID,
               sourceTurnIDs: state.sourceTurnIDs
           ) {
            return true
        }
        if let pending = realtimeUtterancePendingStart,
           pending.event.identity.session == identity.session,
           pending.event.identity.contextRevision
                == identity.contextRevision,
           pending.stoppedEvent == nil,
           Self.realtimeUtteranceTurnMatches(
               turnID,
               logicalTurnID: pending.event.identity.turnID,
               sourceTurnIDs: pending.sourceTurnIDs
           ) {
            return true
        }
        if let pending = realtimeUtterancePendingResume,
           pending.key.session == identity.session,
           pending.key.contextRevision == identity.contextRevision,
           pending.stoppedEvent == nil,
           (pending.key.turnID == turnID
                || pending.event.identity.turnID == turnID) {
            return true
        }
        return false
    }

    @MainActor
    private func scheduleRealtimeUtteranceMissingStopExpiry(
        matching identity: RealtimeBrainEventIdentity
    ) {
        if realtimeUtteranceMissingStopIdentity == identity,
           realtimeUtteranceMissingStopTask != nil {
            return
        }
        cancelRealtimeUtteranceMissingStopExpiry()
        let token = UUID()
        realtimeUtteranceMissingStopIdentity = identity
        realtimeUtteranceMissingStopToken = token
        realtimeUtteranceMissingStopTask = Task {
            @MainActor [weak self] in
            do {
                try await Task.sleep(
                    for: .nanoseconds(Int64(
                        Self.realtimeUtteranceMissingStopExpiryNanoseconds
                    ))
                )
            } catch {
                return
            }
            guard let self,
                  self.realtimeUtteranceMissingStopToken == token,
                  self.realtimeUtteranceMissingStopIdentity == identity else {
                return
            }
            self.realtimeUtteranceMissingStopTask = nil
            self.realtimeUtteranceMissingStopIdentity = nil
            self.realtimeUtteranceMissingStopToken = nil
            guard self.currentRealtimeBrainLease(
                    identity: identity.session
                  ) != nil,
                  self.realtimeBrainSessionGate.isCurrent(identity),
                  self.realtimeUtteranceAwaitsProviderSpeechStop(identity)
            else { return }
            self.retireRealtimeUtteranceSemanticTurns(
                matching: identity
            )
        }
    }

    private func realtimeUtteranceHasTrackingContext(
        _ identity: RealtimeBrainEventIdentity
    ) -> Bool {
        if let state = realtimeUtteranceCompletionState,
           state.key.session == identity.session,
           state.key.contextRevision == identity.contextRevision {
            return true
        }
        if let pendingResume = realtimeUtterancePendingResume,
           pendingResume.key.session == identity.session,
           pendingResume.key.contextRevision == identity.contextRevision {
            return true
        }
        guard let pending = realtimeUtterancePendingStart else {
            return false
        }
        return pending.event.identity.session == identity.session
            && pending.event.identity.contextRevision
                == identity.contextRevision
    }

    @MainActor
    private func claimRealtimeUtteranceAcousticAuthorization(
        for event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64
    ) -> Bool {
        let now = DispatchTime.now().uptimeNanoseconds
        guard let marker = realtimeUtteranceEligibleAcousticMarker else {
            return false
        }
        let acoustic = marker.evidence
        if let state = realtimeUtteranceCompletionState,
           state.key.session == event.identity.session,
           state.key.contextRevision == event.identity.contextRevision,
           state.phase != .speaking,
           acoustic.identity.timestampNanoseconds
                <= state.pauseStartedAtNanoseconds {
            return false
        }
        guard
              acoustic.identity.session == event.identity.session,
              acoustic.identity.contextRevision
                == event.identity.contextRevision,
              marker.receivedAtNanoseconds > 0,
              now >= receivedAtNanoseconds,
              now - receivedAtNanoseconds
                    <= Self.realtimeInterruptionEvidenceWindowNanoseconds,
              now >= marker.receivedAtNanoseconds,
              now - marker.receivedAtNanoseconds
                    <= Self.realtimeInterruptionEvidenceWindowNanoseconds,
              acoustic.identity.timestampNanoseconds
                <= receivedAtNanoseconds,
              receivedAtNanoseconds
                - acoustic.identity.timestampNanoseconds
                    <= Self.realtimeInterruptionEvidenceWindowNanoseconds,
              case .acousticHost(let facts) = acoustic.source,
              facts.nearEndDetected,
              facts.farEndActive,
              facts.sourceGateOpen,
              facts.routeStable,
              facts.inputDeviceAvailable,
              facts.outputDeviceAvailable else {
            return false
        }
        var authorization = realtimeUtteranceAcousticAuthorization
            ?? RealtimeUtteranceAcousticAuthorization(
                session: event.identity.session,
                claimedThroughSequence: 0
            )
        guard authorization.session == event.identity.session,
              acoustic.identity.sequence
                > authorization.claimedThroughSequence else {
            return false
        }
        authorization.claimedThroughSequence = acoustic.identity.sequence
        realtimeUtteranceAcousticAuthorization = authorization
        return true
    }

    @MainActor
    private func claimRealtimeUtteranceListeningAuthorization(
        for event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64,
        allowsAudioAfterEvent: Bool,
        maximumAudioTimestampNanoseconds: UInt64? = nil
    ) -> Bool {
        let now = DispatchTime.now().uptimeNanoseconds
        guard now >= receivedAtNanoseconds,
              now - receivedAtNanoseconds
                <= Self.realtimeInterruptionEvidenceWindowNanoseconds,
              let boundary = realtimeBrainSessionGate
                .acceptedAudioInputBoundary(
                    for: event.identity.session
                ),
              boundary.contextRevision == event.identity.contextRevision,
              boundary.lastUserActivitySequence > 0,
              boundary.lastUserActivityTimestampNanoseconds > 0,
              boundary.lastUserActivityContextRevision
                == event.identity.contextRevision,
              boundary.lastUserActivity.kind == .listeningNearEnd,
              !boundary.lastUserActivity.residentPlaybackActive,
              !boundary.activity.residentPlaybackActive,
              boundary.activity.residentPlaybackSequence
                == boundary.lastUserActivity.residentPlaybackSequence,
              boundary.activity.routeStable,
              boundary.activity.inputDeviceAvailable,
              boundary.activity.outputDeviceAvailable,
              now >= boundary.lastUserActivityTimestampNanoseconds,
              now - boundary.lastUserActivityTimestampNanoseconds
                <= Self.realtimeInterruptionEvidenceWindowNanoseconds else {
            return false
        }
        let audioTimestamp = boundary
            .lastUserActivityTimestampNanoseconds
        if audioTimestamp > receivedAtNanoseconds {
            guard allowsAudioAfterEvent,
                  audioTimestamp - receivedAtNanoseconds
                    <= Self.realtimeInterruptionEvidenceWindowNanoseconds else {
                return false
            }
        } else if receivedAtNanoseconds - audioTimestamp
                    > Self.realtimeInterruptionEvidenceWindowNanoseconds {
            return false
        }
        if let maximumAudioTimestampNanoseconds,
           audioTimestamp > maximumAudioTimestampNanoseconds {
            return false
        }
        var authorization = realtimeUtteranceListeningAuthorization
            ?? RealtimeUtteranceListeningAuthorization(
                session: event.identity.session,
                claimedThroughAudioSequence: 0
            )
        guard authorization.session == event.identity.session,
              boundary.lastUserActivitySequence
                > authorization.claimedThroughAudioSequence else {
            return false
        }
        authorization.claimedThroughAudioSequence =
            boundary.lastUserActivitySequence
        realtimeUtteranceListeningAuthorization = authorization
        return true
    }

    @MainActor
    private func claimRealtimeUtteranceAdmission(
        for event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64,
        allowsListeningAudioAfterEvent: Bool = false,
        maximumListeningAudioTimestampNanoseconds: UInt64? = nil
    ) -> Bool {
        claimRealtimeConfirmedInterruptionUserTurnHandoff(for: event)
            || claimRealtimeUtteranceAcousticAuthorization(
                for: event,
                receivedAtNanoseconds: receivedAtNanoseconds
            ) || claimRealtimeUtteranceListeningAuthorization(
                for: event,
                receivedAtNanoseconds: receivedAtNanoseconds,
                allowsAudioAfterEvent: allowsListeningAudioAfterEvent,
                maximumAudioTimestampNanoseconds:
                    maximumListeningAudioTimestampNanoseconds
            )
    }

    private func claimRealtimeConfirmedInterruptionUserTurnHandoff(
        for event: RealtimeResidentBrainEvent
    ) -> Bool {
        guard case .userSpeechStarted = event.kind else {
            return false
        }
        let handoff = realtimeConfirmedInterruptionUserTurnHandoff
        let disposition: String
        if handoff == nil {
            disposition = "rejected_missing_handoff"
        } else if event.identity.session != handoff?.nextSession {
            disposition = "rejected_session_mismatch"
        } else if event.sequence != 1 {
            disposition = "rejected_sequence_mismatch"
        } else if event.identity.contextRevision
                    != handoff?.contextRevision {
            disposition = "rejected_context_mismatch"
        } else if event.identity.responseID != nil {
            disposition = "rejected_response_identity"
        } else if event.identity.turnID == nil {
            disposition = "rejected_missing_turn"
        } else if let expectedTurnID = handoff?.expectedTurnID,
                  event.identity.turnID != expectedTurnID {
            disposition = "rejected_turn_mismatch"
        } else {
            disposition = "accepted"
        }
        nativeSpeechDiagnosticBuffer?.append(
            NativeSpeechInternalDiagnosticEvent(
                source: .runtime,
                category: "runtime_interruption_handoff_claim",
                routeKind: .realtimeBrain,
                turnGeneration: event.identity.session.generation,
                disposition: disposition,
                wireSequence: event.sequence,
                itemCorrelationHash: event.identity.turnID.map {
                    String($0.rawValue.uuidString.prefix(8))
                }
            )
        )
        guard let handoff,
              event.identity.session == handoff.nextSession else {
            return false
        }
        defer { realtimeConfirmedInterruptionUserTurnHandoff = nil }
        guard event.sequence == 1,
              event.identity.contextRevision == handoff.contextRevision,
              event.identity.responseID == nil,
              let turnID = event.identity.turnID,
              handoff.expectedTurnID.map({ $0 == turnID }) ?? true else {
            return false
        }
        return true
    }

    @MainActor
    private func claimRealtimeUtteranceProviderListeningInterval(
        identity: RealtimeBrainEventIdentity,
        startedAudioBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary?,
        startedAtNanoseconds: UInt64,
        endedAudioBoundary:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary?,
        endedAtNanoseconds: UInt64
    ) -> Bool {
        guard let startedAudioBoundary,
              let endedAudioBoundary,
              startedAudioBoundary.contextRevision
                == identity.contextRevision,
              endedAudioBoundary.contextRevision
                == identity.contextRevision,
              Self.isSafeRealtimeProviderListeningBoundary(
                startedAudioBoundary,
                receivedAtNanoseconds: startedAtNanoseconds
              ),
              Self.isSafeRealtimeProviderListeningBoundary(
                endedAudioBoundary,
                receivedAtNanoseconds: endedAtNanoseconds
              ),
              endedAudioBoundary.sequence >= startedAudioBoundary.sequence,
              endedAudioBoundary.sequence - startedAudioBoundary.sequence
                >= Self
                    .realtimeListeningProviderActivityMinimumFrameAdvance,
              endedAudioBoundary.timestampNanoseconds
                >= startedAudioBoundary.timestampNanoseconds,
              endedAudioBoundary.timestampNanoseconds
                    - startedAudioBoundary.timestampNanoseconds
                >= Self
                    .realtimeListeningProviderActivityMinimumNanoseconds,
              endedAudioBoundary.activity.residentPlaybackSequence
                == startedAudioBoundary.activity.residentPlaybackSequence else {
            return false
        }
        var authorization = realtimeUtteranceListeningAuthorization
            ?? RealtimeUtteranceListeningAuthorization(
                session: identity.session,
                claimedThroughAudioSequence: 0
            )
        guard authorization.session == identity.session,
              endedAudioBoundary.sequence
                > authorization.claimedThroughAudioSequence else {
            return false
        }
        authorization.claimedThroughAudioSequence =
            endedAudioBoundary.sequence
        realtimeUtteranceListeningAuthorization = authorization
        #if DEBUG
        realtimeProviderListeningAuthorizationCount &+= 1
        #endif
        return true
    }

    private static func isSafeRealtimeProviderListeningBoundary(
        _ boundary: RuntimeRealtimeBrainAcceptedAudioInputBoundary,
        receivedAtNanoseconds: UInt64
    ) -> Bool {
        guard boundary.sequence > 0,
              boundary.timestampNanoseconds > 0,
              receivedAtNanoseconds >= boundary.timestampNanoseconds,
              receivedAtNanoseconds - boundary.timestampNanoseconds
                <= realtimeInterruptionEvidenceWindowNanoseconds,
              !boundary.activity.residentPlaybackActive,
              boundary.activity.routeStable,
              boundary.activity.inputDeviceAvailable,
              boundary.activity.outputDeviceAvailable else {
            return false
        }
        guard let lastAudibleTimestamp = boundary.activity
            .lastAudibleResidentRenderTimestampNanoseconds else {
            return true
        }
        return boundary.timestampNanoseconds >= lastAudibleTimestamp
            && boundary.timestampNanoseconds - lastAudibleTimestamp
                >= RealtimeAcousticInterruptionEligibilityGate
                    .residualTailWindowNanoseconds
    }

    @MainActor
    private func claimRealtimeUtteranceProviderListeningAuthorization(
        for pending: RealtimeUtterancePendingStart
    ) -> Bool {
        guard pending.stoppedEvent != nil else { return false }
        return claimRealtimeUtteranceProviderListeningInterval(
            identity: pending.event.identity,
            startedAudioBoundary: pending.startedAudioInputBoundary,
            startedAtNanoseconds: pending.sourceStartedAtNanoseconds > 0
                ? pending.sourceStartedAtNanoseconds
                : pending.receivedAtNanoseconds,
            endedAudioBoundary: pending.stoppedAudioInputBoundary,
            endedAtNanoseconds: pending.stoppedAtNanoseconds
        )
    }

    private func consumeRealtimeUtteranceAcousticAuthorization(
        forActiveState evidence: RealtimeInterruptionEvidence
    ) {
        guard var state = realtimeUtteranceCompletionState,
              state.key.session == evidence.identity.session,
              state.key.contextRevision
                == evidence.identity.contextRevision,
              case .acousticHost(let facts) = evidence.source,
              facts.nearEndDetected,
              facts.farEndActive,
              facts.sourceGateOpen,
              facts.routeStable,
              facts.inputDeviceAvailable,
              facts.outputDeviceAvailable,
              (state.phase == .candidatePause
                && evidence.identity.timestampNanoseconds
                    > state.pauseStartedAtNanoseconds)
                || (state.awaitsResumeAcousticAuthorization
                    && facts.sourceGateEpoch
                        == state.resumeSourceGateEpoch
                    && evidence.identity.timestampNanoseconds
                        > state.resumePauseStartedAtNanoseconds
                    && evidence.identity.timestampNanoseconds
                        <= state.resumeReceivedAtNanoseconds),
              var authorization =
                realtimeUtteranceAcousticAuthorization,
              authorization.session == evidence.identity.session,
              evidence.identity.sequence
                > authorization.claimedThroughSequence else { return }
        authorization.claimedThroughSequence = evidence.identity.sequence
        realtimeUtteranceAcousticAuthorization = authorization
        state.awaitsResumeAcousticAuthorization = false
        realtimeUtteranceCompletionState = state
    }

    private func installRealtimeUtteranceSpeakingState(
        event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64
    ) {
        guard let turnID = event.identity.turnID else { return }
        resetRealtimeUtteranceCompletionState()
        realtimeUtteranceCompletionState =
            RealtimeUtteranceCompletionState(
                key: RealtimeUtteranceCompletionKey(
                    session: event.identity.session,
                    turnID: turnID,
                    contextRevision: event.identity.contextRevision
                ),
                sourceTurnID: turnID,
                sourceTurnIDs: [turnID],
                phase: .speaking,
                speechStartedAtNanoseconds: receivedAtNanoseconds
            )
    }

    @MainActor
    private func beginRealtimeUtterancePause(
        event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64,
        audioSequenceAtStop: UInt64? = nil,
        audioBoundaryAtStop:
            RuntimeRealtimeBrainAcceptedAudioInputBoundary? = nil
    ) {
        let resolvedAudioBoundary = audioBoundaryAtStop
            ?? realtimeBrainSessionGate.acceptedAudioInputBoundary(
                for: event.identity.session
            )
        guard let turnID = event.identity.turnID,
              var state = realtimeUtteranceCompletionState,
              state.key.session == event.identity.session,
              state.key.contextRevision
                == event.identity.contextRevision,
              state.sourceTurnID == turnID,
              state.phase == .speaking,
              let audioSequence = audioSequenceAtStop
                ?? resolvedAudioBoundary?.sequence else { return }
        let token = UUID()
        realtimeUtteranceProviderReconciliationTask?.cancel()
        realtimeUtteranceProviderReconciliationTask = nil
        realtimeUtterancePendingResume = nil
        state.phase = .candidatePause
        state.pauseStartedAtNanoseconds = receivedAtNanoseconds
        state.pauseAudioInputSequence = audioSequence
        state.pauseAudioInputBoundary = resolvedAudioBoundary
        state.stoppedEventSequence = event.sequence
        if !state.awaitsResumeAcousticAuthorization {
            state.resumePauseStartedAtNanoseconds = 0
            state.resumeReceivedAtNanoseconds = 0
            state.resumeSourceGateEpoch = 0
        }
        let completionKey = state.key
        realtimeUtteranceCompletionState = state
        realtimeUtteranceCompletionToken = token
        realtimeUtteranceCompletionTask?.cancel()
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = now >= receivedAtNanoseconds
            ? now - receivedAtNanoseconds : 0
        let remaining = elapsed
            >= Self.realtimeUtteranceCompletionWindowNanoseconds
            ? 0
            : Self.realtimeUtteranceCompletionWindowNanoseconds - elapsed
        guard remaining > 0 else {
            finishRealtimeUtteranceCompletionWindow(
                key: completionKey,
                token: token
            )
            return
        }
        realtimeUtteranceCompletionTask = Task {
            @MainActor [weak self] in
            do {
                try await Task.sleep(
                    for: .nanoseconds(Int64(remaining))
                )
            } catch {
                return
            }
            self?.finishRealtimeUtteranceCompletionWindow(
                key: completionKey,
                token: token
            )
        }
    }

    @MainActor
    private func promotePendingRealtimeUtteranceStartIfEligible(
        matching session: RealtimeBrainSessionIdentity? = nil
    ) {
        guard let pending = realtimeUtterancePendingStart,
              session == nil
                || pending.event.identity.session == session,
              let logicalTurnID = pending.event.identity.turnID,
              currentRealtimeBrainLease(
                identity: pending.event.identity.session
              ) != nil,
              realtimeBrainSessionGate.isCurrent(
                pending.event.identity
              ) else { return }
        let maximumAudioTimestamp = pending.stoppedAtNanoseconds > 0
            ? pending.stoppedAtNanoseconds : nil
        if !claimRealtimeUtteranceAdmission(
                for: pending.event,
                receivedAtNanoseconds: pending.receivedAtNanoseconds,
                allowsListeningAudioAfterEvent: true,
                maximumListeningAudioTimestampNanoseconds:
                    maximumAudioTimestamp
        ) && !claimRealtimeUtteranceProviderListeningAuthorization(
            for: pending
        ) {
            guard let sourceStartEvent = pending.sourceStartEvent,
                  claimRealtimeUtteranceAdmission(
                    for: sourceStartEvent,
                    receivedAtNanoseconds:
                        pending.sourceStartedAtNanoseconds,
                    allowsListeningAudioAfterEvent: true,
                    maximumListeningAudioTimestampNanoseconds:
                        maximumAudioTimestamp
                  ) else { return }
            installRealtimeUtteranceSpeakingState(
                event: sourceStartEvent,
                receivedAtNanoseconds:
                    pending.sourceStartedAtNanoseconds
            )
            if let stoppedEvent = pending.stoppedEvent {
                beginRealtimeUtterancePause(
                    event: stoppedEvent,
                    receivedAtNanoseconds:
                        pending.stoppedAtNanoseconds,
                    audioSequenceAtStop:
                        pending.stoppedAudioInputSequence,
                    audioBoundaryAtStop:
                        pending.stoppedAudioInputBoundary
                )
            }
            return
        }
        installRealtimeUtteranceSpeakingState(
            event: pending.event,
            receivedAtNanoseconds: pending.receivedAtNanoseconds
        )
        if let resumeAfterStoppedEvent = pending.resumeAfterStoppedEvent,
           let sourceStartEvent = pending.sourceStartEvent {
            beginRealtimeUtterancePause(
                event: resumeAfterStoppedEvent,
                receivedAtNanoseconds:
                    pending.resumeAfterStoppedAtNanoseconds,
                audioSequenceAtStop:
                    pending.resumeAfterAudioInputSequence,
                audioBoundaryAtStop:
                    pending.resumeAfterAudioInputBoundary
            )
            realtimeUtterancePendingResume =
                RealtimeUtterancePendingResume(
                    key: RealtimeUtteranceCompletionKey(
                        session: pending.event.identity.session,
                        turnID: logicalTurnID,
                        contextRevision:
                            pending.event.identity.contextRevision
                    ),
                    event: sourceStartEvent,
                    receivedAtNanoseconds:
                        pending.sourceStartedAtNanoseconds,
                    startedAudioInputBoundary:
                        pending.startedAudioInputBoundary,
                    stoppedEvent: pending.stoppedEvent,
                    stoppedAtNanoseconds:
                        pending.stoppedAtNanoseconds,
                    stoppedAudioInputSequence:
                        pending.stoppedAudioInputSequence,
                    stoppedAudioInputBoundary:
                        pending.stoppedAudioInputBoundary
                )
            reconcilePendingRealtimeUtteranceResume()
            scheduleRealtimeProviderListeningReconciliation(
                key: realtimeUtteranceCompletionState?.key
            )
        } else if let stoppedEvent = pending.stoppedEvent {
            beginRealtimeUtterancePause(
                event: stoppedEvent,
                receivedAtNanoseconds: pending.stoppedAtNanoseconds,
                audioSequenceAtStop: pending.stoppedAudioInputSequence,
                audioBoundaryAtStop: pending.stoppedAudioInputBoundary
            )
        }
    }

    @MainActor
    @discardableResult
    private func reconcilePendingRealtimeUtteranceResume(
        matching session: RealtimeBrainSessionIdentity? = nil
    ) -> Bool {
        guard let pending = realtimeUtterancePendingResume,
              session == nil || pending.key.session == session,
              let state = realtimeUtteranceCompletionState,
              state.key == pending.key,
              state.phase == .candidatePause else { return false }
        let resumed = resumeRealtimeUtteranceIfAudioAdvanced(
                event: pending.event,
                receivedAtNanoseconds: pending.receivedAtNanoseconds,
                maximumAudioTimestampNanoseconds:
                    pending.stoppedAtNanoseconds > 0
                        ? pending.stoppedAtNanoseconds : nil
              ) || resumeRealtimeUtteranceIfProviderAudioAdvanced(pending)
        guard resumed else { return false }
        realtimeUtteranceProviderReconciliationTask?.cancel()
        realtimeUtteranceProviderReconciliationTask = nil
        realtimeUtterancePendingResume = nil
        if let stoppedEvent = pending.stoppedEvent {
            beginRealtimeUtterancePause(
                event: stoppedEvent,
                receivedAtNanoseconds: pending.stoppedAtNanoseconds,
                audioSequenceAtStop: pending.stoppedAudioInputSequence,
                audioBoundaryAtStop: pending.stoppedAudioInputBoundary
            )
        }
        return true
    }

    @MainActor
    private func scheduleRealtimeProviderListeningReconciliation(
        key: RealtimeUtteranceCompletionKey?
    ) {
        guard let key,
              realtimeUtterancePendingResume?.key == key else { return }
        realtimeUtteranceProviderReconciliationTask?.cancel()
        realtimeUtteranceProviderReconciliationTask = Task {
            @MainActor [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(
                        for: Self
                            .realtimeListeningProviderReconciliationInterval
                    )
                } catch {
                    return
                }
                guard let self,
                      let state = self.realtimeUtteranceCompletionState,
                      state.key == key,
                      state.phase == .candidatePause else { return }
                let now = DispatchTime.now().uptimeNanoseconds
                guard now >= state.pauseStartedAtNanoseconds,
                      now - state.pauseStartedAtNanoseconds
                        < Self
                            .realtimeUtteranceCompletionWindowNanoseconds else {
                    return
                }
                if self.reconcilePendingRealtimeUtteranceResume() {
                    return
                }
            }
        }
    }

    @MainActor
    private func resumeRealtimeUtteranceIfProviderAudioAdvanced(
        _ pending: RealtimeUtterancePendingResume
    ) -> Bool {
        guard let turnID = pending.event.identity.turnID,
              let state = realtimeUtteranceCompletionState,
              state.key == pending.key,
              state.phase == .candidatePause,
              let pauseAudioBoundary = state.pauseAudioInputBoundary,
              let providerStartBoundary = pending.startedAudioInputBoundary,
              pending.receivedAtNanoseconds >= state.pauseStartedAtNanoseconds,
              pending.receivedAtNanoseconds - state.pauseStartedAtNanoseconds
                < Self.realtimeUtteranceCompletionWindowNanoseconds,
              currentRealtimeBrainLease(
                identity: pending.event.identity.session
              ) != nil,
              realtimeBrainSessionGate.isCurrent(pending.event.identity),
              providerStartBoundary.contextRevision
                == pending.event.identity.contextRevision,
              Self.isSafeRealtimeProviderListeningBoundary(
                providerStartBoundary,
                receivedAtNanoseconds: pending.receivedAtNanoseconds
              ),
              providerStartBoundary.sequence >= pauseAudioBoundary.sequence,
              providerStartBoundary.timestampNanoseconds
                >= pauseAudioBoundary.timestampNanoseconds,
              providerStartBoundary.activity.residentPlaybackSequence
                == pauseAudioBoundary.activity.residentPlaybackSequence else {
            return false
        }
        let endBoundary = pending.stoppedAudioInputBoundary
            ?? realtimeBrainSessionGate.acceptedAudioInputBoundary(
                for: pending.event.identity.session
            )
        let endedAtNanoseconds = pending.stoppedAtNanoseconds > 0
            ? pending.stoppedAtNanoseconds
            : DispatchTime.now().uptimeNanoseconds
        guard claimRealtimeUtteranceProviderListeningInterval(
            identity: pending.event.identity,
            startedAudioBoundary: pauseAudioBoundary,
            startedAtNanoseconds: state.pauseStartedAtNanoseconds,
            endedAudioBoundary: endBoundary,
            endedAtNanoseconds: endedAtNanoseconds
        ) else { return false }
        commitRealtimeUtteranceResume(
            state: state,
            turnID: turnID,
            receivedAtNanoseconds: pending.receivedAtNanoseconds,
            sourceGateEpoch: 0
        )
        return true
    }

    @MainActor
    private func resumeRealtimeUtteranceIfAudioAdvanced(
        event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64,
        maximumAudioTimestampNanoseconds: UInt64? = nil
    ) -> Bool {
        guard let turnID = event.identity.turnID,
              let state = realtimeUtteranceCompletionState,
              state.key.session == event.identity.session,
              state.key.contextRevision
                == event.identity.contextRevision,
              state.phase == .candidatePause,
              currentRealtimeBrainLease(
                identity: event.identity.session
              ) != nil,
              realtimeBrainSessionGate.isCurrent(event.identity),
              let audioBoundary = realtimeBrainSessionGate
                .acceptedAudioInputBoundary(
                    for: event.identity.session
                ),
              audioBoundary.contextRevision
                == event.identity.contextRevision,
              audioBoundary.lastUserActivityContextRevision
                == event.identity.contextRevision,
              audioBoundary.lastUserActivitySequence
                > state.pauseAudioInputSequence,
              audioBoundary.lastUserActivityTimestampNanoseconds
                > state.pauseStartedAtNanoseconds,
              receivedAtNanoseconds >= state.pauseStartedAtNanoseconds,
              receivedAtNanoseconds - state.pauseStartedAtNanoseconds
                < Self.realtimeUtteranceCompletionWindowNanoseconds,
              audioBoundary.lastUserActivityTimestampNanoseconds
                    - state.pauseStartedAtNanoseconds
                < Self.realtimeUtteranceCompletionWindowNanoseconds
              else { return false }
        let audioTimestamp = audioBoundary
            .lastUserActivityTimestampNanoseconds
        let eventAudioDistance = audioTimestamp > receivedAtNanoseconds
            ? audioTimestamp - receivedAtNanoseconds
            : receivedAtNanoseconds - audioTimestamp
        let precedesMaximumTimestamp =
            maximumAudioTimestampNanoseconds.map {
                audioTimestamp <= $0
            } ?? true
        guard eventAudioDistance
                <= Self.realtimeInterruptionEvidenceWindowNanoseconds,
              precedesMaximumTimestamp else { return false }
        let activity = audioBoundary.lastUserActivity
        let requiresInterruptionAuthorization: Bool
        switch activity.kind {
        case .none:
            return false
        case .listeningNearEnd:
            guard !audioBoundary.activity.residentPlaybackActive,
                  audioBoundary.activity.residentPlaybackSequence
                    == activity.residentPlaybackSequence,
                  audioBoundary.activity.routeStable,
                  audioBoundary.activity.inputDeviceAvailable,
                  audioBoundary.activity.outputDeviceAvailable else {
                return false
            }
            requiresInterruptionAuthorization = false
        case .sourceGatedNearEnd:
            guard activity.sourceGateEpoch > 0,
                  audioTimestamp <= receivedAtNanoseconds else {
                return false
            }
            requiresInterruptionAuthorization = true
        }
        commitRealtimeUtteranceResume(
            state: state,
            turnID: turnID,
            receivedAtNanoseconds: receivedAtNanoseconds,
            sourceGateEpoch: requiresInterruptionAuthorization
                ? activity.sourceGateEpoch : 0
        )
        return true
    }

    @MainActor
    private func commitRealtimeUtteranceResume(
        state originalState: RealtimeUtteranceCompletionState,
        turnID: RealtimeBrainTurnID,
        receivedAtNanoseconds: UInt64,
        sourceGateEpoch: UInt64
    ) {
        var state = originalState
        cancelRealtimeUtteranceMissingStopExpiry()
        realtimeUtteranceCompletionTask?.cancel()
        realtimeUtteranceCompletionTask = nil
        realtimeUtteranceCompletionToken = nil
        realtimeUtterancePendingStart = nil
        let pauseStartedAtNanoseconds = state.pauseStartedAtNanoseconds
        state.sourceTurnID = turnID
        state.sourceTurnIDs.insert(turnID)
        state.phase = .speaking
        state.pauseStartedAtNanoseconds = 0
        state.pauseAudioInputSequence = 0
        state.pauseAudioInputBoundary = nil
        state.stoppedEventSequence = 0
        state.resumePauseStartedAtNanoseconds =
            pauseStartedAtNanoseconds
        state.resumeReceivedAtNanoseconds = receivedAtNanoseconds
        state.resumeSourceGateEpoch = sourceGateEpoch
        state.awaitsResumeAcousticAuthorization = sourceGateEpoch > 0
        state.completionCandidate = nil
        realtimeUtteranceCompletionState = state
        #if DEBUG
        realtimeUtteranceResumedPauseCount &+= 1
        #endif
    }

    @MainActor
    private func consumeRealtimeUtteranceActivity(
        _ event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64
    ) {
        guard let turnID = event.identity.turnID,
              event.identity.responseID == nil else { return }
        let key = RealtimeUtteranceCompletionKey(
            session: event.identity.session,
            turnID: turnID,
            contextRevision: event.identity.contextRevision
        )
        realtimeUtteranceTrackedSemanticTurns.insert(
            RealtimeBrainPendingTurnKey(
                session: key.session,
                turnID: turnID,
                contextRevision: key.contextRevision
            )
        )

        switch event.kind {
        case .userSpeechStarted:
            if let state = realtimeUtteranceCompletionState,
               state.key.session == key.session,
               state.key.contextRevision == key.contextRevision {
                if state.phase == .candidatePause {
                    if receivedAtNanoseconds
                            >= state.pauseStartedAtNanoseconds,
                       receivedAtNanoseconds
                            - state.pauseStartedAtNanoseconds
                            < Self
                                .realtimeUtteranceCompletionWindowNanoseconds {
                        let startBoundary = realtimeBrainSessionGate
                            .acceptedAudioInputBoundary(
                                for: event.identity.session
                            )
                        realtimeUtterancePendingResume =
                            RealtimeUtterancePendingResume(
                                key: state.key,
                                event: event,
                                receivedAtNanoseconds:
                                    receivedAtNanoseconds,
                                startedAudioInputBoundary: startBoundary
                            )
                        reconcilePendingRealtimeUtteranceResume()
                        scheduleRealtimeProviderListeningReconciliation(
                            key: state.key
                        )
                        return
                    }
                    if let token = realtimeUtteranceCompletionToken {
                        finishRealtimeUtteranceCompletionWindow(
                            key: state.key,
                            token: token
                        )
                    }
                }
                if state.phase == .speaking {
                    if Self.realtimeUtteranceTurnMatches(
                        turnID,
                        logicalTurnID: state.key.turnID,
                        sourceTurnIDs: state.sourceTurnIDs
                    ) {
                        return
                    }
                }
                if state.phase == .completionCandidate,
                   Self.realtimeUtteranceTurnMatches(
                       turnID,
                       logicalTurnID: state.key.turnID,
                       sourceTurnIDs: state.sourceTurnIDs
                   ) {
                    return
                }
            }
            guard claimRealtimeUtteranceAdmission(
                for: event,
                receivedAtNanoseconds: receivedAtNanoseconds
            ) else {
                if var pending = realtimeUtterancePendingStart,
                   pending.event.identity.session == key.session,
                   pending.event.identity.contextRevision
                        == key.contextRevision {
                    let expiryAnchor = pending.stoppedAtNanoseconds > 0
                        ? pending.stoppedAtNanoseconds
                        : pending.receivedAtNanoseconds
                    if receivedAtNanoseconds >= expiryAnchor,
                       receivedAtNanoseconds - expiryAnchor
                        >= Self.realtimeUtteranceCompletionWindowNanoseconds {
                        var abandonedTurnIDs = pending.sourceTurnIDs
                        if let pendingTurnID =
                            pending.event.identity.turnID {
                            abandonedTurnIDs.insert(pendingTurnID)
                        }
                        if let sourceTurnID =
                            pending.sourceStartEvent?.identity.turnID {
                            abandonedTurnIDs.insert(sourceTurnID)
                        }
                        if let state = realtimeUtteranceCompletionState,
                           state.key.session == key.session,
                           state.key.contextRevision
                                == key.contextRevision {
                            abandonedTurnIDs.remove(state.key.turnID)
                            abandonedTurnIDs.subtract(
                                state.sourceTurnIDs
                            )
                        }
                        abandonedTurnIDs.remove(turnID)
                        retireRealtimeUtteranceSemanticKeys(
                            Set(abandonedTurnIDs.map {
                                RealtimeBrainPendingTurnKey(
                                    session: key.session,
                                    turnID: $0,
                                    contextRevision: key.contextRevision
                                )
                            }),
                            session: key.session,
                            contextRevision: key.contextRevision
                        )
                        let startBoundary = realtimeBrainSessionGate
                            .acceptedAudioInputBoundary(
                                for: event.identity.session
                            )
                        realtimeUtterancePendingStart =
                            RealtimeUtterancePendingStart(
                                event: event,
                                receivedAtNanoseconds:
                                    receivedAtNanoseconds,
                                audioInputSequenceAtStart:
                                    startBoundary?.sequence ?? 0,
                                startedAudioInputBoundary: startBoundary
                            )
                        return
                    }
                    if pending.stoppedEvent != nil {
                        pending.resumeAfterStoppedEvent =
                            pending.stoppedEvent
                        pending.resumeAfterStoppedAtNanoseconds =
                            pending.stoppedAtNanoseconds
                        pending.resumeAfterAudioInputSequence =
                            pending.stoppedAudioInputSequence
                        pending.resumeAfterAudioInputBoundary =
                            pending.stoppedAudioInputBoundary
                        pending.stoppedEvent = nil
                        pending.stoppedAtNanoseconds = 0
                        pending.stoppedAudioInputSequence = 0
                        pending.stoppedAudioInputBoundary = nil
                        pending.sourceStartEvent = event
                        pending.sourceStartedAtNanoseconds =
                            receivedAtNanoseconds
                        let startBoundary = realtimeBrainSessionGate
                            .acceptedAudioInputBoundary(
                                for: event.identity.session
                            )
                        pending.audioInputSequenceAtStart =
                            startBoundary?.sequence ?? 0
                        pending.startedAudioInputBoundary = startBoundary
                        pending.sourceTurnIDs.insert(turnID)
                        realtimeUtterancePendingStart = pending
                        return
                    }
                    if pending.event.identity.turnID == turnID
                        || pending.sourceTurnID == turnID {
                        return
                    }
                    pending.sourceStartEvent = event
                    pending.sourceStartedAtNanoseconds =
                        receivedAtNanoseconds
                    let startBoundary = realtimeBrainSessionGate
                        .acceptedAudioInputBoundary(
                            for: event.identity.session
                        )
                    pending.audioInputSequenceAtStart =
                        startBoundary?.sequence ?? 0
                    pending.startedAudioInputBoundary = startBoundary
                    pending.sourceTurnIDs.insert(turnID)
                    realtimeUtterancePendingStart = pending
                    return
                }
                let startBoundary = realtimeBrainSessionGate
                    .acceptedAudioInputBoundary(
                        for: event.identity.session
                    )
                realtimeUtterancePendingStart =
                    RealtimeUtterancePendingStart(
                        event: event,
                        receivedAtNanoseconds: receivedAtNanoseconds,
                        audioInputSequenceAtStart:
                            startBoundary?.sequence ?? 0,
                        startedAudioInputBoundary: startBoundary
                    )
                return
            }
            installRealtimeUtteranceSpeakingState(
                event: event,
                receivedAtNanoseconds: receivedAtNanoseconds
            )
        case .userSpeechStopped:
            cancelRealtimeUtteranceMissingStopExpiry(
                matching: event.identity
            )
            if var pendingResume = realtimeUtterancePendingResume,
               pendingResume.key.session == key.session,
               pendingResume.key.contextRevision == key.contextRevision,
               pendingResume.event.identity.turnID == turnID,
               pendingResume.stoppedEvent == nil {
                pendingResume.stoppedEvent = event
                pendingResume.stoppedAtNanoseconds =
                    receivedAtNanoseconds
                let boundary = realtimeBrainSessionGate
                    .acceptedAudioInputBoundary(
                        for: event.identity.session
                    )
                pendingResume.stoppedAudioInputSequence =
                    boundary?.sequence ?? 0
                pendingResume.stoppedAudioInputBoundary = boundary
                realtimeUtterancePendingResume = pendingResume
                reconcilePendingRealtimeUtteranceResume(
                    matching: event.identity.session
                )
                return
            }
            if var pending = realtimeUtterancePendingStart,
               pending.event.identity.session == key.session,
               pending.event.identity.contextRevision
                    == key.contextRevision,
               pending.sourceTurnID == turnID,
               pending.stoppedEvent == nil {
                pending.stoppedEvent = event
                pending.stoppedAtNanoseconds = receivedAtNanoseconds
                let boundary = realtimeBrainSessionGate
                    .acceptedAudioInputBoundary(
                        for: event.identity.session
                    )
                pending.stoppedAudioInputSequence = boundary?.sequence ?? 0
                pending.stoppedAudioInputBoundary = boundary
                realtimeUtterancePendingStart = pending
                promotePendingRealtimeUtteranceStartIfEligible(
                    matching: event.identity.session
                )
                return
            }
            beginRealtimeUtterancePause(
                event: event,
                receivedAtNanoseconds: receivedAtNanoseconds
            )
        default:
            return
        }
    }

    @MainActor
    private func finishRealtimeUtteranceCompletionWindow(
        key: RealtimeUtteranceCompletionKey,
        token: UUID
    ) {
        guard realtimeUtteranceCompletionToken == token,
              var state = realtimeUtteranceCompletionState,
              state.key == key,
              state.phase == .candidatePause,
              currentRealtimeBrainLease(identity: key.session) != nil,
              realtimeBrainSessionGate.isCurrent(
                RealtimeBrainEventIdentity(
                    session: key.session,
                    turnID: key.turnID,
                    responseID: nil,
                    contextRevision: key.contextRevision
                )
              ) else {
            if realtimeUtteranceCompletionToken == token {
                resetRealtimeUtteranceCompletionState()
            }
            return
        }
        let completedAt = DispatchTime.now().uptimeNanoseconds
        state.phase = .completionCandidate
        if let pendingResume = realtimeUtterancePendingResume,
           let pendingTurnID = pendingResume.event.identity.turnID,
           !state.sourceTurnIDs.contains(pendingTurnID) {
            let pendingKey = RealtimeBrainPendingTurnKey(
                session: state.key.session,
                turnID: pendingTurnID,
                contextRevision: state.key.contextRevision
            )
            realtimeUtteranceConsumedSemanticTurns.insert(pendingKey)
            realtimeBrainPendingUserInputs.removeValue(forKey: pendingKey)
            _ = realtimeBrainSessionGate.retireUserActivityTurns(
                [pendingTurnID],
                session: state.key.session,
                contextRevision: state.key.contextRevision
            )
        }
        realtimeUtterancePendingResume = nil
        realtimeUtteranceProviderReconciliationTask?.cancel()
        realtimeUtteranceProviderReconciliationTask = nil
        state.completionCandidate = RealtimeUtteranceCompletionCandidate(
            stoppedEventSequence: state.stoppedEventSequence,
            speechStartedAtNanoseconds: state.speechStartedAtNanoseconds,
            pauseStartedAtNanoseconds: state.pauseStartedAtNanoseconds,
            completedAtNanoseconds: completedAt
        )
        realtimeUtteranceCompletionState = state
        realtimeUtteranceCompletionTask = nil
        realtimeUtteranceCompletionToken = nil
        #if DEBUG
        realtimeUtteranceCompletionCandidateCount &+= 1
        #endif
        scheduleRealtimeUtteranceSemanticFusionIfReady()
    }

    @MainActor
    private static func realtimeUserTurnDisposition(
        for transcript: String
    ) -> RealtimeUserTurnDisposition {
        guard !transcript.contains("?"),
              !transcript.contains("？") else {
            return .substantive
        }
        var normalized = transcript
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let trailingPunctuation: Set<Character> = [
            ".", ",", "!", "。", "，", "！"
        ]
        while let last = normalized.last,
              trailingPunctuation.contains(last) {
            normalized.removeLast()
        }
        normalized = normalized.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !normalized.isEmpty else { return .substantive }

        let passiveTranscripts: Set<String> = [
            "嗯", "嗯嗯", "嗯 嗯嗯", "唔", "唔嗯", "哦", "哦哦",
            "mhm", "mm", "mm-hmm", "uh-huh", "uh huh"
        ]
        return passiveTranscripts.contains(normalized)
            ? .passiveBackchannel
            : .substantive
    }

    @MainActor
    private func claimRealtimeUtteranceSemanticFusion()
        -> RealtimeUtteranceSemanticFusionClaim? {
        guard var state = realtimeUtteranceCompletionState,
              state.phase == .completionCandidate,
              state.completionCandidate != nil,
              state.responseAuthorizationToken == nil,
              let lease = currentRealtimeBrainLease(
                identity: state.key.session
              ) else { return nil }
        let semanticInputs: [(
            key: RealtimeBrainPendingTurnKey,
            input: RealtimeBrainPendingUserInput
        )] = state.sourceTurnIDs.compactMap { turnID in
            let key = RealtimeBrainPendingTurnKey(
                session: state.key.session,
                turnID: turnID,
                contextRevision: state.key.contextRevision
            )
            guard let input = realtimeBrainPendingUserInputs[key] else {
                return nil
            }
            return (key, input)
        }.sorted { lhs, rhs in
            lhs.input.event.sequence < rhs.input.event.sequence
        }
        guard semanticInputs.count == state.sourceTurnIDs.count,
              let responseInput = semanticInputs.last else { return nil }
        let transcript = semanticInputs
            .map { $0.input.transcript }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let event = responseInput.input.event
        guard !transcript.isEmpty,
              event.identity.session == state.key.session,
              event.identity.contextRevision == state.key.contextRevision,
              event.identity.responseID == nil,
              let eventTurnID = event.identity.turnID,
              state.sourceTurnIDs.contains(eventTurnID),
              realtimeBrainSessionGate.isCurrent(event.identity) else {
            return nil
        }
        let disposition = Self.realtimeUserTurnDisposition(
            for: transcript
        )
        if disposition == .passiveBackchannel {
            let presentationTurnIDs = state.sourceTurnIDs.union([
                state.key.turnID
            ])
            let semanticKeys = Set(
                presentationTurnIDs.map { turnID in
                    RealtimeBrainPendingTurnKey(
                        session: state.key.session,
                        turnID: turnID,
                        contextRevision: state.key.contextRevision
                    )
                }
            )
            if retireRealtimeUtteranceSemanticKeys(
                semanticKeys,
                session: state.key.session,
                contextRevision: state.key.contextRevision
            ) {
                #if DEBUG
                realtimePassiveBackchannelDispositionCount &+= 1
                realtimeLastCanonicalTranscript = transcript
                realtimeLastUserTurnDisposition = disposition.rawValue
                #endif
                resetRealtimeUtteranceCompletionState(
                    matching: event.identity
                )
                realtimePassiveBackchannelHandler?(
                    RealtimePassiveBackchannelPresentation(
                        session: state.key.session,
                        contextRevision: state.key.contextRevision,
                        turnIDs: presentationTurnIDs
                    )
                )
                realtimePendingAnswer?.command.attempt.setPermitted(true)
                return nil
            }
        }
        #if DEBUG
        realtimeSubstantiveDispositionCount &+= 1
        realtimeLastCanonicalTranscript = transcript
        realtimeLastUserTurnDisposition =
            RealtimeUserTurnDisposition.substantive.rawValue
        #endif
        realtimeBrainPendingUserInputs[responseInput.key] =
            RealtimeBrainPendingUserInput(
                transcript: transcript,
                event: event
            )
        guard let responseAuthorization =
                authorizeRealtimeResidentBrainResponseIfEligible(
                    for: event,
                    sourceTurnIDs: state.sourceTurnIDs
                ) else {
            return nil
        }
        #if DEBUG
        realtimeUtteranceResponseAuthorizationCount &+= 1
        #endif
        let token = UUID()
        state.responseAuthorizationToken = token
        realtimeUtteranceCompletionState = state
        realtimeUtteranceConsumedSemanticTurns.formUnion(
            state.sourceTurnIDs.map { turnID in
                RealtimeBrainPendingTurnKey(
                    session: state.key.session,
                    turnID: turnID,
                    contextRevision: state.key.contextRevision
                )
            }
        )
        return RealtimeUtteranceSemanticFusionClaim(
            completionKey: state.key,
            token: token,
            event: event,
            lease: lease,
            responseAuthorization: responseAuthorization,
            semanticInputKeys: semanticInputs.map { $0.key },
            responseInputKey: responseInput.key
        )
    }

    @MainActor
    private func completeRealtimeUtteranceSemanticFusion(
        _ claim: RealtimeUtteranceSemanticFusionClaim
    ) async -> Bool {
        let created = await performRealtimeResidentBrainResponseCreation(
            claim.responseAuthorization,
            for: claim.event,
            lease: claim.lease,
            logicalTurnID: claim.completionKey.turnID
        )
        for key in claim.semanticInputKeys
        where !created || key != claim.responseInputKey {
            realtimeBrainPendingUserInputs.removeValue(forKey: key)
        }
        if let current = realtimeUtteranceCompletionState,
           current.key == claim.completionKey,
           current.responseAuthorizationToken == claim.token {
            resetRealtimeUtteranceCompletionState()
        }
        return created
    }

    @MainActor
    private func scheduleRealtimeUtteranceSemanticFusionIfReady() {
        guard let claim = claimRealtimeUtteranceSemanticFusion() else {
            return
        }
        Task { @MainActor in
            _ = await self.completeRealtimeUtteranceSemanticFusion(claim)
        }
    }

    private func resetRealtimeAcousticObservationState() {
        realtimeAcousticObservationLedger = nil
        realtimeAcousticObservationTrace.removeAll(keepingCapacity: true)
        realtimeAcousticObservationDroppedRecordCount = 0
    }

    private func latestRealtimeBrainContextInput() -> String {
        recentDialogueMessages(limit: Self.recentDialogueMessageLimit)
            .last(where: { $0.role == "user" })?.text ?? ""
    }

    private func compileRealtimeBrainContextScopes(
        currentUserInput: String,
        includesDynamicContent: Bool
    ) throws -> [RealtimeBrainContextScope: String] {
        guard let session = sessionContext,
              let compiledContext = compiledResidentDialogueContext(
                currentUserInput: currentUserInput
              ) else {
            throw RealtimeResidentBrainError.unavailable
        }
        let snapshot = try realtimeSpeechContextCompiler
            .compileProviderContext(
                context: compiledContext.context,
                residentID: session.residentID,
                runtimeSessionID: session.sessionID.rawValue,
                includesDynamicContent: includesDynamicContent
            )
        guard snapshot.isBound(
            residentID: session.residentID,
            runtimeSessionID: session.sessionID.rawValue
        ) else {
            throw RealtimeResidentBrainError.invalidIdentity
        }
        var grouped = Dictionary(
            uniqueKeysWithValues: Self.realtimeBrainContextScopeOrder.map {
                ($0, [RealtimeSpeechContextSection]())
            }
        )
        for section in snapshot.sections {
            let scope: RealtimeBrainContextScope
            switch section.source {
            case .recentDialogue:
                scope = .dynamicSession
            case .residentLayer(let layer):
                guard RealtimeSpeechContextContract.policy(for: layer)
                    .providerEligible else {
                    continue
                }
                switch layer {
                case .memory:
                    scope = .memoryDelta
                case .relationship:
                    scope = .relationshipDelta
                default:
                    scope = section.scope == .sessionBase
                        ? .stableResident : .dynamicSession
                }
            }
            grouped[scope, default: []].append(section)
        }
        return Dictionary(uniqueKeysWithValues:
            Self.realtimeBrainContextScopeOrder.map { scope in
                let content = grouped[scope, default: []].map {
                    "[\($0.id)]\n\($0.text)"
                }.joined(separator: "\n\n")
                return (scope, content)
            }
        )
    }

    private func realtimeBrainContextUpdateSections(
        scopes: [RealtimeBrainContextScope: String],
        previous: [RealtimeBrainContextScope: String]?
    ) -> [RealtimeBrainContextSection] {
        Self.realtimeBrainContextScopeOrder.compactMap { scope in
            let content = scopes[scope] ?? ""
            guard previous == nil || previous?[scope] != content else {
                return nil
            }
            return RealtimeBrainContextSection(
                scope: scope,
                content: content
            )
        }
    }

    @MainActor
    func startRealtimeResidentBrainSession() async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        let opened = await openRealtimeResidentBrainSession()
        guard case .success(let identity) = opened else { return opened }
        let currentUserInput = latestRealtimeBrainContextInput()
        let scopes: [RealtimeBrainContextScope: String]
        do {
            scopes = try compileRealtimeBrainContextScopes(
                currentUserInput: currentUserInput,
                includesDynamicContent: !currentUserInput
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty
            )
        } catch let error as RealtimeResidentBrainError {
            _ = await closeRealtimeResidentBrainSession(identity: identity)
            return .failure(error)
        } catch {
            _ = await closeRealtimeResidentBrainSession(identity: identity)
            return .failure(.providerFailure)
        }
        let update = RealtimeBrainRuntimeContextUpdate(
            identity: identity,
            kind: .bootstrap,
            contextRevision: 1,
            sections: realtimeBrainContextUpdateSections(
                scopes: scopes,
                previous: nil
            )
        )
        switch await updateRealtimeResidentBrainContext(update) {
        case .failure(let error):
            if currentRealtimeBrainLease(identity: identity) == nil {
                realtimeBrainContextBridgeState = nil
            }
            return .failure(error)
        case .success:
            realtimeBrainContextBridgeState =
                RealtimeBrainContextBridgeState(
                    identity: identity,
                    contextRevision: 1,
                    sectionsByScope: scopes,
                    sourceRevision: realtimeSpeechContextSourceRevision,
                    currentUserInput: currentUserInput
                )
            return .success(identity)
        }
    }

    @MainActor
    func refreshRealtimeResidentBrainContext(
        identity: RealtimeBrainSessionIdentity,
        currentUserInput: String
    ) async -> Result<UInt64, RealtimeResidentBrainError> {
        guard var bridge = realtimeBrainContextBridgeState,
              bridge.identity == identity,
              currentRealtimeBrainLease(identity: identity) != nil else {
            return .failure(.invalidIdentity)
        }
        if bridge.sourceRevision == realtimeSpeechContextSourceRevision,
           bridge.currentUserInput == currentUserInput {
            return .success(bridge.contextRevision)
        }
        let scopes: [RealtimeBrainContextScope: String]
        do {
            scopes = try compileRealtimeBrainContextScopes(
                currentUserInput: currentUserInput,
                includesDynamicContent: !currentUserInput
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty
            )
        } catch let error as RealtimeResidentBrainError {
            return .failure(error)
        } catch {
            return .failure(.providerFailure)
        }
        let changedSections = realtimeBrainContextUpdateSections(
            scopes: scopes,
            previous: bridge.sectionsByScope
        )
        guard !changedSections.isEmpty else {
            bridge.sourceRevision = realtimeSpeechContextSourceRevision
            bridge.currentUserInput = currentUserInput
            realtimeBrainContextBridgeState = bridge
            return .success(bridge.contextRevision)
        }
        let nextRevision = bridge.contextRevision &+ 1
        let update = RealtimeBrainRuntimeContextUpdate(
            identity: identity,
            kind: .delta,
            contextRevision: nextRevision,
            sections: changedSections
        )
        switch await updateRealtimeResidentBrainContext(update) {
        case .failure(let error):
            if currentRealtimeBrainLease(identity: identity) == nil {
                realtimeBrainContextBridgeState = nil
            }
            return .failure(error)
        case .success:
            bridge.contextRevision = nextRevision
            bridge.sectionsByScope = scopes
            bridge.sourceRevision = realtimeSpeechContextSourceRevision
            bridge.currentUserInput = currentUserInput
            realtimeBrainContextBridgeState = bridge
            realtimeBrainPendingUserInputs.removeAll(keepingCapacity: true)
            realtimeUtteranceConsumedSemanticTurns.removeAll(
                keepingCapacity: true
            )
            realtimeUtteranceTrackedSemanticTurns.removeAll(
                keepingCapacity: true
            )
            resetRealtimeUtteranceCompletionState(matching: identity)
            return .success(nextRevision)
        }
    }

    @MainActor
    func openRealtimeResidentBrainSession() async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        await waitForRuntimeSessionReplacementCleanup()
        guard let session = sessionContext,
              currentResidentIdentity?.residentID == session.residentID else {
            return .failure(.unavailable)
        }
        let generation = realtimeBrainGeneration &+ 1
        guard let brainLease = activeBrainLeaseGate.acquire(
            residentID: session.residentID,
            runtimeSessionID: session.sessionID.rawValue,
            route: .realtimeResidentBrain,
            generation: .realtimeResidentBrain(generation)
        ), let identity = Self.realtimeBrainIdentity(
            from: brainLease
        ) else {
            return .failure(.unavailable)
        }
        guard realtimeBrainSessionGate.reserve(identity) else {
            activeBrainLeaseGate.release(brainLease)
            return .failure(.unavailable)
        }
        resetRuntimeToolState(route: .realtimeResidentBrain)
        realtimeBrainGeneration = generation
        realtimeBrainToolResultSequence = 0
        realtimeBrainPendingUserInputs.removeAll(keepingCapacity: true)
        realtimeUtteranceConsumedSemanticTurns.removeAll(
            keepingCapacity: true
        )
        realtimeUtteranceTrackedSemanticTurns.removeAll(
            keepingCapacity: true
        )
        resetRealtimeUtteranceCompletionState()
        resetRealtimeUtteranceAcousticAuthorization()
        resetRealtimeAcousticObservationState()
        realtimeInterruptionEvidenceState = nil
        realtimePlaybackInterruptionTarget = nil
        realtimeConfirmedInterruptionUserTurnHandoff = nil
        #if DEBUG
        realtimeInterruptionTimingDebugSnapshot = nil
        #endif
        realtimeInterruptionTriggerDecisions.removeAll(keepingCapacity: true)
        realtimeInterruptionTriggerDecisionOrder.removeAll(
            keepingCapacity: true
        )
        pendingRealtimeInterruption = nil
        guard activeBrainLeaseGate.beginProviderStart(for: brainLease) else {
            return .failure(.cancelled)
        }
        let startError: RealtimeResidentBrainError?
        do {
            try await executionEngine.openRealtimeResidentBrainSession(
                RealtimeBrainOpenSessionCommand(
                    identity: identity,
                    voiceBinding: .providerDefault(identity: identity),
                    tools: runtimeToolDefinitions.map {
                        RealtimeBrainToolAdvertisement(
                            name: $0.name,
                            description: $0.description,
                            parametersJSON: $0.parametersJSON
                        )
                    }
                )
            )
            startError = nil
        } catch {
            startError = Self.realtimeBrainError(error)
        }
        activeBrainLeaseGate.finishProviderStart(for: brainLease)

        guard activeBrainLeaseGate.isCurrent(brainLease),
              sessionContext == session else {
            return .failure(.cancelled)
        }
        if let startError {
            if await Self.closeRealtimeResidentBrainProvider(
                identity: identity,
                executionEngine: executionEngine,
                sessionGate: realtimeBrainSessionGate
            ) == .closed {
                activeBrainLeaseGate.release(brainLease)
            }
            return .failure(startError)
        }
        guard realtimeBrainSessionGate.activate(identity) else {
            if await Self.closeRealtimeResidentBrainProvider(
                identity: identity,
                executionEngine: executionEngine,
                sessionGate: realtimeBrainSessionGate
            ) == .closed {
                activeBrainLeaseGate.release(brainLease)
            }
            return .failure(.cancelled)
        }
        return .success(identity)
    }

    @MainActor
    func updateRealtimeResidentBrainContext(
        _ update: RealtimeBrainRuntimeContextUpdate
    ) async -> Result<Void, RealtimeResidentBrainError> {
        guard let brainLease = currentRealtimeBrainLease(
            identity: update.identity
        ) else {
            return .failure(.invalidIdentity)
        }
        if let pending = realtimePendingAnswer,
           pending.event.identity.session == update.identity,
           update.contextRevision > pending.event.identity.contextRevision {
            terminateRealtimePendingAnswer(reason: "context_invalidated")
            // Drain the cancelled call before reserving a context operation, so a
            // simultaneous generation transition cannot wait cyclically on it.
            _ = await pending.task?.value
        }
        guard let token = realtimeBrainSessionGate.beginContextUpdate(
            update
        ) else {
            return .failure(.invalidContextRevision)
        }
        do {
            try await executionEngine.updateRealtimeResidentBrainContext(
                update
            )
        } catch {
            let mappedError = Self.realtimeBrainError(error)
            _ = realtimeBrainSessionGate.finishContextUpdate(
                token: token,
                update: update,
                succeeded: false
            )
            await settleFailedRealtimeBrainSession(
                identity: update.identity,
                lease: brainLease
            )
            return .failure(mappedError)
        }
        guard activeBrainLeaseGate.isCurrent(brainLease),
              realtimeBrainSessionGate.finishContextUpdate(
                token: token,
                update: update,
                succeeded: true
              ) else {
            _ = realtimeBrainSessionGate.finishContextUpdate(
                token: token,
                update: update,
                succeeded: false
            )
            return .failure(.cancelled)
        }
        return .success(())
    }

    nonisolated func appendRealtimeResidentBrainAudio(
        _ frame: RealtimeBrainAudioFrame,
        activity: RealtimeBrainLocalAudioActivity = .none
    ) async -> Result<Void, RealtimeResidentBrainError> {
        guard let brainLease = currentRealtimeBrainLease(
            identity: frame.identity
        ) else {
            return .failure(.invalidIdentity)
        }
        var audioStart = realtimeBrainSessionGate.beginAudioInput(
            frame,
            activity: activity
        )
        if audioStart == .contextUpdating {
            // Retain this frame across a short context ACK, never across a
            // generation/lease change. No Provider operation is reserved yet.
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .milliseconds(500))
            #if DEBUG
            await recordRealtimeAudioContextAdmission(frame, disposition: "waiting")
            #endif
            while audioStart == .contextUpdating {
                guard clock.now < deadline else {
                    #if DEBUG
                    await recordRealtimeAudioContextAdmission(frame, disposition: "timeout")
                    #endif
                    return .failure(.operationInFlight)
                }
                do { try await Task.sleep(for: .milliseconds(2)) }
                catch { return .failure(.cancelled) }
                guard activeBrainLeaseGate.isCurrent(brainLease) else {
                    return .failure(.invalidIdentity)
                }
                audioStart = realtimeBrainSessionGate.beginAudioInput(
                    frame,
                    activity: activity
                )
            }
            #if DEBUG
            await recordRealtimeAudioContextAdmission(
                frame,
                disposition: {
                    if case .accepted = audioStart { return "admitted" }
                    return "rejected"
                }()
            )
            #endif
        }
        let token: UUID
        switch audioStart {
        case .accepted(let acceptedToken):
            token = acceptedToken
        case .busy, .contextUpdating:
            return .failure(.operationInFlight)
        case .invalidIdentity:
            return .failure(.invalidIdentity)
        case .invalid:
            return .failure(.invalidAudioFrame)
        }
        guard !Task.isCancelled,
              activeBrainLeaseGate.isCurrent(brainLease) else {
            _ = realtimeBrainSessionGate.finishAudioInput(
                token: token,
                frame: frame,
                activity: activity,
                succeeded: false
            )
            return .failure(.cancelled)
        }
        do {
            try await executionEngine.appendRealtimeResidentBrainAudio(frame)
        } catch {
            let mappedError = Self.realtimeBrainError(error)
            _ = realtimeBrainSessionGate.finishAudioInput(
                token: token,
                frame: frame,
                activity: activity,
                succeeded: false
            )
            await settleFailedRealtimeBrainSession(
                identity: frame.identity,
                lease: brainLease
            )
            return .failure(mappedError)
        }
        guard activeBrainLeaseGate.isCurrent(brainLease),
              realtimeBrainSessionGate.finishAudioInput(
                token: token,
                frame: frame,
                activity: activity,
                succeeded: true
              ) else {
            _ = realtimeBrainSessionGate.finishAudioInput(
                token: token,
                frame: frame,
                activity: activity,
                succeeded: false
            )
            return .failure(.cancelled)
        }
        if activity.kind == .sourceGatedNearEnd {
            await reconcilePendingRealtimeUtteranceActivity(
                matching: frame.identity
            )
        }
        return .success(())
    }

    #if DEBUG
    @MainActor
    private func recordRealtimeAudioContextAdmission(
        _ frame: RealtimeBrainAudioFrame,
        disposition: String
    ) {
        nativeSpeechDiagnosticBuffer?.append(
            NativeSpeechInternalDiagnosticEvent(
                source: .runtime,
                category: "runtime_audio_context_admission",
                routeKind: .realtimeBrain,
                turnGeneration: frame.identity.generation,
                disposition: disposition,
                audioSequence: frame.sequence
            )
        )
    }
    #endif

    nonisolated func confirmRealtimeResidentBrainAcceptedLocalAudioActivity(
        frame: RealtimeBrainAudioFrame,
        activity: RealtimeBrainLocalAudioActivity
    ) async -> Result<Void, RealtimeResidentBrainError> {
        guard activity.kind == .listeningNearEnd,
              let brainLease = currentRealtimeBrainLease(
                identity: frame.identity
              ),
              realtimeBrainSessionGate.isActive(frame.identity) else {
            return .failure(.invalidIdentity)
        }
        guard realtimeBrainSessionGate.confirmListeningAudioInput(
                frame: frame,
                activity: activity
              ),
              activeBrainLeaseGate.isCurrent(brainLease),
              realtimeBrainSessionGate.isActive(frame.identity) else {
            return .failure(.cancelled)
        }
        await reconcilePendingRealtimeUtteranceActivity(
            matching: frame.identity
        )
        return .success(())
    }

    @MainActor
    private func reconcilePendingRealtimeUtteranceActivity(
        matching session: RealtimeBrainSessionIdentity
    ) {
        reconcilePendingRealtimeUtteranceResume(matching: session)
        promotePendingRealtimeUtteranceStartIfEligible(matching: session)
    }

    @MainActor
    func submitRealtimeResidentBrainToolResult(
        _ command: RealtimeBrainToolResultCommand
    ) async -> Result<Void, RealtimeResidentBrainError> {
        guard command.identity.turnID != nil,
              command.identity.responseID != nil,
              command.sequence > 0,
              !command.callID.rawValue.isEmpty,
              let brainLease = currentRealtimeBrainLease(
                identity: command.identity.session
              ), realtimeBrainSessionGate.isCurrent(command.identity) else {
            return .failure(.invalidIdentity)
        }
        guard let token = realtimeBrainSessionGate.beginToolResult(
            command
        ) else {
            return .failure(.invalidIdentity)
        }
        do {
            try await executionEngine.submitRealtimeResidentBrainToolResult(
                command
            )
        } catch {
            let mappedError = Self.realtimeBrainError(error)
            _ = realtimeBrainSessionGate.finishToolResult(
                token: token,
                command: command,
                succeeded: false
            )
            await settleFailedRealtimeBrainSession(
                identity: command.identity.session,
                lease: brainLease
            )
            return .failure(mappedError)
        }
        guard activeBrainLeaseGate.isCurrent(brainLease),
              realtimeBrainSessionGate.finishToolResult(
                token: token,
                command: command,
                succeeded: true
              ) else {
            _ = realtimeBrainSessionGate.finishToolResult(
                token: token,
                command: command,
                succeeded: false
            )
            return .failure(.cancelled)
        }
        return .success(())
    }

    @MainActor
    private func authorizeRealtimeResidentBrainResponseIfEligible(
        for event: RealtimeResidentBrainEvent,
        sourceTurnIDs: Set<RealtimeBrainTurnID>? = nil
    ) -> RealtimeBrainResponseCreateAuthorization? {
        guard let turnID = event.identity.turnID else { return nil }
        let authorizedSourceTurnIDs = sourceTurnIDs ?? [turnID]
        let command = RealtimeBrainCreateResponseCommand(
            identity: event.identity,
            sourceEventSequence: event.sequence
        )
        if let pending = realtimePendingAnswer,
           pending.event.identity.session == event.identity.session,
           pending.event.identity.contextRevision == event.identity.contextRevision,
           pending.event.identity.turnID != turnID,
           realtimeBrainSessionGate.canSupersedeUnsubmittedResponse(
                with: command, sourceTurnIDs: authorizedSourceTurnIDs
           ) {
            terminateRealtimePendingAnswer(reason: "superseded")
        }
        switch realtimeBrainSessionGate.beginResponseCreate(
            command,
            sourceTurnIDs: authorizedSourceTurnIDs
        ) {
        case .accepted(let acceptedToken):
            return .provider(
                command,
                acceptedToken,
                authorizedSourceTurnIDs
            )
        case .droppedOverlap(let turnID):
            realtimeBrainPendingUserInputs.removeValue(
                forKey: RealtimeBrainPendingTurnKey(
                    session: event.identity.session,
                    turnID: turnID,
                    contextRevision: event.identity.contextRevision
                )
            )
            return .completed
        case .alreadyAuthorized:
            return .completed
        case .invalid:
            if let turnID = event.identity.turnID {
                realtimeBrainPendingUserInputs.removeValue(
                    forKey: RealtimeBrainPendingTurnKey(
                        session: event.identity.session,
                        turnID: turnID,
                        contextRevision: event.identity.contextRevision
                    )
                )
            }
            return nil
        }
    }

    @MainActor
    private func performRealtimeResidentBrainResponseCreation(
        _ authorization: RealtimeBrainResponseCreateAuthorization,
        for event: RealtimeResidentBrainEvent,
        lease: ActiveBrainLease,
        logicalTurnID: RealtimeBrainTurnID? = nil
    ) async -> Bool {
        guard case .provider(
            let command,
            let token,
            let sourceTurnIDs
        ) = authorization else {
            return true
        }
        guard activeBrainLeaseGate.isCurrent(lease),
              realtimeBrainSessionGate.claimResponseCreateExecution(
                token: token,
                command: command,
                sourceTurnIDs: sourceTurnIDs
              ) else {
            _ = realtimeBrainSessionGate.finishResponseCreate(
                token: token,
                command: command,
                succeeded: false
            )
            return false
        }
        guard realtimePendingAnswer == nil, let turnID = event.identity.turnID else { return false }
        let pending = RealtimePendingAnswer(
            command: command, token: token, sourceTurnIDs: sourceTurnIDs,
            event: event, lease: lease,
            logicalTurnID: logicalTurnID ?? turnID
        )
        realtimePendingAnswer = pending
        #if DEBUG && APPLE_VP_QWEN38_LAB
            nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                .init("response_authorized", session: command.identity.session, event: command.identity,
                      value: command.sourceEventSequence)
            )
        #endif
        command.attempt.setSubmissionDeadline(pending.deadline)
        let (notices, notice) = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
        command.attempt.onWaiting { notice.yield(true) }
        let previous = realtimePendingAnswerDrain
        pending.task = Task { @MainActor [weak self] in
            _ = await previous?.value
            guard let self else { notice.finish(); return false }
            let result = await self.submitRealtimePendingAnswer(pending, notice: notice)
            notice.yield(result)
            notice.finish()
            return result
        }
        pending.expiryTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(until: pending.deadline, clock: .continuous) }
            catch { return }
            self?.expireRealtimePendingAnswer(id: pending.id, now: .now)
        }
        for await accepted in notices { return accepted }
        return false
    }

    @MainActor
    private func submitRealtimePendingAnswer(
        _ pending: RealtimePendingAnswer,
        notice: AsyncStream<Bool>.Continuation
    ) async -> Bool {
        while realtimePendingAnswer?.id == pending.id,
              !Task.isCancelled, ContinuousClock.now < pending.deadline,
              activeBrainLeaseGate.isCurrent(pending.lease),
              realtimeBrainSessionGate.isCurrent(pending.command.identity) {
            let command = pending.command
            pending.providerCallInFlight = true
            do {
                try await executionEngine.createRealtimeResidentBrainResponse(command)
            } catch let failure as RealtimeBrainResponseAttemptFailure
                where failure.attemptID == command.attempt.id
                    && failure.submission == .notSubmitted
                    && ((failure.reason == .retiredResponseWait
                        && (failure.error == .timedOut || failure.error == .operationInFlight))
                        || (failure.reason == .submissionPermission && failure.error == .cancelled)) {
                pending.providerCallInFlight = false
                guard realtimePendingAnswer?.id == pending.id else {
                    return await finishTerminatedRealtimePendingAnswer(pending, command: command)
                }
                if ContinuousClock.now >= pending.deadline {
                    expireRealtimePendingAnswer(id: pending.id, now: .now)
                    return false
                }
                recordRealtimePendingAnswer(pending, reason: "waiting_not_submitted")
                realtimePendingAnswerPresentation?(command.identity, nil)
                notice.yield(true)
                var changes = command.attempt.changes.makeAsyncIterator()
                while !Task.isCancelled {
                    let state = command.attempt.snapshot()
                    if !state.valid || (state.providerReady && state.permitted) { break }
                    guard await changes.next() != nil else { break }
                }
                guard realtimePendingAnswer?.id == pending.id, !Task.isCancelled,
                      ContinuousClock.now < pending.deadline,
                      activeBrainLeaseGate.isCurrent(pending.lease) else { return false }
                let next = RealtimeBrainCreateResponseCommand(
                    identity: command.identity, sourceEventSequence: command.sourceEventSequence
                )
                guard let nextToken = realtimeBrainSessionGate.continueResponseCreate(
                    token: pending.token, previous: command, next: next, failure: failure
                ) else {
                    terminateRealtimePendingAnswer(reason: "identity_invalidated")
                    return false
                }
                pending.token = nextToken
                pending.command = next
                next.attempt.setSubmissionDeadline(pending.deadline)
                continue
            } catch {
                pending.providerCallInFlight = false
                guard realtimePendingAnswer?.id == pending.id else {
                    return await finishTerminatedRealtimePendingAnswer(pending, command: command)
                }
                terminateRealtimePendingAnswer(reason: "submission_failed")
                await settleFailedRealtimeBrainSession(
                    identity: pending.event.identity.session, lease: pending.lease
                )
                return false
            }
            if realtimePendingAnswer?.id == pending.id, ContinuousClock.now >= pending.deadline {
                expireRealtimePendingAnswer(id: pending.id, now: .now)
            }
            pending.providerCallInFlight = false
            guard realtimePendingAnswer?.id == pending.id else {
                return await finishTerminatedRealtimePendingAnswer(pending, command: command)
            }
            let accepted = realtimeBrainSessionGate.finishResponseCreate(
                token: pending.token, command: command, succeeded: true
            )
            pending.expiryTask?.cancel()
            pending.command.attempt.invalidate()
            realtimePendingAnswer = nil
            recordRealtimePendingAnswer(pending, reason: accepted ? "submitted" : "identity_invalidated")
            #if DEBUG && APPLE_VP_QWEN38_LAB
                nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                    .init("response_submission", session: command.identity.session, event: command.identity,
                          outcome: accepted ? "accepted" : "invalidated")
                )
            #endif
            return accepted
        }
        if realtimePendingAnswer?.id == pending.id {
            if ContinuousClock.now >= pending.deadline {
                expireRealtimePendingAnswer(id: pending.id, now: .now)
            } else {
                terminateRealtimePendingAnswer(reason: "identity_invalidated")
            }
        }
        return false
    }

    private func terminateRealtimePendingAnswer(reason: String) {
        guard let pending = realtimePendingAnswer else { return }
        realtimePendingAnswer = nil
        pending.command.attempt.invalidate()
        pending.expiryTask?.cancel()
        pending.task?.cancel()
        realtimePendingAnswerDrain = pending.task
        if pending.providerCallInFlight {
            _ = realtimeBrainSessionGate.revokeResponseCreate(token: pending.token, command: pending.command)
        } else {
            _ = realtimeBrainSessionGate.finishResponseCreate(
                token: pending.token, command: pending.command, succeeded: false
            )
        }
        _ = realtimeBrainSessionGate.retireUserActivityTurns(
            pending.sourceTurnIDs, session: pending.event.identity.session,
            contextRevision: pending.event.identity.contextRevision
        )
        for turnID in pending.sourceTurnIDs {
            realtimeBrainPendingUserInputs.removeValue(forKey: RealtimeBrainPendingTurnKey(
                session: pending.event.identity.session, turnID: turnID,
                contextRevision: pending.event.identity.contextRevision
            ))
        }
        recordRealtimePendingAnswer(pending, reason: reason)
    }

    @MainActor
    private func expireRealtimePendingAnswer(id: UUID, now: ContinuousClock.Instant) {
        guard let pending = realtimePendingAnswer, pending.id == id,
              now >= pending.deadline else { return }
        // This lock is also held by beginSubmission: expiry either prevents the write,
        // or observes a possibly submitted attempt which requires Runtime isolation.
        let submission = pending.command.attempt.invalidate()
        if submission != .notSubmitted {
            pending.needsFailureSettlement = realtimeBrainSessionGate.fenceFailedResponse(pending.command.identity)
        }
        terminateRealtimePendingAnswer(reason: "expired")
        if submission == .notSubmitted {
            realtimePendingAnswerPresentation?(pending.event.identity, .timedOut)
        }
    }

    private func finishTerminatedRealtimePendingAnswer(
        _ pending: RealtimePendingAnswer, command: RealtimeBrainCreateResponseCommand
    ) async -> Bool {
        _ = realtimeBrainSessionGate.finishResponseCreate(
            token: pending.token, command: command, succeeded: false
        )
        if pending.needsFailureSettlement {
            pending.needsFailureSettlement = false
            await settleFailedRealtimeBrainSession(identity: command.identity.session, lease: pending.lease)
        }
        return false
    }

    private func recordRealtimePendingAnswer(_ pending: RealtimePendingAnswer, reason: String) {
        nativeSpeechDiagnosticBuffer?.append(NativeSpeechInternalDiagnosticEvent(
            source: .runtime, category: "runtime_pending_answer", routeKind: .realtimeBrain,
            turnGeneration: pending.event.identity.session.generation, disposition: reason
        ))
    }

    @MainActor
    func setRealtimePendingAnswerPresentationHandler(
        _ handler: (@MainActor @Sendable (RealtimeBrainEventIdentity, RealtimeResidentBrainError?) -> Void)?
    ) {
        realtimePendingAnswerPresentation = handler
    }

    @MainActor
    private func createRealtimeResidentBrainResponseIfEligible(
        for event: RealtimeResidentBrainEvent,
        lease: ActiveBrainLease
    ) async -> Bool {
        guard let authorization =
                authorizeRealtimeResidentBrainResponseIfEligible(
                    for: event
                ) else {
            return false
        }
        return await performRealtimeResidentBrainResponseCreation(
            authorization,
            for: event,
            lease: lease
        )
    }

    @MainActor
    private func cancelRealtimeResidentBrainGeneration(
        identity: RealtimeBrainSessionIdentity,
        reason: RealtimeBrainCancellationReason
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        switch beginRealtimeBrainGenerationTransition(from: identity) {
        case .failure(let error):
            return .failure(error)
        case .success(let transition):
            return await finishRealtimeBrainGenerationCancellation(
                transition,
                reason: reason
            )
        }
    }

    @MainActor
    private func interruptRealtimeResidentBrain(
        identity: RealtimeBrainSessionIdentity,
        reason: RealtimeBrainInterruptReason
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        switch beginRealtimeBrainGenerationTransition(from: identity) {
        case .failure(let error):
            return .failure(error)
        case .success(let transition):
            return await finishRealtimeBrainGenerationInterruption(
                transition,
                reason: reason
            )
        }
    }

    #if DEBUG
    @MainActor
    func cancelRealtimeResidentBrainGenerationForTesting(
        identity: RealtimeBrainSessionIdentity,
        reason: RealtimeBrainCancellationReason
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        await cancelRealtimeResidentBrainGeneration(
            identity: identity,
            reason: reason
        )
    }

    @MainActor
    func interruptRealtimeResidentBrainForTesting(
        identity: RealtimeBrainSessionIdentity,
        reason: RealtimeBrainInterruptReason
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        await interruptRealtimeResidentBrain(
            identity: identity,
            reason: reason
        )
    }
    #endif

    @MainActor
    private func beginRealtimeBrainGenerationTransition(
        from identity: RealtimeBrainSessionIdentity
    ) -> Result<
        RealtimeBrainGenerationTransition,
        RealtimeResidentBrainError
    > {
        guard let brainLease = currentRealtimeBrainLease(
            identity: identity
        ), realtimeBrainSessionGate.isActive(identity) else {
            return .failure(.invalidIdentity)
        }
        let nextIdentity = RealtimeBrainSessionIdentity(
            residentID: identity.residentID,
            runtimeSessionID: identity.runtimeSessionID,
            brainLeaseID: identity.brainLeaseID,
            routeEpoch: identity.routeEpoch,
            generation: realtimeBrainGeneration &+ 1
        )
        guard let transitionToken = realtimeBrainSessionGate
            .beginGenerationTransition(
                from: identity,
                to: nextIdentity
            ) else {
            return .failure(.cancelled)
        }
        if realtimePlaybackInterruptionTarget?.session == identity {
            realtimePlaybackInterruptionTarget = nil
            realtimeInterruptionEvidenceState = nil
        }
        resetRuntimeToolState(route: .realtimeResidentBrain)
        resetRealtimeUtteranceCompletionState(matching: identity)
        resetRealtimeUtteranceAcousticAuthorization(matching: identity)
        terminateRealtimePendingAnswer(reason: "generation_invalidated")
        realtimeConfirmedInterruptionUserTurnHandoff = nil
        return .success(RealtimeBrainGenerationTransition(
            identity: identity,
            lease: brainLease,
            nextIdentity: nextIdentity,
            token: transitionToken
        ))
    }

    @MainActor
    private func finishRealtimeBrainGenerationCancellation(
        _ transition: RealtimeBrainGenerationTransition,
        reason: RealtimeBrainCancellationReason
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        await realtimeBrainSessionGate.waitForProviderOperationsToFinish(
            excludingGenerationTransition: transition.token
        )
        do {
            try await executionEngine.cancelRealtimeResidentBrainGeneration(
                RealtimeBrainCancelGenerationCommand(
                    identity: transition.identity,
                    nextGeneration: transition.nextIdentity.generation,
                    reason: reason
                )
            )
        } catch {
            return await failRealtimeBrainGenerationTransition(
                transition,
                error: error
            )
        }
        return advanceRealtimeBrainGeneration(
            from: transition.identity,
            lease: transition.lease,
            to: transition.nextIdentity,
            transitionToken: transition.token
        )
    }

    @MainActor
    private func finishRealtimeBrainGenerationInterruption(
        _ transition: RealtimeBrainGenerationTransition,
        reason: RealtimeBrainInterruptReason
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        await realtimeBrainSessionGate.waitForProviderOperationsToFinish(
            excludingGenerationTransition: transition.token
        )
        do {
            try await executionEngine.interruptRealtimeResidentBrain(
                RealtimeBrainInterruptCommand(
                    identity: transition.identity,
                    nextGeneration: transition.nextIdentity.generation,
                    reason: reason
                )
            )
        } catch {
            return await failRealtimeBrainGenerationTransition(
                transition,
                error: error
            )
        }
        return advanceRealtimeBrainGeneration(
            from: transition.identity,
            lease: transition.lease,
            to: transition.nextIdentity,
            transitionToken: transition.token
        )
    }

    @MainActor
    private func failRealtimeBrainGenerationTransition(
        _ transition: RealtimeBrainGenerationTransition,
        error: Error
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        let mappedError = Self.realtimeBrainError(error)
        realtimeBrainSessionGate.cancelGenerationTransition(
            token: transition.token
        )
        if realtimeConfirmedInterruptionUserTurnHandoff?.nextSession
            == transition.nextIdentity {
            realtimeConfirmedInterruptionUserTurnHandoff = nil
        }
        await settleFailedRealtimeBrainSession(
            identity: transition.identity,
            lease: transition.lease
        )
        return .failure(mappedError)
    }

    @MainActor
    func observeRealtimeResidentBrainAcoustics(
        _ observation: RealtimeAcousticObservation
    ) -> RealtimeAcousticObservationDisposition {
        let disposition = acceptRealtimeAcousticObservation(
            observation,
            receivedAtNanoseconds: DispatchTime.now().uptimeNanoseconds,
            allowExactReplay: false
        )
        if disposition == .observed {
            reconcilePendingRealtimeUtteranceResume(
                matching: observation.identity.session
            )
        }
        return disposition
    }

    @MainActor
    private func acceptRealtimeAcousticObservation(
        _ observation: RealtimeAcousticObservation,
        receivedAtNanoseconds receivedAt: UInt64,
        allowExactReplay: Bool
    ) -> RealtimeAcousticObservationDisposition {
        let identity = observation.identity
        guard currentRealtimeBrainLease(identity: identity.session) != nil,
              realtimeBrainSessionGate.isActive(identity.session) else {
            return .ignored(.staleIdentity)
        }
        guard identity.captureGeneration > 0,
              identity.sequence > 0,
              identity.timestampNanoseconds > 0,
              identity.timestampNanoseconds <= receivedAt,
              receivedAt - identity.timestampNanoseconds
                <= Self.realtimeAcousticObservationFreshnessNanoseconds,
              Self.realtimeAcousticMetricsAreValid(
                  observation.metrics,
                  observationTimestampNanoseconds:
                      identity.timestampNanoseconds
              ),
              RealtimeAcousticClassifier.classify(
                  metrics: observation.metrics,
                  observationTimestampNanoseconds:
                      identity.timestampNanoseconds
              ) == observation.classification else {
            let disposition = RealtimeAcousticObservationDisposition
                .ignored(.invalidObservation)
            appendRealtimeAcousticObservationTrace(
                observation,
                disposition: disposition,
                receivedAtNanoseconds: receivedAt
            )
            return disposition
        }

        var ledger = realtimeAcousticObservationLedger
            ?? RealtimeAcousticObservationLedger(
                session: identity.session,
                captureGeneration: identity.captureGeneration,
                lastSequence: 0,
                lastTimestampNanoseconds: 0,
                lastObservation: nil
            )
        guard ledger.session == identity.session,
              ledger.captureGeneration == identity.captureGeneration else {
            return .ignored(.staleIdentity)
        }
        let disposition: RealtimeAcousticObservationDisposition
        if identity.sequence == ledger.lastSequence {
            if allowExactReplay,
               ledger.lastObservation == observation {
                return .observed
            }
            disposition = .ignored(.duplicateObservation)
        } else if identity.sequence < ledger.lastSequence
                    || identity.timestampNanoseconds
                        < ledger.lastTimestampNanoseconds {
            disposition = .ignored(.staleObservation)
        } else {
            ledger.lastSequence = identity.sequence
            ledger.lastTimestampNanoseconds = identity.timestampNanoseconds
            ledger.lastObservation = observation
            realtimeAcousticObservationLedger = ledger
            disposition = .observed
        }
        appendRealtimeAcousticObservationTrace(
            observation,
            disposition: disposition,
            receivedAtNanoseconds: receivedAt
        )
        return disposition
    }

    private func appendRealtimeAcousticObservationTrace(
        _ observation: RealtimeAcousticObservation,
        disposition: RealtimeAcousticObservationDisposition,
        receivedAtNanoseconds: UInt64
    ) {
        if realtimeAcousticObservationTrace.count
            == Self.realtimeAcousticObservationCapacity {
            realtimeAcousticObservationTrace.removeFirst()
            realtimeAcousticObservationDroppedRecordCount &+= 1
        }
        realtimeAcousticObservationTrace.append(
            RealtimeAcousticObservationTraceRecord(
                observation: observation,
                disposition: disposition,
                receivedAtNanoseconds: receivedAtNanoseconds
            )
        )
    }

    private static func realtimeAcousticMetricsAreValid(
        _ metrics: RealtimeAcousticMetrics,
        observationTimestampNanoseconds: UInt64
    ) -> Bool {
        let nonnegativeValues = [
            metrics.renderReferenceRMS,
            metrics.rawCaptureRMS,
            metrics.aecOutputRMS,
            metrics.linearAECOutputRMS
        ]
        guard nonnegativeValues.allSatisfy({ value in
            value.map { $0.isFinite && $0 >= 0 } ?? true
        }) else { return false }
        let correlations = [
            metrics.renderCaptureCorrelation,
            metrics.residualRenderCorrelation,
            metrics.linearRenderCorrelation
        ]
        guard correlations.allSatisfy({ value in
            value.map { $0.isFinite && (0 ... 1).contains($0) } ?? true
        }),
        [metrics.erlDecibels, metrics.erleDecibels].allSatisfy({ value in
            value.map { $0.isFinite } ?? true
        }),
        (!metrics.residentPlaybackActive
            || metrics.residentPlaybackSequence > 0),
        metrics.lastAudibleResidentRenderTimestampNanoseconds.map({
            $0 > 0 && $0 <= observationTimestampNanoseconds
        }) ?? true,
        metrics.captureTimestampNanoseconds.map({ $0 > 0 }) ?? true,
        metrics.renderTimestampNanoseconds.map({ $0 > 0 }) ?? true,
        metrics.sourceAlignmentDelayMilliseconds.map({ $0 >= 0 }) ?? true,
        metrics.estimatedDelayMilliseconds.map({ $0 >= 0 }) ?? true else {
            return false
        }
        return true
    }

    #if DEBUG
    @MainActor
    func realtimeAcousticObservationDebugSnapshot()
        -> RealtimeAcousticObservationDebugSnapshot {
        RealtimeAcousticObservationDebugSnapshot(
            capacity: Self.realtimeAcousticObservationCapacity,
            records: realtimeAcousticObservationTrace,
            droppedRecordCount:
                realtimeAcousticObservationDroppedRecordCount,
            activeSession: realtimeAcousticObservationLedger?.session,
            lastSequence:
                realtimeAcousticObservationLedger?.lastSequence ?? 0
        )
    }

    @MainActor
    func realtimeInterruptionEvidenceDebugSnapshot()
        -> RealtimeInterruptionEvidenceDebugSnapshot {
        let state = realtimeInterruptionEvidenceState
        return RealtimeInterruptionEvidenceDebugSnapshot(
            session: state?.session,
            playbackTarget: realtimePlaybackInterruptionTarget,
            hasAcousticEvidence: state?.acoustic != nil,
            hasSemanticEvidence: state?.semantic != nil,
            lastAcousticSequence: state?.lastAcousticSequence ?? 0,
            lastAcousticTimestampNanoseconds:
                state?.lastAcousticTimestamp ?? 0,
            acousticReceivedAtNanoseconds:
                state?.acousticReceivedAtNanoseconds ?? 0
        )
    }

    @MainActor
    func realtimeInterruptionTimingForTesting()
        -> RealtimeInterruptionTimingDebugSnapshot? {
        realtimeInterruptionTimingDebugSnapshot
    }

    @MainActor
    func realtimeUtteranceCompletionDebugSnapshot()
        -> RealtimeUtteranceCompletionDebugSnapshot {
        let state = realtimeUtteranceCompletionState
        let phase: RealtimeUtteranceCompletionDebugPhase
        switch state?.phase {
        case nil:
            phase = .idle
        case .speaking:
            phase = .speaking
        case .candidatePause:
            phase = .candidatePause
        case .completionCandidate:
            phase = .completionCandidate
        }
        return RealtimeUtteranceCompletionDebugSnapshot(
            phase: phase,
            session: state?.key.session,
            turnID: state?.key.turnID,
            sourceTurnID: state?.sourceTurnID,
            contextRevision: state?.key.contextRevision,
            completionWindowNanoseconds:
                Self.realtimeUtteranceCompletionWindowNanoseconds,
            speechStartedAtNanoseconds:
                state?.completionCandidate?
                    .speechStartedAtNanoseconds
                    ?? state?.speechStartedAtNanoseconds
                    ?? 0,
            pauseStartedAtNanoseconds:
                state?.completionCandidate?
                    .pauseStartedAtNanoseconds
                    ?? state?.pauseStartedAtNanoseconds
                    ?? 0,
            stoppedEventSequence:
                state?.completionCandidate?.stoppedEventSequence
                    ?? state?.stoppedEventSequence
                    ?? 0,
            completionCandidateAtNanoseconds:
                state?.completionCandidate?.completedAtNanoseconds ?? 0,
            completionCandidateCount:
                realtimeUtteranceCompletionCandidateCount,
            resumedPauseCount: realtimeUtteranceResumedPauseCount,
            claimedAcousticSequence:
                realtimeUtteranceAcousticAuthorization?
                    .claimedThroughSequence ?? 0,
            claimedListeningAudioSequence:
                realtimeUtteranceListeningAuthorization?
                    .claimedThroughAudioSequence ?? 0,
            providerListeningAuthorizationCount:
                realtimeProviderListeningAuthorizationCount,
            responseAuthorizationCount:
                realtimeUtteranceResponseAuthorizationCount,
            pendingStartTurnID:
                realtimeUtterancePendingStart?.event.identity.turnID,
            pendingStartAtNanoseconds:
                realtimeUtterancePendingStart?.receivedAtNanoseconds ?? 0
        )
    }

    @MainActor
    static func realtimeUserTurnDispositionForTesting(
        _ transcript: String
    ) -> String {
        realtimeUserTurnDisposition(for: transcript).rawValue
    }

    @MainActor
    func realtimeUserTurnDispositionDebugSnapshot()
        -> RealtimeUserTurnDispositionDebugSnapshot {
        RealtimeUserTurnDispositionDebugSnapshot(
            passiveBackchannelCount:
                realtimePassiveBackchannelDispositionCount,
            substantiveCount: realtimeSubstantiveDispositionCount,
            lastCanonicalTranscript: realtimeLastCanonicalTranscript,
            lastDisposition: realtimeLastUserTurnDisposition
        )
    }

    @MainActor
    func realtimeUtteranceCompletionTracksTranscriptFinalForTesting(
        _ identity: RealtimeBrainEventIdentity
    ) -> Bool {
        realtimeUtteranceCompletionTracksTranscriptFinal(identity)
    }

    @MainActor
    func realtimePendingUserInputForTesting(
        _ identity: RealtimeBrainEventIdentity
    ) -> String? {
        guard let turnID = identity.turnID else { return nil }
        return realtimeBrainPendingUserInputs[
            RealtimeBrainPendingTurnKey(
                session: identity.session,
                turnID: turnID,
                contextRevision: identity.contextRevision
            )
        ]?.transcript
    }

    @MainActor
    func realtimePendingAnswerForTesting() -> (
        id: UUID, attemptID: UUID, turnID: RealtimeBrainTurnID?,
        deadline: ContinuousClock.Instant, state: RealtimeBrainResponseAttempt.State
    )? {
        guard let pending = realtimePendingAnswer else { return nil }
        return (pending.id, pending.command.attempt.id, pending.event.identity.turnID,
                pending.deadline, pending.command.attempt.snapshot())
    }

    @MainActor
    func expireRealtimePendingAnswerForTesting(id: UUID, now: ContinuousClock.Instant) {
        expireRealtimePendingAnswer(id: id, now: now)
    }

    func realtimeProviderOperationsForTesting() -> (operations: Int, waiters: Int) {
        realtimeBrainSessionGate.providerOperationsForTesting()
    }

    func waitForRealtimePendingAnswerDrainForTesting() async {
        _ = await realtimePendingAnswerDrain?.value
    }
    #endif

    @MainActor
    func registerRealtimeResidentBrainPlaybackTarget(
        _ identity: RealtimeBrainEventIdentity
    ) -> Result<Void, RealtimeResidentBrainError> {
        guard currentRealtimeBrainLease(identity: identity.session) != nil,
              realtimeBrainSessionGate.isActive(identity.session),
              identity.turnID != nil,
              identity.responseID != nil,
              realtimeBrainSessionGate.isActiveInterruptionTarget(identity)
        else {
            return .failure(.invalidIdentity)
        }
        if let current = realtimePlaybackInterruptionTarget {
            return current == identity
                ? .success(()) : .failure(.invalidIdentity)
        }
        realtimeInterruptionEvidenceState = nil
        realtimePlaybackInterruptionTarget = identity
        return .success(())
    }

    @MainActor
    @discardableResult
    func settleRealtimeResidentBrainPlaybackTarget(
        _ identity: RealtimeBrainEventIdentity
    ) -> Bool {
        guard realtimePlaybackInterruptionTarget == identity else {
            return false
        }
        realtimePlaybackInterruptionTarget = nil
        return true
    }

    @MainActor
    func submitRealtimeResidentBrainEligibleAcousticEvidence(
        observation: RealtimeAcousticObservation,
        evidence: RealtimeInterruptionEvidence
    ) async -> Result<
        RealtimeInterruptionDecision,
        RealtimeResidentBrainError
    > {
        let receivedAt = DispatchTime.now().uptimeNanoseconds
        let observationIdentity = observation.identity
        let sourceAssessment = observation.metrics.sourceAssessment
        let hasNearEndAssessment = sourceAssessment == .nearEndSpeech
            || sourceAssessment == .doubleTalk
        let sourceGateSeparatesNearEnd = observation.metrics.sourceGateOpen
            && observation.metrics.sourceGateEpoch > 0
            && sourceAssessment == .doubleTalk
        guard case .acousticHost(let facts) = evidence.source,
              observationIdentity.session == evidence.identity.session,
              observationIdentity.sequence == evidence.identity.sequence,
              observationIdentity.timestampNanoseconds
                == evidence.identity.timestampNanoseconds,
              observation.classification == .nearEndCandidate,
              observation.metrics.residentPlaybackActive,
              observation.metrics.residentPlaybackSequence > 0,
              observation.metrics.sourceGateOpen,
              hasNearEndAssessment,
              facts.nearEndDetected,
              facts.farEndActive
                == observation.metrics.residentPlaybackActive,
              facts.sourceGateOpen == observation.metrics.sourceGateOpen,
              facts.sourceGateEpoch == observation.metrics.sourceGateEpoch,
              observation.metrics.sourceGateOpen,
              observation.metrics.sourceGateEpoch > 0,
              facts.renderReferenceConfidence
                == ((observation.metrics.sourceAlignmentLocked
                    || observation.metrics
                        .renderCaptureIsolationEstablished
                    || sourceGateSeparatesNearEnd) ? 1 : 0),
              facts.routeStable == observation.metrics.routeStable,
              facts.inputDeviceAvailable
                == observation.metrics.inputDeviceAvailable,
              facts.outputDeviceAvailable
                == observation.metrics.outputDeviceAvailable else {
            return .success(.ignored(.invalidEvidence))
        }
        switch acceptRealtimeAcousticObservation(
            observation,
            receivedAtNanoseconds: receivedAt,
            allowExactReplay: true
        ) {
        case .observed:
            break
        case .ignored(.invalidObservation):
            return .success(.ignored(.invalidEvidence))
        case .ignored(.staleIdentity):
            return .success(.ignored(.staleIdentity))
        case .ignored(.staleObservation):
            return .success(.ignored(.staleEvidence))
        case .ignored(.duplicateObservation):
            return .success(.ignored(.duplicateEvidence))
        }
        let decision = consumeRealtimeResidentBrainInterruptionEvidence(
            evidence,
            receivedAtNanoseconds: receivedAt
        )
        if case .success(.observed) = decision {
            realtimeUtteranceEligibleAcousticMarker =
                RealtimeUtteranceEligibleAcousticMarker(
                    evidence: evidence,
                    receivedAtNanoseconds: receivedAt
                )
            consumeRealtimeUtteranceAcousticAuthorization(
                forActiveState: evidence
            )
            reconcilePendingRealtimeUtteranceResume(
                matching: evidence.identity.session
            )
            promotePendingRealtimeUtteranceStartIfEligible()
        }
        return decision
    }

    #if DEBUG
    @MainActor
    func submitRealtimeResidentBrainAcousticEvidenceForTesting(
        _ evidence: RealtimeInterruptionEvidence
    ) async -> Result<
        RealtimeInterruptionDecision,
        RealtimeResidentBrainError
    > {
        guard case .acousticHost = evidence.source else {
            return .success(.ignored(.invalidEvidence))
        }
        return consumeRealtimeResidentBrainInterruptionEvidence(
            evidence,
            receivedAtNanoseconds: DispatchTime.now().uptimeNanoseconds
        )
    }
    #endif

    @MainActor
    func claimRealtimeResidentBrainInterruptionDecision(
        for event: RealtimeResidentBrainEvent
    ) async -> Result<
        RealtimeInterruptionDecision,
        RealtimeResidentBrainError
    > {
        guard let key = Self.realtimeInterruptionTriggerKey(for: event),
              let decision = realtimeInterruptionTriggerDecisions
                .removeValue(forKey: key) else {
            return .success(.ignored(.staleEvidence))
        }
        realtimeInterruptionTriggerDecisionOrder.removeAll { $0 == key }
        return decision
    }

    @MainActor
    func completeRealtimeResidentBrainInterruption(
        _ decision: RealtimeConfirmedInterruption
    ) async -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        guard let pendingRealtimeInterruption,
              pendingRealtimeInterruption.decision == decision else {
            return .failure(.invalidIdentity)
        }
        return await pendingRealtimeInterruption.task.value
    }

    #if DEBUG && APPLE_VP_QWEN38_LAB
    private var appleVPQwen38LabUsesModelVAD = false

    @MainActor
    func enableAppleVPQwen38LabModelVAD() {
        appleVPQwen38LabUsesModelVAD = true
    }
    #endif

    @MainActor
    private func consumeRealtimeResidentBrainInterruptionEvidence(
        _ evidence: RealtimeInterruptionEvidence,
        receivedAtNanoseconds: UInt64
    ) -> Result<
        RealtimeInterruptionDecision,
        RealtimeResidentBrainError
    > {
        let session = evidence.identity.session
        guard currentRealtimeBrainLease(identity: session) != nil,
              realtimeBrainSessionGate.isActive(session) else {
            return .success(.ignored(.staleIdentity))
        }
        guard evidence.identity.sequence > 0,
              evidence.identity.timestampNanoseconds > 0,
              evidence.identity.timestampNanoseconds <= receivedAtNanoseconds,
              receivedAtNanoseconds
                - evidence.identity.timestampNanoseconds
                <= Self.realtimeInterruptionEvidenceWindowNanoseconds else {
            return .success(.ignored(.invalidEvidence))
        }
        let targetIdentity = RealtimeBrainEventIdentity(
            session: session,
            turnID: evidence.identity.turnID,
            responseID: evidence.identity.responseID,
            contextRevision: evidence.identity.contextRevision
        )
        guard realtimeBrainSessionGate.isActiveInterruptionTarget(
                  targetIdentity
              ) || realtimePlaybackInterruptionTarget == targetIdentity else {
            return .success(.ignored(.staleEvidence))
        }

        var state = realtimeInterruptionEvidenceState
            ?? RealtimeInterruptionEvidenceState(session: session)
        guard state.session == session else {
            return .success(.ignored(.staleIdentity))
        }

        switch evidence.source {
        case .acousticHost(let facts):
            guard facts.renderReferenceConfidence.isFinite,
                  facts.renderReferenceConfidence > 0,
                  facts.renderReferenceConfidence <= 1 else {
                return .success(.ignored(.invalidEvidence))
            }
            if evidence.identity.sequence == state.lastAcousticSequence {
                return .success(.ignored(.duplicateEvidence))
            }
            guard evidence.identity.sequence > state.lastAcousticSequence,
                  evidence.identity.timestampNanoseconds
                    >= state.lastAcousticTimestamp else {
                return .success(.ignored(.staleEvidence))
            }
            state.acoustic = evidence
            state.acousticReceivedAtNanoseconds = receivedAtNanoseconds
            state.lastAcousticSequence = evidence.identity.sequence
            state.lastAcousticTimestamp =
                evidence.identity.timestampNanoseconds
        case .realtimeBrain(let facts):
            guard evidence.identity.turnID != nil,
                  evidence.identity.responseID != nil,
                  !facts.reason.trimmingCharacters(
                    in: .whitespacesAndNewlines
                  ).isEmpty else {
                return .success(.ignored(.invalidEvidence))
            }
            if evidence.identity.sequence == state.lastSemanticSequence {
                return .success(.ignored(.duplicateEvidence))
            }
            guard evidence.identity.sequence > state.lastSemanticSequence,
                  evidence.identity.timestampNanoseconds
                    >= state.lastSemanticTimestamp else {
                return .success(.ignored(.staleEvidence))
            }
            state.semantic = evidence
            state.semanticReceivedAtNanoseconds = receivedAtNanoseconds
            state.lastSemanticSequence = evidence.identity.sequence
            state.lastSemanticTimestamp =
                evidence.identity.timestampNanoseconds
        }
        realtimeInterruptionEvidenceState = state

        guard let semantic = state.semantic,
              let turnID = semantic.identity.turnID,
              let responseID = semantic.identity.responseID else {
            return .success(.observed)
        }
        #if DEBUG && APPLE_VP_QWEN38_LAB
        let requiresAcousticEvidence = !appleVPQwen38LabUsesModelVAD
        #else
        let requiresAcousticEvidence = true
        #endif
        if requiresAcousticEvidence {
            guard let acoustic = state.acoustic,
                  acoustic.identity.turnID == semantic.identity.turnID,
                  acoustic.identity.responseID == semantic.identity.responseID,
                  acoustic.identity.contextRevision == semantic.identity.contextRevision,
                  Self.timestampsAreCorrelated(
                    acoustic.identity.timestampNanoseconds, semantic.identity.timestampNanoseconds
                  ),
                  Self.timestampsAreCorrelated(
                    state.acousticReceivedAtNanoseconds, state.semanticReceivedAtNanoseconds
                  ),
                  case .acousticHost(let acousticFacts) = acoustic.source,
                  acousticFacts.nearEndDetected,
                  acousticFacts.farEndActive,
                  acousticFacts.sourceGateOpen,
                  acousticFacts.routeStable,
                  acousticFacts.inputDeviceAvailable,
                  acousticFacts.outputDeviceAvailable else {
                return .success(.observed)
            }
        }

        realtimeInterruptionEvidenceState = nil
        let transition: RealtimeBrainGenerationTransition
        switch beginRealtimeBrainGenerationTransition(from: session) {
        case .failure(let error):
            return .failure(error)
        case .success(let value):
            transition = value
        }
        realtimeConfirmedInterruptionUserTurnHandoff =
            RealtimeConfirmedInterruptionUserTurnHandoff(
                interruptedSession: session,
                nextSession: transition.nextIdentity,
                contextRevision: semantic.identity.contextRevision,
                expectedTurnID: nil
            )
        let confirmedAt = DispatchTime.now().uptimeNanoseconds
        let decision = RealtimeConfirmedInterruption(
            decisionID: UUID(),
            interruptedIdentity: session,
            nextIdentity: transition.nextIdentity,
            turnID: turnID,
            responseID: responseID,
            hostCommand: .clearPlayback,
            confirmedAtNanoseconds: confirmedAt
        )
        let task = Task { @MainActor [weak self] in
            guard let self else {
                return Result<
                    RealtimeBrainSessionIdentity,
                    RealtimeResidentBrainError
                >.failure(.unavailable)
            }
            return await self.finishRealtimeBrainGenerationInterruption(
                transition,
                reason: .runtimeDecision
            )
        }
        pendingRealtimeInterruption = PendingRealtimeInterruption(
            decision: decision,
            task: task
        )
        #if DEBUG
        realtimeInterruptionTimingDebugSnapshot =
            RealtimeInterruptionTimingDebugSnapshot(
                decisionID: decision.decisionID,
                interruptedIdentity: decision.interruptedIdentity,
                confirmedAtNanoseconds: confirmedAt
            )
        #endif
        return .success(.confirmed(decision))
    }

    private static func timestampsAreCorrelated(
        _ lhs: UInt64,
        _ rhs: UInt64
    ) -> Bool {
        let delta = lhs >= rhs ? lhs - rhs : rhs - lhs
        return delta <= realtimeInterruptionEvidenceWindowNanoseconds
    }

    private static func realtimeSemanticIngressTimestamp(
        for event: RealtimeResidentBrainEvent,
        deliveredAtNanoseconds: UInt64
    ) -> UInt64? {
        let ingress = event.ingressTimestampNanoseconds
            ?? deliveredAtNanoseconds
        guard ingress > 0,
              ingress <= deliveredAtNanoseconds,
              deliveredAtNanoseconds - ingress
                <= realtimeInterruptionEvidenceWindowNanoseconds else {
            return nil
        }
        return ingress
    }

    @MainActor
    private func consumeRealtimeUserSpeechStartedInterruptionEvidence(
        _ event: RealtimeResidentBrainEvent,
        receivedAtNanoseconds: UInt64
    ) -> Result<RealtimeInterruptionDecision, RealtimeResidentBrainError> {
        // Active responses still require the Provider proposal. Speech activity
        // only bridges Provider-terminal output that remains physically audible.
        guard case .userSpeechStarted = event.kind,
              event.identity.turnID != nil,
              event.identity.responseID == nil,
              let target = realtimePlaybackInterruptionTarget,
              target.session == event.identity.session,
              target.turnID != nil,
              target.responseID != nil,
              !realtimeBrainSessionGate.isActiveInterruptionTarget(target)
        else {
            return .success(.ignored(.staleEvidence))
        }
        guard let ingress = Self.realtimeSemanticIngressTimestamp(
            for: event,
            deliveredAtNanoseconds: receivedAtNanoseconds
        ) else {
            return .success(.ignored(.invalidEvidence))
        }
        // Context/presentation queues must not shift the semantic observation
        // relative to acoustic evidence. Queue age is independently bounded.
        return consumeRealtimeResidentBrainInterruptionEvidence(
            RealtimeInterruptionEvidence(
                identity: RealtimeInterruptionEvidenceIdentity(
                    session: target.session,
                    turnID: target.turnID,
                    responseID: target.responseID,
                    contextRevision: target.contextRevision,
                    sequence: event.sequence,
                    timestampNanoseconds: ingress
                ),
                source: .realtimeBrain(
                    RealtimeInterruptionSemanticFacts(
                        reason: "provider_user_speech_started_during_physical_playback"
                    )
                )
            ),
            receivedAtNanoseconds: ingress
        )
    }

    @MainActor
    func receiveRealtimeResidentBrainEvent(
        session identity: RealtimeBrainSessionIdentity
    ) async throws -> RealtimeBrainEventDisposition {
        let receiveStart = realtimeBrainSessionGate.beginReceiving(identity)
        switch receiveStart {
        case .rejected(let disposition):
            return disposition
        case .buffered(let event):
            guard let brainLease = currentRealtimeBrainLease(
                identity: identity
            ) else {
                recordRealtimeTranscriptFinalDiagnostic(
                    event,
                    category: "runtime_user_transcript_final_disposition",
                    disposition: "rejected_stale_before_finish"
                )
                return .rejectedStale
            }
            recordRealtimeTranscriptFinalDiagnostic(
                event,
                category: "runtime_user_transcript_final_received",
                disposition: "buffered"
            )
            let result = await finishRealtimeResidentBrainEvent(
                .accepted(event),
                identity: identity,
                lease: brainLease
            )
            #if DEBUG && APPLE_VP_QWEN38_LAB
                recordNativeVoiceAcceptanceDisposition(event, result)
            #endif
            recordRealtimeTranscriptFinalDiagnostic(
                event,
                category: "runtime_user_transcript_final_disposition",
                disposition: Self.realtimeBrainEventDispositionName(result)
            )
            return result
        case .provider:
            break
        }
        guard case .provider(let token) = receiveStart,
              let brainLease = currentRealtimeBrainLease(
                identity: identity
              ) else {
            return .rejectedStale
        }
        let event: RealtimeResidentBrainEvent
        do {
            event = try await executionEngine
                .receiveRealtimeResidentBrainEvent(session: identity)
        } catch let proposal as RealtimeBrainInputRecoveryRequired {
            do {
                guard activeBrainLeaseGate.isCurrent(brainLease),
                      proposal.identity.session == identity,
                      realtimeBrainSessionGate.canRecoverInput(proposal.identity) else {
                    throw RealtimeResidentBrainError.invalidIdentity
                }
                let scopes = try compileRealtimeBrainContextScopes(
                    currentUserInput: "", includesDynamicContent: true
                )
                try await executionEngine.recoverRealtimeResidentBrainInput(
                    RealtimeBrainRecoverInputCommand(
                        identity: proposal.identity,
                        sections: realtimeBrainContextUpdateSections(scopes: scopes, previous: nil)
                    )
                )
                guard activeBrainLeaseGate.isCurrent(brainLease),
                      realtimeBrainSessionGate.isCurrent(proposal.identity) else {
                    throw RealtimeResidentBrainError.cancelled
                }
                realtimeBrainContextBridgeState = RealtimeBrainContextBridgeState(
                    identity: identity, contextRevision: proposal.identity.contextRevision,
                    sectionsByScope: scopes, sourceRevision: realtimeSpeechContextSourceRevision,
                    currentUserInput: ""
                )
                realtimeBrainSessionGate.cancelReceiving(token: token)
                return try await receiveRealtimeResidentBrainEvent(session: identity)
            } catch {
                realtimeBrainSessionGate.cancelReceiving(token: token)
                await settleFailedRealtimeBrainSession(identity: identity, lease: brainLease)
                throw Self.realtimeBrainError(error)
            }
        } catch {
            realtimeBrainSessionGate.cancelReceiving(token: token)
            await settleFailedRealtimeBrainSession(
                identity: identity,
                lease: brainLease
            )
            throw Self.realtimeBrainError(error)
        }
        recordRealtimeTranscriptFinalDiagnostic(
            event,
            category: "runtime_user_transcript_final_received",
            disposition: "provider_returned"
        )
        guard activeBrainLeaseGate.isCurrent(brainLease) else {
            realtimeBrainSessionGate.cancelReceiving(token: token)
            let result: RealtimeBrainEventDisposition =
                realtimeBrainSessionGate.isClosed(identity)
                ? .rejectedClosed : .rejectedStale
            #if DEBUG && APPLE_VP_QWEN38_LAB
                recordNativeVoiceAcceptanceDisposition(event, result)
            #endif
            recordRealtimeTranscriptFinalDiagnostic(
                event,
                category: "runtime_user_transcript_final_disposition",
                disposition: Self.realtimeBrainEventDispositionName(result)
            )
            return result
        }
        let disposition = realtimeBrainSessionGate.accept(
            event,
            expected: identity,
            token: token
        )
        let result = await finishRealtimeResidentBrainEvent(
            disposition,
            identity: identity,
            lease: brainLease
        )
        #if DEBUG && APPLE_VP_QWEN38_LAB
            recordNativeVoiceAcceptanceDisposition(event, result)
        #endif
        recordRealtimeTranscriptFinalDiagnostic(
            event,
            category: "runtime_user_transcript_final_disposition",
            disposition: Self.realtimeBrainEventDispositionName(result)
        )
        return result
    }

    @MainActor
    private func recordRealtimeTranscriptFinalDiagnostic(
        _ event: RealtimeResidentBrainEvent,
        category: String,
        disposition: String
    ) {
        guard case .userTranscriptFinal = event.kind else { return }
        nativeSpeechDiagnosticBuffer?.append(
            NativeSpeechInternalDiagnosticEvent(
                source: .runtime,
                category: category,
                routeKind: .realtimeBrain,
                turnGeneration: event.identity.session.generation,
                disposition: disposition,
                wireSequence: event.sequence,
                itemCorrelationHash: event.identity.turnID.map {
                    String($0.rawValue.uuidString.prefix(8))
                }
            )
        )
    }

    #if DEBUG && APPLE_VP_QWEN38_LAB
    @MainActor
    private func recordNativeVoiceAcceptanceDisposition(
        _ event: RealtimeResidentBrainEvent, _ disposition: RealtimeBrainEventDisposition
    ) {
        let kind: String
        switch event.kind {
        case .userSpeechStarted: kind = "speech_started"
        case .userSpeechStopped: kind = "speech_stopped"
        case .userTranscriptFinal: kind = "user_turn"
        case .residentAudioDelta: kind = "audio"
        case .residentSpeakingStopped: kind = "eos"
        case .residentTextFinal, .residentTextDelta: kind = "text"
        case .residentSemanticFinal: kind = "semantic"
        case .toolCall: kind = "tool"
        case .interruptionProposed: kind = "proposal"
        default: return
        }
        let reported: String
        let outcome: String?
        switch disposition {
        case .accepted:
            guard ["speech_started", "speech_stopped", "user_turn"].contains(kind) else { return }
            reported = kind
            outcome = nil
        case .rejectedStale, .rejectedClosed, .rejectedDuplicate:
            reported = "old_rejected"
            outcome = "runtime_" + kind + "_" + Self.realtimeBrainEventDispositionName(disposition)
        default:
            reported = "event_not_accepted"
            outcome = kind + "_" + Self.realtimeBrainEventDispositionName(disposition)
        }
        nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
            .init(reported, session: event.identity.session, event: event.identity, outcome: outcome,
                  value: event.sequence)
        )
    }
    #endif

    private static func realtimeBrainEventDispositionName(
        _ disposition: RealtimeBrainEventDisposition
    ) -> String {
        switch disposition {
        case .accepted: "accepted"
        case .rejectedStale: "rejected_stale"
        case .rejectedDuplicate: "rejected_duplicate"
        case .rejectedOutOfOrder: "rejected_out_of_order"
        case .rejectedBufferOverflow: "rejected_buffer_overflow"
        case .deferredOutOfOrder: "deferred_out_of_order"
        case .rejectedClosed: "rejected_closed"
        case .rejectedInvalidIdentity: "rejected_invalid_identity"
        case .rejectedInvalidEvent: "rejected_invalid_event"
        case .rejectedContextTransition: "rejected_context_transition"
        case .rejectedReceiveInFlight: "rejected_receive_in_flight"
        }
    }

    @MainActor
    func closeRealtimeResidentBrainSession(
        identity: RealtimeBrainSessionIdentity
    ) async -> Result<Void, RealtimeResidentBrainError> {
        if realtimePendingAnswer?.event.identity.session == identity {
            terminateRealtimePendingAnswer(reason: "stopped")
        }
        if let handoff = realtimeConfirmedInterruptionUserTurnHandoff,
           handoff.interruptedSession == identity
            || handoff.nextSession == identity {
            realtimeConfirmedInterruptionUserTurnHandoff = nil
        }
        if realtimePlaybackInterruptionTarget?.session == identity {
            realtimePlaybackInterruptionTarget = nil
            realtimeInterruptionEvidenceState = nil
        }
        if realtimeBrainSessionGate.isClosed(identity) {
            return .success(())
        }
        resetRealtimeUtteranceCompletionState(matching: identity)
        resetRealtimeUtteranceAcousticAuthorization(matching: identity)
        if let pendingRealtimeInterruption,
           pendingRealtimeInterruption.decision.interruptedIdentity == identity
                || pendingRealtimeInterruption.decision.nextIdentity
                    == identity {
            let result = await pendingRealtimeInterruption.task.value
            if self.pendingRealtimeInterruption?.decision
                == pendingRealtimeInterruption.decision {
                self.pendingRealtimeInterruption = nil
            }
            switch result {
            case .failure:
                let interruptedIdentity = pendingRealtimeInterruption
                    .decision.interruptedIdentity
                if realtimeBrainSessionGate.isClosed(interruptedIdentity) {
                    return .success(())
                }
                return await closeRealtimeResidentBrainSession(
                    identity: interruptedIdentity
                )
            case .success(let nextIdentity):
                return await closeRealtimeResidentBrainSession(
                    identity: nextIdentity
                )
            }
        }
        guard let brainLease = currentRealtimeBrainLease(
            identity: identity,
            allowsSettling: true
        ) else {
            return .failure(.invalidIdentity)
        }
        let terminalLease: ActiveBrainLease
        if brainLease.state == .settling {
            terminalLease = brainLease
        } else {
            guard let settling = activeBrainLeaseGate.beginSettlement(
                for: brainLease
            ) else {
                return .failure(.invalidIdentity)
            }
            terminalLease = settling
        }
        resetRuntimeToolState(route: .realtimeResidentBrain)
        await activeBrainLeaseGate.waitForProviderStartsToFinish(
            for: terminalLease
        )
        let outcome = await Self.closeRealtimeResidentBrainProvider(
            identity: identity,
            executionEngine: executionEngine,
            sessionGate: realtimeBrainSessionGate
        )
        guard outcome == .closed else {
            if case .failed(let error) = outcome {
                return .failure(error)
            }
            return .failure(.transportFailure)
        }
        activeBrainLeaseGate.release(terminalLease)
        resetRealtimeAcousticObservationState()
        if realtimeBrainContextBridgeState?.identity == identity {
            resetRealtimeBrainRuntimeBridge()
        }
        return .success(())
    }

    @MainActor
    private func finishRealtimeResidentBrainEvent(
        _ disposition: RealtimeBrainEventDisposition,
        identity: RealtimeBrainSessionIdentity,
        lease: ActiveBrainLease
    ) async -> RealtimeBrainEventDisposition {
        if disposition == .rejectedBufferOverflow {
            await settleFailedRealtimeBrainSession(
                identity: identity,
                lease: lease
            )
            return disposition
        }
        guard case .accepted(let event) = disposition else {
            return disposition
        }
        switch event.kind {
        case .userSpeechStarted:
            let receivedAt = DispatchTime.now().uptimeNanoseconds
            consumeRealtimeUtteranceActivity(
                event,
                receivedAtNanoseconds: receivedAt
            )
            recordRealtimeInterruptionTriggerDecision(
                consumeRealtimeUserSpeechStartedInterruptionEvidence(
                    event,
                    receivedAtNanoseconds: receivedAt
                ),
                for: event
            )
            return disposition
        case .userSpeechStopped:
            consumeRealtimeUtteranceActivity(
                event,
                receivedAtNanoseconds:
                    DispatchTime.now().uptimeNanoseconds
            )
            return disposition
        case .userTranscriptFinal(let transcript):
            guard let turnID = event.identity.turnID else {
                recordRealtimeTranscriptFinalDiagnostic(
                    event,
                    category: "runtime_user_transcript_final_admission",
                    disposition: "rejected_missing_turn"
                )
                return .rejectedInvalidIdentity
            }
            let key = RealtimeBrainPendingTurnKey(
                session: event.identity.session,
                turnID: turnID,
                contextRevision: event.identity.contextRevision
            )
            let input = RealtimeBrainPendingUserInput(
                transcript: transcript.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ),
                event: event
            )
            if realtimeUtteranceConsumedSemanticTurns.contains(key) {
                recordRealtimeTranscriptFinalDiagnostic(
                    event,
                    category: "runtime_user_transcript_final_admission",
                    disposition: "accepted_already_consumed"
                )
                return disposition
            }
            if realtimeUtteranceCompletionTracksTranscriptFinal(
                event.identity
            ) {
                if realtimeBrainPendingUserInputs[key] == nil {
                    realtimeBrainPendingUserInputs[key] = input
                }
                if let claim = claimRealtimeUtteranceSemanticFusion() {
                    let fused = await completeRealtimeUtteranceSemanticFusion(
                        claim
                    )
                    recordRealtimeTranscriptFinalDiagnostic(
                        event,
                        category: "runtime_user_transcript_final_admission",
                        disposition: fused
                            ? "accepted_semantic_fusion"
                            : "rejected_semantic_fusion"
                    )
                    return fused ? disposition : .rejectedStale
                }
                if realtimeUtteranceAwaitsProviderSpeechStop(
                    event.identity
                ) {
                    scheduleRealtimeUtteranceMissingStopExpiry(
                        matching: event.identity
                    )
                    recordRealtimeTranscriptFinalDiagnostic(
                        event,
                        category: "runtime_user_transcript_final_admission",
                        disposition: "accepted_awaiting_speech_stop"
                    )
                    return disposition
                }
                if let pending = realtimeUtterancePendingStart,
                   pending.event.identity.session == key.session,
                   pending.event.identity.contextRevision
                        == key.contextRevision,
                   (pending.event.identity.turnID == turnID
                        || pending.sourceTurnIDs.contains(turnID)) {
                    retireRealtimeUtteranceSemanticTurns(
                        matching: event.identity
                    )
                    recordRealtimeTranscriptFinalDiagnostic(
                        event,
                        category: "runtime_user_transcript_final_admission",
                        disposition: "rejected_pending_start"
                    )
                    return .rejectedStale
                }
                if let state = realtimeUtteranceCompletionState,
                   state.key.session == key.session,
                   state.key.contextRevision == key.contextRevision,
                   state.phase == .speaking,
                   Self.realtimeUtteranceTurnMatches(
                    turnID,
                    logicalTurnID: state.key.turnID,
                    sourceTurnIDs: state.sourceTurnIDs
                   ) {
                    retireRealtimeUtteranceSemanticTurns(
                        matching: event.identity
                    )
                    recordRealtimeTranscriptFinalDiagnostic(
                        event,
                        category: "runtime_user_transcript_final_admission",
                        disposition: "rejected_still_speaking"
                    )
                    return .rejectedStale
                }
                if let pendingResume = realtimeUtterancePendingResume,
                   pendingResume.key.session == key.session,
                   pendingResume.key.contextRevision == key.contextRevision,
                   pendingResume.stoppedEvent == nil,
                   (pendingResume.key.turnID == turnID
                        || pendingResume.event.identity.turnID == turnID) {
                    retireRealtimeUtteranceSemanticTurns(
                        matching: event.identity
                    )
                    recordRealtimeTranscriptFinalDiagnostic(
                        event,
                        category: "runtime_user_transcript_final_admission",
                        disposition: "rejected_pending_resume"
                    )
                    return .rejectedStale
                }
                recordRealtimeTranscriptFinalDiagnostic(
                    event,
                    category: "runtime_user_transcript_final_admission",
                    disposition: "accepted_tracked_completion"
                )
                return disposition
            }
            if realtimeUtteranceTrackedSemanticTurns.contains(key) {
                retireRealtimeUtteranceSemanticKeys(
                    [key],
                    session: key.session,
                    contextRevision: key.contextRevision
                )
                recordRealtimeTranscriptFinalDiagnostic(
                    event,
                    category: "runtime_user_transcript_final_admission",
                    disposition: "rejected_retired_semantic_turn"
                )
                return .rejectedStale
            }
            if realtimeUtteranceHasTrackingContext(event.identity) {
                retireRealtimeUtteranceSemanticKeys(
                    [key],
                    session: key.session,
                    contextRevision: key.contextRevision
                )
                recordRealtimeTranscriptFinalDiagnostic(
                    event,
                    category: "runtime_user_transcript_final_admission",
                    disposition: "rejected_stale_tracking_context"
                )
                return .rejectedStale
            }
            if realtimeBrainPendingUserInputs[key] == nil {
                realtimeBrainPendingUserInputs[key] = input
            }
            resetRealtimeUtteranceCompletionState(
                matching: event.identity
            )
            let created = await createRealtimeResidentBrainResponseIfEligible(
                for: event,
                lease: lease
            )
            recordRealtimeTranscriptFinalDiagnostic(
                event,
                category: "runtime_user_transcript_final_admission",
                disposition: created
                    ? "accepted_response_created"
                    : "rejected_response_ineligible"
            )
            return created ? disposition : .rejectedStale
        case .residentSemanticFinal(let output):
            resetRealtimeUtteranceCompletionState(
                matching: event.identity
            )
            await acceptRealtimeCanonicalResidentTurn(
                event: event,
                output: output,
                identity: identity,
                lease: lease
            )
            return disposition
        case .toolCall(let candidate):
            guard candidate.identity == event.identity else {
                recordRuntimeToolAudit(
                    category: "tool_request_stale",
                    identity: RuntimeToolCallIdentity(
                        realtime: candidate.identity,
                        callID: candidate.callID
                    ),
                    disposition: "rejected",
                    toolName: candidate.toolName
                )
                return .rejectedInvalidIdentity
            }
            await handleRuntimeToolCall(
                .realtimeResidentBrain(candidate)
            )
            return disposition
        case .interruptionProposed(let proposal):
            let receivedAt = DispatchTime.now().uptimeNanoseconds
            guard let ingress = Self.realtimeSemanticIngressTimestamp(
                for: event,
                deliveredAtNanoseconds: receivedAt
            ) else {
                recordRealtimeInterruptionTriggerDecision(
                    .success(.ignored(.invalidEvidence)),
                    for: event
                )
                return disposition
            }
            let decision = consumeRealtimeResidentBrainInterruptionEvidence(
                RealtimeInterruptionEvidence(
                    identity: RealtimeInterruptionEvidenceIdentity(
                        session: event.identity.session,
                        turnID: event.identity.turnID,
                        responseID: event.identity.responseID,
                        contextRevision: event.identity.contextRevision,
                        sequence: event.sequence,
                        timestampNanoseconds: ingress
                    ),
                    source: .realtimeBrain(
                        RealtimeInterruptionSemanticFacts(
                            reason: proposal.reason
                        )
                    )
                ),
                receivedAtNanoseconds: ingress
            )
            recordRealtimeInterruptionTriggerDecision(
                decision,
                for: event
            )
            return disposition
        case .error:
            resetRuntimeToolState(route: .realtimeResidentBrain)
            retireRealtimeUtteranceSemanticTurns(
                matching: event.identity
            )
            return disposition
        case .cancelled:
            resetRuntimeToolState(route: .realtimeResidentBrain)
            if event.identity.turnID == nil {
                resetRealtimeUtteranceCompletionState(
                    matching: event.identity.session
                )
            } else {
                retireRealtimeUtteranceSemanticTurns(
                    matching: event.identity
                )
            }
            if event.identity.turnID == nil {
                realtimeBrainPendingUserInputs.removeAll(
                    keepingCapacity: true
                )
                realtimeUtteranceConsumedSemanticTurns.removeAll(
                    keepingCapacity: true
                )
                realtimeUtteranceTrackedSemanticTurns.removeAll(
                    keepingCapacity: true
                )
            }
            return disposition
        case .sessionClosed:
            resetRuntimeToolState(route: .realtimeResidentBrain)
            resetRealtimeUtteranceCompletionState(
                matching: event.identity.session
            )
            resetRealtimeUtteranceAcousticAuthorization(
                matching: event.identity.session
            )
            realtimeBrainPendingUserInputs.removeAll(keepingCapacity: true)
            realtimeUtteranceConsumedSemanticTurns.removeAll(
                keepingCapacity: true
            )
            realtimeUtteranceTrackedSemanticTurns.removeAll(
                keepingCapacity: true
            )
        default:
            return disposition
        }
        guard let terminalLease = activeBrainLeaseGate.beginSettlement(
            for: lease
        ) else {
            return .rejectedStale
        }
        switch realtimeBrainSessionGate.claimClose(identity) {
        case .closed:
            break
        case .invalid:
            return .rejectedStale
        case .wait(let attemptID):
            guard await realtimeBrainSessionGate.waitForClose(
                attemptID: attemptID
            ) == .closed else {
                return .rejectedStale
            }
        case .perform(let attemptID, _):
            await realtimeBrainSessionGate
                .waitForProviderOperationsToFinish()
            realtimeBrainSessionGate.finishClose(
                identity: identity,
                attemptID: attemptID,
                outcome: .closed
            )
        }
        activeBrainLeaseGate.release(terminalLease)
        if realtimeBrainContextBridgeState?.identity == identity {
            resetRealtimeBrainRuntimeBridge()
        }
        return disposition
    }

    private func recordRealtimeInterruptionTriggerDecision(
        _ decision: Result<
            RealtimeInterruptionDecision,
            RealtimeResidentBrainError
        >,
        for event: RealtimeResidentBrainEvent
    ) {
        if case .success(.confirmed(let confirmed)) = decision,
           case .userSpeechStarted = event.kind,
           let turnID = event.identity.turnID,
           var handoff = realtimeConfirmedInterruptionUserTurnHandoff,
           handoff.interruptedSession == confirmed.interruptedIdentity,
           handoff.nextSession == confirmed.nextIdentity {
            // The interruption evidence targets the audible response's
            // context. The carried user turn follows its accepted event.
            handoff.contextRevision = event.identity.contextRevision
            handoff.expectedTurnID = turnID
            realtimeConfirmedInterruptionUserTurnHandoff = handoff
        }
        guard let key = Self.realtimeInterruptionTriggerKey(for: event) else {
            return
        }
        #if DEBUG && APPLE_VP_QWEN38_LAB
            if case .success(.confirmed(let confirmed)) = decision {
                let target = RealtimeBrainEventIdentity(
                    session: confirmed.interruptedIdentity, turnID: confirmed.turnID,
                    responseID: confirmed.responseID, contextRevision: event.identity.contextRevision
                )
                nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                    .init("confirmed", session: target.session, event: target, decision: confirmed.decisionID,
                          at: confirmed.confirmedAtNanoseconds ?? 0)
                )
                nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                    .init("adopted_trigger", session: event.identity.session, event: event.identity,
                          decision: confirmed.decisionID, outcome: event.identity.responseID == nil ? "speech_started" : "proposal",
                          value: event.sequence, at: event.ingressTimestampNanoseconds ?? DispatchTime.now().uptimeNanoseconds)
                )
            } else {
                nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                    .init("trigger_unconfirmed", session: event.identity.session, event: event.identity, value: event.sequence)
                )
            }
        #endif
        if realtimeInterruptionTriggerDecisions[key] != nil {
            realtimeInterruptionTriggerDecisionOrder.removeAll { $0 == key }
        }
        realtimeInterruptionTriggerDecisions[key] = decision
        realtimeInterruptionTriggerDecisionOrder.append(key)
        while realtimeInterruptionTriggerDecisionOrder.count
                > Self.realtimeInterruptionTriggerDecisionCapacity {
            let retired = realtimeInterruptionTriggerDecisionOrder
                .removeFirst()
            realtimeInterruptionTriggerDecisions.removeValue(forKey: retired)
        }
    }

    private static func realtimeInterruptionTriggerKey(
        for event: RealtimeResidentBrainEvent
    ) -> RealtimeInterruptionTriggerKey? {
        let kind: RealtimeInterruptionTriggerKind
        switch event.kind {
        case .interruptionProposed(let proposal):
            guard proposal.identity == event.identity,
                  event.identity.turnID != nil,
                  event.identity.responseID != nil else { return nil }
            kind = .providerProposal
        case .userSpeechStarted:
            guard event.identity.turnID != nil,
                  event.identity.responseID == nil else { return nil }
            kind = .userSpeechStarted
        default:
            return nil
        }
        return RealtimeInterruptionTriggerKey(
            identity: event.identity,
            sequence: event.sequence,
            kind: kind
        )
    }

    @MainActor
    private func acceptRealtimeCanonicalResidentTurn(
        event: RealtimeResidentBrainEvent,
        output: RealtimeBrainSemanticOutput,
        identity: RealtimeBrainSessionIdentity,
        lease: ActiveBrainLease
    ) async {
        guard let turnID = event.identity.turnID,
              let responseID = event.identity.responseID,
              let session = sessionContext,
              event.identity.session == identity,
              let userInput = realtimeBrainPendingUserInputs.removeValue(
                forKey: RealtimeBrainPendingTurnKey(
                    session: identity,
                    turnID: turnID,
                    contextRevision: event.identity.contextRevision
                )
              ) else {
            return
        }
        let turn = canonicalResidentTurn(
            lease: lease,
            turnID: turnID.rawValue.uuidString.lowercased(),
            responseID: responseID.rawValue.uuidString.lowercased(),
            userInputReference: userInput.transcript,
            residentResponseText: output.canonicalText,
            completionState: .semanticCompleted,
            contextRevision: event.identity.contextRevision,
            providerEventSequence: event.sequence
        )
        guard commitCanonicalResidentTurn(
            turn,
            lease: lease,
            session: session
        ) else {
            #if DEBUG && APPLE_VP_QWEN38_LAB
                nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                    .init("history_not_committed", session: identity, event: event.identity)
                )
            #endif
            return
        }

        #if DEBUG && APPLE_VP_QWEN38_LAB
            nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                .init("history_committed", session: identity, event: event.identity)
            )
            let relationshipRevision = realtimeSpeechContextSourceRevision
        #endif
        let relationshipControl = relationshipUserControl(
            for: userInput.transcript
        )
        if relationshipControl != nil {
            _ = applyRelationshipUserControl(relationshipControl)
        } else {
            _ = evaluateRelationshipEvidence(
                output.relationshipEvidenceCandidates.map {
                    ProviderRelationshipEvidenceCandidate(
                        evidenceType: $0.evidenceType,
                        evidenceDetected: $0.evidenceDetected,
                        evidenceSource: $0.evidenceSource,
                        requiresUserConfirmation:
                            $0.requiresUserConfirmation
                    )
                }
            )
        }
        #if DEBUG && APPLE_VP_QWEN38_LAB
            nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                .init("relationship_result", session: identity, event: event.identity,
                      value: realtimeSpeechContextSourceRevision &- relationshipRevision)
            )
            let memoryRevision = realtimeSpeechContextSourceRevision
        #endif
        let memoryControl = narrativeMemoryUserControl(
            for: userInput.transcript
        )
        _ = applyNarrativeMemoryUserControl(
            memoryControl,
            input: userInput.transcript,
            residentID: session.residentID
        )
        _ = evaluateNarrativeMemoryCandidates(
            output.narrativeMemoryCandidates.map {
                ProviderNarrativeMemoryCandidate(
                    candidateID: $0.candidateID,
                    memoryType: $0.memoryType,
                    summary: $0.summary,
                    sourceTurnIDs: [
                        turnID.rawValue.uuidString.lowercased()
                    ],
                    consentSignal: $0.consentSignal,
                    sensitivityFlags: $0.sensitivityFlags,
                    evidenceSource: $0.evidenceSource,
                    inputClassification: $0.inputClassification
                )
            },
            session: session,
            userControl: memoryControl
        )
        #if DEBUG && APPLE_VP_QWEN38_LAB
            nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                .init("memory_result", session: identity, event: event.identity,
                      value: realtimeSpeechContextSourceRevision &- memoryRevision)
            )
        #endif
        lastRealtimeGrowthObservationDecisions =
            output.growthObservationCandidates.map {
                RuntimeRealtimeGrowthObservationDecision(
                    observation: $0.observation,
                    confidence: $0.confidence,
                    decision: "deferred",
                    reason: "growth_algorithm_outside_r4"
                )
            }

        if realtimeBrainContextBridgeState?.identity == identity {
            _ = await refreshRealtimeResidentBrainContext(
                identity: identity,
                currentUserInput: userInput.transcript
            )
        }
    }

    @MainActor
    private func settleFailedRealtimeBrainSession(
        identity: RealtimeBrainSessionIdentity,
        lease: ActiveBrainLease
    ) async {
        let terminalLease: ActiveBrainLease
        if let settlingLease = activeBrainLeaseGate.beginSettlement(
            for: lease
        ) {
            terminalLease = settlingLease
        } else if let currentLease = currentRealtimeBrainLease(
            identity: identity,
            allowsSettling: true
        ) {
            terminalLease = currentLease
        } else {
            return
        }
        resetRuntimeToolState(route: .realtimeResidentBrain)
        await activeBrainLeaseGate.waitForProviderStartsToFinish(
            for: terminalLease
        )
        if await Self.closeRealtimeResidentBrainProvider(
            identity: identity,
            executionEngine: executionEngine,
            sessionGate: realtimeBrainSessionGate
        ) == .closed {
            activeBrainLeaseGate.release(terminalLease)
            resetRealtimeAcousticObservationState()
            if realtimeBrainContextBridgeState?.identity == identity {
                resetRealtimeBrainRuntimeBridge()
            }
        }
    }

    @MainActor
    private func advanceRealtimeBrainGeneration(
        from identity: RealtimeBrainSessionIdentity,
        lease: ActiveBrainLease,
        to proposedIdentity: RealtimeBrainSessionIdentity,
        transitionToken: UUID
    ) -> Result<
        RealtimeBrainSessionIdentity,
        RealtimeResidentBrainError
    > {
        guard let advancedLease = activeBrainLeaseGate.advanceGeneration(
            for: lease,
            to: .realtimeResidentBrain(proposedIdentity.generation)
        ), let nextIdentity = Self.realtimeBrainIdentity(
            from: advancedLease
        ) else {
            realtimeBrainSessionGate.cancelGenerationTransition(
                token: transitionToken
            )
            if realtimeConfirmedInterruptionUserTurnHandoff?.nextSession
                == proposedIdentity {
                realtimeConfirmedInterruptionUserTurnHandoff = nil
            }
            return .failure(.cancelled)
        }
        guard realtimeBrainSessionGate.commitGenerationTransition(
            token: transitionToken,
            from: identity,
            to: nextIdentity
        ) else {
            if realtimeConfirmedInterruptionUserTurnHandoff?.nextSession
                == proposedIdentity {
                realtimeConfirmedInterruptionUserTurnHandoff = nil
            }
            return .failure(.cancelled)
        }
        if var bridge = realtimeBrainContextBridgeState,
           bridge.identity == identity {
            bridge.identity = nextIdentity
            realtimeBrainContextBridgeState = bridge
        }
        realtimeBrainPendingUserInputs.removeAll(keepingCapacity: true)
        realtimeUtteranceConsumedSemanticTurns.removeAll(
            keepingCapacity: true
        )
        realtimeUtteranceTrackedSemanticTurns.removeAll(
            keepingCapacity: true
        )
        resetRealtimeUtteranceCompletionState(matching: identity)
        resetRealtimeUtteranceAcousticAuthorization(matching: identity)
        resetRealtimeAcousticObservationState()
        realtimeInterruptionEvidenceState = nil
        realtimePlaybackInterruptionTarget = nil
        if realtimeConfirmedInterruptionUserTurnHandoff?.nextSession
            != nextIdentity {
            realtimeConfirmedInterruptionUserTurnHandoff = nil
        }
        realtimeBrainGeneration = nextIdentity.generation
        realtimeBrainToolResultSequence = 0
        return .success(nextIdentity)
    }

    private nonisolated static func realtimeBrainError(
        _ error: Error
    ) -> RealtimeResidentBrainError {
        if let error = error as? RealtimeResidentBrainError {
            return error
        }
        if error is CancellationError {
            return .cancelled
        }
        return .transportFailure
    }

    func startSpeechRouteASR(
        locale: String? = nil
    ) async -> Result<UInt64, SpeechRouteError> {
        await waitForRuntimeSessionReplacementCleanup()
        guard let session = sessionContext else {
            return .failure(.unavailable)
        }
        let generation = speechRouteGeneration &+ 1
        guard let brainLease = activeBrainLeaseGate.acquire(
            residentID: session.residentID,
            runtimeSessionID: session.sessionID.rawValue,
            route: .cascadedSpeech,
            generation: .speechRoute(generation)
        ) else {
            return .failure(.unavailable)
        }
        activeExpressionRequestID = nil
        speechRouteGeneration = generation
        speechRouteASRFinalState = nil
        speechRoutePendingTurn = nil
        speechRouteASRActive = false
        speechRouteTTSActive = false
        guard activeBrainLeaseGate.beginProviderStart(for: brainLease) else {
            return .failure(.cancelled)
        }
        speechRouteASRActive = true
        let startError: SpeechRouteError?
        do {
            try await executionEngine.startASR(
                request: ASRStartRequest(
                    generation: generation,
                    locale: locale
                )
            )
            startError = nil
        } catch let error as SpeechRouteError {
            startError = error
        } catch {
            startError = .transportFailure
        }
        activeBrainLeaseGate.finishProviderStart(for: brainLease)
        guard activeBrainLeaseGate.isCurrent(brainLease),
              sessionContext == session else {
            return .failure(.cancelled)
        }
        if let startError {
            try? await executionEngine.cancelASR(generation: generation)
            if await settleSpeechRouteProviders(generation: generation) {
                speechRouteASRActive = false
                speechRouteTTSActive = false
                activeBrainLeaseGate.release(brainLease)
            }
            return .failure(startError)
        }
        return .success(generation)
    }

    func sendSpeechRouteASRAudio(
        _ input: ASRAudioInput
    ) async throws {
        guard input.generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: input.generation
              ) else {
            throw SpeechRouteError.staleGeneration
        }
        try await executionEngine.sendASRAudio(input)
        guard activeBrainLeaseGate.isCurrent(brainLease) else {
            throw SpeechRouteError.staleGeneration
        }
    }

    func receiveSpeechRouteASREvent(
        generation: UInt64
    ) async throws -> ASREvent {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ) else {
            return ASREvent(
                generation: generation,
                kind: .staleGeneration
            )
        }
        let event = try await executionEngine.receiveASREvent(
            generation: generation
        )
        guard event.generation == speechRouteGeneration,
              activeBrainLeaseGate.isCurrent(brainLease) else {
            return ASREvent(
                generation: event.generation,
                kind: .staleGeneration
            )
        }
        if case .finalTranscript(let transcript) = event.kind {
            let normalized = transcript.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            if !normalized.isEmpty,
               speechRouteASRFinalState == nil,
               let sessionContext {
                speechRouteASRFinalState = SpeechRouteASRFinalState(
                    generation: event.generation,
                    transcript: normalized,
                    session: sessionContext,
                    isSubmitted: false
                )
            }
        }
        return event
    }

    func submitSpeechRouteASRFinal(
        _ event: ASREvent,
        interactionID: UUID? = nil
    ) async -> Result<SpeechRouteTurnResult, SpeechRouteTurnError> {
        guard event.generation == speechRouteGeneration else {
            return .failure(.staleGeneration)
        }
        guard case .finalTranscript(let transcript) = event.kind else {
            return .failure(.invalidASREvent)
        }
        let inputText = transcript.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !inputText.isEmpty else {
            return .failure(.emptyTranscript)
        }
        guard var finalState = speechRouteASRFinalState,
              finalState.generation == event.generation,
              finalState.transcript == inputText,
              finalState.session == sessionContext else {
            return .failure(.invalidASREvent)
        }
        guard !finalState.isSubmitted else {
            return .failure(.finalAlreadySubmitted)
        }
        guard let brainLease = currentSpeechRouteBrainLease(
            generation: event.generation
        ) else {
            return .failure(.staleGeneration)
        }
        finalState.isSubmitted = true
        speechRouteASRFinalState = finalState

        let result = await requestResidentReply(
            inputText: inputText,
            interactionID: interactionID,
            defersSuccessfulCommit: true,
            brainLease: brainLease
        )
        guard event.generation == speechRouteGeneration,
              activeBrainLeaseGate.isCurrent(brainLease) else {
            return .failure(.staleGeneration)
        }
        switch result {
        case .failure(let error):
            return .failure(.runtime(error))
        case .success(let reply):
            guard let sessionContext,
                  sessionContext == finalState.session else {
                return .failure(.staleGeneration)
            }
            speechRoutePendingTurn = SpeechRoutePendingTurn(
                generation: event.generation,
                inputText: inputText,
                reply: reply,
                session: sessionContext,
                interactionID: interactionID,
                canonicalTurnID: UUID().uuidString.lowercased(),
                canonicalResponseID: UUID().uuidString.lowercased()
            )
            return .success(SpeechRouteTurnResult(
                generation: event.generation,
                reply: reply
            ))
        }
    }

    func startSpeechRouteTTS(
        request: TTSSynthesisRequest
    ) async -> Result<Void, SpeechRouteError> {
        guard request.generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: request.generation
              ),
              let pendingTurn = speechRoutePendingTurn,
              pendingTurn.generation == request.generation,
              pendingTurn.session == sessionContext else {
            return .failure(.staleGeneration)
        }
        guard request.canonicalResponseText == pendingTurn.reply.replyText else {
            return .failure(.invalidEvent)
        }
        guard activeBrainLeaseGate.beginProviderStart(for: brainLease) else {
            return .failure(.staleGeneration)
        }
        speechRouteTTSActive = true
        let startError: SpeechRouteError?
        do {
            try await executionEngine.startTTS(request: request)
            startError = nil
        } catch let error as SpeechRouteError {
            startError = error
        } catch {
            startError = .transportFailure
        }
        activeBrainLeaseGate.finishProviderStart(for: brainLease)
        guard activeBrainLeaseGate.isCurrent(brainLease),
              pendingTurn.session == sessionContext else {
            return .failure(.staleGeneration)
        }
        if let startError {
            try? await executionEngine.cancelTTS(
                generation: request.generation
            )
            if await settleSpeechRouteProviders(
                generation: request.generation
            ) {
                speechRouteASRActive = false
                speechRouteTTSActive = false
                activeBrainLeaseGate.release(brainLease)
            }
            return .failure(startError)
        }
        return .success(())
    }

    func receiveSpeechRouteTTSEvent(
        generation: UInt64
    ) async throws -> TTSEvent {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ) else {
            throw SpeechRouteError.staleGeneration
        }
        let event = try await executionEngine.receiveTTSEvent(
            generation: generation
        )
        guard event.generation == speechRouteGeneration,
              activeBrainLeaseGate.isCurrent(brainLease) else {
            throw SpeechRouteError.staleGeneration
        }
        return event
    }

    func finishSpeechRouteASR(
        generation: UInt64
    ) async -> Result<Void, SpeechRouteError> {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ) else {
            return .failure(.staleGeneration)
        }
        guard speechRouteASRActive else { return .success(()) }
        do {
            try await executionEngine.closeASR(generation: generation)
            guard activeBrainLeaseGate.isCurrent(brainLease) else {
                return .failure(.staleGeneration)
            }
            speechRouteASRActive = false
            return .success(())
        } catch let error as SpeechRouteError {
            return .failure(error)
        } catch {
            return .failure(.transportFailure)
        }
    }

    func finishSpeechRouteTTS(
        generation: UInt64
    ) async -> Result<Void, SpeechRouteError> {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ) else {
            return .failure(.staleGeneration)
        }
        guard speechRouteTTSActive else { return .success(()) }
        do {
            try await executionEngine.closeTTS(generation: generation)
            guard activeBrainLeaseGate.isCurrent(brainLease) else {
                return .failure(.staleGeneration)
            }
            speechRouteTTSActive = false
            return .success(())
        } catch let error as SpeechRouteError {
            return .failure(error)
        } catch {
            return .failure(.transportFailure)
        }
    }

    func commitSpeechRoutePlayback(
        generation: UInt64
    ) -> Result<SpeechRouteTurnResult, SpeechRouteError> {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ),
              let pendingTurn = speechRoutePendingTurn,
              pendingTurn.generation == generation,
              pendingTurn.session == sessionContext else {
            return .failure(.staleGeneration)
        }
        speechRoutePendingTurn = nil

        guard commitCanonicalResidentTurn(
            canonicalResidentTurn(
                lease: brainLease,
                turnID: pendingTurn.canonicalTurnID,
                responseID: pendingTurn.canonicalResponseID,
                userInputReference: pendingTurn.inputText,
                residentResponseText: pendingTurn.reply.replyText,
                completionState: .deliveryCompleted
            ),
            lease: brainLease,
            session: pendingTurn.session
        ) else {
            completeSpeechRoutePersistence(
                interactionID: pendingTurn.interactionID,
                succeeded: false
            )
            activeBrainLeaseGate.release(brainLease)
            return .failure(.transportFailure)
        }
        let relationshipControl = relationshipUserControl(
            for: pendingTurn.inputText
        )
        if relationshipControl != nil {
            _ = applyRelationshipUserControl(relationshipControl)
        } else {
            _ = evaluateRelationshipEvidence(
                pendingTurn.reply.relationshipEvidenceCandidates
            )
        }
        let narrativeMemoryControl = narrativeMemoryUserControl(
            for: pendingTurn.inputText
        )
        _ = applyNarrativeMemoryUserControl(
            narrativeMemoryControl,
            input: pendingTurn.inputText,
            residentID: pendingTurn.session.residentID
        )
        _ = evaluateNarrativeMemoryCandidates(
            pendingTurn.reply.narrativeMemoryCandidates,
            session: pendingTurn.session,
            userControl: narrativeMemoryControl
        )
        _ = commitExpressionResult(
            pendingTurn.reply.expression,
            expectedSession: pendingTurn.session
        )
        completeSpeechRoutePersistence(
            interactionID: pendingTurn.interactionID,
            succeeded: true
        )
        activeBrainLeaseGate.release(brainLease)
        return .success(SpeechRouteTurnResult(
            generation: generation,
            reply: pendingTurn.reply
        ))
    }

    func cancelSpeechRoute(
        generation: UInt64
    ) async -> Result<Void, SpeechRouteError> {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ) else {
            return .failure(.staleGeneration)
        }
        activeExpressionRequestID = nil
        let invalidatedGeneration = speechRouteGeneration &+ 1
        guard let terminalLease = activeBrainLeaseGate.advanceGeneration(
            for: brainLease,
            to: .speechRoute(invalidatedGeneration)
        ) else {
            return .failure(.staleGeneration)
        }
        speechRouteGeneration = invalidatedGeneration
        speechRouteASRFinalState = nil
        speechRoutePendingTurn = nil
        await activeBrainLeaseGate.waitForProviderStartsToFinish(
            for: terminalLease
        )
        let providerError = await stopSpeechRouteProviders(
            generation: generation,
            close: false,
            brainLease: terminalLease
        )
        if let providerError {
            if await settleSpeechRouteProviders(generation: generation) {
                activeBrainLeaseGate.release(terminalLease)
            }
            return .failure(providerError)
        }
        activeBrainLeaseGate.release(terminalLease)
        return .success(())
    }

    func interruptSpeechRouteForNearEnd(
        generation: UInt64,
        locale: String? = nil
    ) async -> Result<UInt64, SpeechRouteError> {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ) else {
            return .failure(.staleGeneration)
        }
        activeExpressionRequestID = nil
        let nextGeneration = speechRouteGeneration &+ 1
        guard let nextLease = activeBrainLeaseGate.advanceGeneration(
            for: brainLease,
            to: .speechRoute(nextGeneration)
        ) else {
            return .failure(.staleGeneration)
        }
        speechRouteGeneration = nextGeneration
        speechRouteASRFinalState = nil
        speechRoutePendingTurn = nil
        await activeBrainLeaseGate.waitForProviderStartsToFinish(
            for: nextLease
        )
        if let providerError = await stopSpeechRouteProviders(
            generation: generation,
            close: false,
            brainLease: nextLease
        ) {
            if await settleSpeechRouteProviders(generation: generation) {
                activeBrainLeaseGate.release(nextLease)
            }
            return .failure(providerError)
        }
        guard activeBrainLeaseGate.beginProviderStart(for: nextLease) else {
            return .failure(.staleGeneration)
        }
        speechRouteASRActive = true
        let startError: SpeechRouteError?
        do {
            try await executionEngine.startASR(request: ASRStartRequest(
                generation: nextGeneration,
                locale: locale
            ))
            startError = nil
        } catch let error as SpeechRouteError {
            startError = error
        } catch {
            startError = .transportFailure
        }
        activeBrainLeaseGate.finishProviderStart(for: nextLease)
        guard activeBrainLeaseGate.isCurrent(nextLease) else {
            return .failure(.staleGeneration)
        }
        if let startError {
            try? await executionEngine.cancelASR(
                generation: nextGeneration
            )
            if await settleSpeechRouteProviders(
                generation: nextGeneration
            ) {
                speechRouteASRActive = false
                speechRouteTTSActive = false
                activeBrainLeaseGate.release(nextLease)
            }
            return .failure(startError)
        }
        return .success(nextGeneration)
    }

    func closeSpeechRoute(
        generation: UInt64
    ) async -> Result<Void, SpeechRouteError> {
        guard generation == speechRouteGeneration,
              let brainLease = currentSpeechRouteBrainLease(
                generation: generation
              ) else {
            return .failure(.staleGeneration)
        }
        activeExpressionRequestID = nil
        let invalidatedGeneration = speechRouteGeneration &+ 1
        guard let terminalLease = activeBrainLeaseGate.advanceGeneration(
            for: brainLease,
            to: .speechRoute(invalidatedGeneration)
        ) else {
            return .failure(.staleGeneration)
        }
        speechRouteGeneration = invalidatedGeneration
        speechRouteASRFinalState = nil
        speechRoutePendingTurn = nil
        await activeBrainLeaseGate.waitForProviderStartsToFinish(
            for: terminalLease
        )
        let providerError = await stopSpeechRouteProviders(
            generation: generation,
            close: true,
            brainLease: terminalLease
        )
        if let providerError {
            if await settleSpeechRouteProviders(generation: generation) {
                activeBrainLeaseGate.release(terminalLease)
            }
            return .failure(providerError)
        }
        activeBrainLeaseGate.release(terminalLease)
        return .success(())
    }

    private func stopSpeechRouteProviders(
        generation: UInt64,
        close: Bool,
        brainLease: ActiveBrainLease
    ) async -> SpeechRouteError? {
        var firstError: SpeechRouteError?
        let asrWasActive = speechRouteASRActive
        let ttsWasActive = speechRouteTTSActive
        if asrWasActive {
            do {
                if close {
                    try await executionEngine.closeASR(generation: generation)
                } else {
                    try await executionEngine.cancelASR(generation: generation)
                }
            } catch let error as SpeechRouteError {
                if error != .unavailable {
                    firstError = error
                }
            } catch {
                firstError = .transportFailure
            }
            if activeBrainLeaseGate.isCurrent(brainLease) {
                speechRouteASRActive = false
            }
        }

        if ttsWasActive {
            do {
                if close {
                    try await executionEngine.closeTTS(generation: generation)
                } else {
                    try await executionEngine.cancelTTS(generation: generation)
                }
            } catch let error as SpeechRouteError {
                if error != .unavailable {
                    firstError = firstError ?? error
                }
            } catch {
                firstError = firstError ?? .transportFailure
            }
            if activeBrainLeaseGate.isCurrent(brainLease) {
                speechRouteTTSActive = false
            }
        }
        return firstError
    }

    func attachNativeSpeechDiagnosticBuffer(
        _ buffer: NativeSpeechDiagnosticBuffer
    ) {
        nativeSpeechDiagnosticBuffer = buffer
    }

    func configureNativeSpeechToolPermissionResolver(
        _ resolver: any NativeSpeechToolPermissionResolving
    ) {
        runtimeToolPermissionResolver = resolver
    }

    @discardableResult
    func configureRuntimeTools(
        definitions: [RuntimeToolDefinition],
        executor: any RuntimeToolExecuting,
        permissionResolver: any RuntimeToolPermissionResolving =
            UnavailableRuntimeToolPermissionResolver()
    ) -> Bool {
        let hasNoActiveBrain = activeBrainLeaseGate.current() == nil
        let preservesAdvertisedDefinitions =
            definitions == runtimeToolDefinitions
        guard (hasNoActiveBrain || preservesAdvertisedDefinitions),
              runtimeToolExecutionTasks.isEmpty,
              runtimeToolPermissionTasks.isEmpty,
              Set(definitions.map(\.name)).count == definitions.count,
              definitions.allSatisfy({ definition in
                  !definition.name.trimmingCharacters(
                      in: .whitespacesAndNewlines
                  ).isEmpty
                      && definition.executionTimeout > .zero
                      && Self.runtimeToolArgumentsObject(
                          definition.parametersJSON
                      ) != nil
              }) else {
            return false
        }
        runtimeToolDefinitions = definitions
        runtimeToolExecutor = executor
        runtimeToolPermissionResolver = permissionResolver
        return true
    }

    #if DEBUG
    func configureNativeSpeechToolsForTesting(
        definitions: [NativeSpeechToolDefinition],
        executor: any NativeSpeechToolExecuting
    ) {
        precondition(configureRuntimeTools(
            definitions: definitions,
            executor: executor
        ))
    }
    #endif

    public func loadDR(from data: Data) -> RuntimeLoadResult {
        do {
            let result = try drLoader.load(request: DRLoadRequest(drData: data))
            guard let loadedDR = result.loadedDR, result.isLoaded else {
                return RuntimeLoadResult(
                    isLoaded: false,
                    residentID: "",
                    sessionID: nil,
                    displayName: "",
                    statusMessage: "DR load failed",
                    diagnostics: result.diagnostics,
                    avatarState: nil,
                    residentState: nil
                )
            }

            beginRuntimeSessionReplacement()
            resetRealtimeBrainRuntimeBridge()
            let sessionID = RuntimeSessionID.make()
            let identityProjection = RuntimeResidentIdentityProjection(loadedDR: loadedDR)
            let memoryPolicyProjection = RuntimeMemoryPolicyProjection(loadedDR: loadedDR)
            let firstAppearanceProjection = RuntimeFirstAppearanceProjection(loadedDR: loadedDR)
            let dialogueContextSource = loadedDR.runtimeDialogueProjection.map {
                ResidentDialogueContextSource(
                    identity: identityProjection,
                    projection: $0,
                    memoryPolicy: memoryPolicyProjection,
                    initialRelationship: loadedDR.initialRelationshipConfig
                )
            }
            nativeSpeechInteractionGate.clear()
            resetRealtimeSpeechState()
            realtimeSpeechContextSourceRevision &+= 1
            sessionContext = RuntimeSessionContext(residentID: loadedDR.residentID, sessionID: sessionID)
            resetCanonicalTurnCommitState(for: sessionID.rawValue)
            activeExpressionRequestID = nil
            invalidateNativeSpeechInput()
            cancellationState = .none
            currentResidentIdentity = identityProjection
            currentMemoryPolicy = memoryPolicyProjection
            currentFirstAppearance = firstAppearanceProjection
            currentDialogueContextSource = dialogueContextSource
            currentVisualExpressionMapping = loadedDR.visualExpressionMapping
            currentRelationshipProgressionProjection =
                loadedDR.relationshipProgressionProjection
            currentRelationshipState = loadRelationshipState(
                residentID: loadedDR.residentID,
                projection: loadedDR.relationshipProgressionProjection
            )
            currentNarrativeMemoryProjection =
                loadedDR.narrativeMemoryProjection
            currentExpressionResult = .neutral(
                source: loadedDR.visualExpressionMapping.source,
                fallbackOccurred:
                    loadedDR.visualExpressionMapping.source == .compatibilityFallback
            )
            memoryController.setActiveResidentID(loadedDR.residentID)
            let avatarState = AvatarState(
                residentID: loadedDR.residentID,
                displayName: loadedDR.displayName,
                mode: "idle",
                presence: "present",
                moodHint: "calm",
                activityHint: "ready",
                particleHint: "calibration_idle"
            )
            let residentState = RuntimeResidentState(
                residentID: loadedDR.residentID,
                sessionID: sessionID.rawValue,
                lifecycleStatus: "loaded",
                presence: "available",
                lastActivitySummary: "DR loaded",
                lastUpdatedAt: Date(),
                avatarMode: avatarState.mode
            )

            return RuntimeLoadResult(
                isLoaded: true,
                residentID: loadedDR.residentID,
                sessionID: sessionID,
                displayName: loadedDR.displayName,
                statusMessage: "DR loaded",
                diagnostics: result.diagnostics,
                avatarState: avatarState,
                residentState: residentState
            )
        } catch {
            return RuntimeLoadResult(
                isLoaded: false,
                residentID: "",
                sessionID: nil,
                displayName: "",
                statusMessage: "DR load failed",
                diagnostics: "DR load failed",
                avatarState: nil,
                residentState: nil
            )
        }
    }

    public func loadDR(request: RuntimeLoadRequest) -> RuntimeLoadResult {
        loadDR(from: request.drData)
    }

    func consumeFirstAppearance(
        for residentID: String,
        userInitiated: Bool
    ) -> RuntimeFirstAppearanceResult? {
        guard !residentID.isEmpty,
              currentResidentIdentity?.residentID == residentID,
              !handledFirstAppearanceResidentIDs.contains(residentID) else {
            return nil
        }
        handledFirstAppearanceResidentIDs.insert(residentID)
        guard userInitiated,
              let projection = currentFirstAppearance,
              projection.interaction?.enabled == true,
              projection.interaction?.firstLoadEnabled == true,
              projection.greeting?.contentStatus == "authored",
              let greetingText = projection.greeting?.variants.first(where: {
                  !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              }) else {
            return nil
        }
        return RuntimeFirstAppearanceResult(
            residentID: residentID,
            greetingText: greetingText,
            particleState: projection.presence?.particleState,
            motion: projection.presence?.motion,
            energy: projection.presence?.energy,
            subtitleMode: projection.presence?.subtitleMode
        )
    }

    public func restoreMostRecentSession() -> RuntimeSessionRestoreResult {
        guard let record = try? sessionStore.loadMostRecentRecord() else {
            return RuntimeSessionRestoreResult(didRestore: false)
        }
        let displayCache = try? sessionStore.loadDisplayCache()
        guard record.schemaVersion == SessionStore.schemaVersion else {
            return RuntimeSessionRestoreResult(didRestore: false)
        }
        if let currentResidentIdentity, currentResidentIdentity.residentID != record.residentID {
            return RuntimeSessionRestoreResult(didRestore: false)
        }
        let dialogueEntries = (try? sessionStore.loadMostRecentDialogueEntries()) ?? []
        let avatarMode = displayCache?.avatarMode ?? "idle"
        let avatarPresence = displayCache?.avatarPresence ?? "unknown"
        let avatarMoodHint = displayCache?.avatarMoodHint ?? ""
        let avatarActivityHint = displayCache?.avatarActivityHint ?? ""
        let avatarParticleHint = displayCache?.avatarParticleHint ?? ""
        beginRuntimeSessionReplacement()
        resetRealtimeBrainRuntimeBridge()
        nativeSpeechInteractionGate.clear()
        resetRealtimeSpeechState()
        sessionContext = RuntimeSessionContext(
            residentID: record.residentID,
            sessionID: RuntimeSessionID(rawValue: record.sessionID)
        )
        resetCanonicalTurnCommitState(for: record.sessionID)
        activeExpressionRequestID = nil
        invalidateNativeSpeechInput()
        cancellationState = .none
        currentExpressionResult = .neutral(
            source: currentVisualExpressionMapping.source,
            fallbackOccurred:
                currentVisualExpressionMapping.source == .compatibilityFallback
        )
        handledFirstAppearanceResidentIDs.insert(record.residentID)
        memoryController.setActiveResidentID(record.residentID)
        let recoveredAt = Date()
        let recoveryRequired = record.shutdownState == .unclean
        let updatedRecord = SessionStoreRecord(
            schemaVersion: record.schemaVersion,
            residentID: record.residentID,
            sessionID: record.sessionID,
            createdAt: record.createdAt,
            updatedAt: recoveredAt,
            lastUserInput: record.lastUserInput,
            lastResidentOutput: record.lastResidentOutput,
            lastActivity: record.lastActivity,
            shutdownState: .unclean,
            recoveryRequired: recoveryRequired,
            recoveredAt: recoveredAt
        )
        try? sessionStore.save(record: updatedRecord)
        try? sessionStore.saveDisplayCache(SessionDisplayCache(
            residentID: record.residentID,
            sessionID: record.sessionID,
            lastUserInput: record.lastUserInput,
            lastResidentOutput: record.lastResidentOutput,
            lastActivity: record.lastActivity,
            avatarMode: avatarMode,
            avatarPresence: avatarPresence,
            avatarMoodHint: avatarMoodHint,
            avatarActivityHint: avatarActivityHint,
            avatarParticleHint: avatarParticleHint,
            shutdownState: record.shutdownState,
            recoveryRequired: recoveryRequired,
            recoveredAt: recoveredAt,
            updatedAt: recoveredAt
        ))
        return RuntimeSessionRestoreResult(
            didRestore: true,
            residentID: record.residentID,
            sessionID: record.sessionID,
            lastUserInput: record.lastUserInput,
            lastResidentOutput: record.lastResidentOutput,
            lastActivity: record.lastActivity,
            avatarMode: avatarMode,
            avatarPresence: avatarPresence,
            avatarMoodHint: avatarMoodHint,
            avatarActivityHint: avatarActivityHint,
            avatarParticleHint: avatarParticleHint,
            shutdownState: record.shutdownState,
            recoveryRequired: recoveryRequired,
            recoveredAt: recoveredAt,
            dialogueEntries: dialogueEntries.map {
                RuntimeDialogueEntryState(role: $0.role, text: $0.text, timestamp: $0.timestamp)
            }
        )
    }

    func saveCurrentSession(
        lastUserInput: String,
        lastResidentOutput: String,
        lastActivity: String,
        avatarState: AvatarState,
        dialogueEntries: [RuntimeDialogueEntryState]
    ) {
        persistSessionSnapshot(
            shutdownState: .clean,
            recoveryRequired: false,
            recoveredAt: nil,
            lastUserInput: lastUserInput,
            lastResidentOutput: lastResidentOutput,
            lastActivity: lastActivity,
            avatarState: avatarState,
            dialogueEntries: dialogueEntries
        )
    }

    func markSessionUnclean(
        lastUserInput: String = "",
        lastResidentOutput: String = "",
        lastActivity: String = "",
        avatarState: AvatarState? = nil,
        dialogueEntries: [RuntimeDialogueEntryState] = []
    ) {
        persistSessionSnapshot(
            shutdownState: .unclean,
            recoveryRequired: false,
            recoveredAt: nil,
            lastUserInput: lastUserInput,
            lastResidentOutput: lastResidentOutput,
            lastActivity: lastActivity,
            avatarState: avatarState,
            dialogueEntries: dialogueEntries
        )
    }

    private func persistSessionSnapshot(
        shutdownState: SessionShutdownState,
        recoveryRequired: Bool,
        recoveredAt: Date?,
        lastUserInput: String,
        lastResidentOutput: String,
        lastActivity: String,
        avatarState: AvatarState?,
        dialogueEntries: [RuntimeDialogueEntryState]
    ) {
        guard let context = sessionContext else { return }
        let now = Date()
        let record = SessionStoreRecord(
            residentID: context.residentID,
            sessionID: context.sessionID.rawValue,
            createdAt: now,
            updatedAt: now,
            lastUserInput: lastUserInput,
            lastResidentOutput: lastResidentOutput,
            lastActivity: lastActivity,
            shutdownState: shutdownState,
            recoveryRequired: recoveryRequired,
            recoveredAt: recoveredAt
        )
        try? sessionStore.save(record: record)
        try? sessionStore.saveDisplayCache(SessionDisplayCache(
            residentID: context.residentID,
            sessionID: context.sessionID.rawValue,
            lastUserInput: lastUserInput,
            lastResidentOutput: lastResidentOutput,
            lastActivity: lastActivity,
            avatarMode: avatarState?.mode ?? "idle",
            avatarPresence: avatarState?.presence ?? "unknown",
            avatarMoodHint: avatarState?.moodHint ?? "",
            avatarActivityHint: avatarState?.activityHint ?? "",
            avatarParticleHint: avatarState?.particleHint ?? "",
            shutdownState: shutdownState,
            recoveryRequired: recoveryRequired,
            recoveredAt: recoveredAt,
            updatedAt: now
        ))
        let entries = dialogueEntries.map {
            SessionDialogueEntry(role: $0.role, text: $0.text, timestamp: $0.timestamp)
        }
        try? sessionStore.saveDialogueEntries(entries, for: context.sessionID.rawValue)
    }

    public func step(inputText: String) -> RuntimeStepResponse {
        let residentID = sessionContext?.residentID ?? ""
        let request = RuntimeStepRequest(residentID: residentID, inputText: inputText)
        return step(request: request)
    }

    public func step(request: RuntimeStepRequest) -> RuntimeStepResponse {
        let pendingCancellation = cancellationState
        cancellationState = .none
        let displayName = currentResidentIdentity?.residentID == request.residentID
            ? currentResidentIdentity?.displayName ?? ""
            : ""
        guard !request.residentID.isEmpty else {
            return executionEngine.step(
                request: request,
                residentDisplayName: displayName,
                cancellationState: pendingCancellation
            )
        }

        let sessionID = sessionContext?.sessionID ?? .make()
        let session = RuntimeSessionContext(
            residentID: request.residentID,
            sessionID: sessionID
        )
        let requestID = UUID()
        guard let brainLease = activeBrainLeaseGate.acquire(
            residentID: session.residentID,
            runtimeSessionID: session.sessionID.rawValue,
            route: .textConversation,
            generation: .textRequest(requestID),
            replacingCurrentRoute: true
        ) else {
            return executionEngine.step(
                request: request,
                residentDisplayName: displayName,
                cancellationState: RuntimeCancellationState(
                    isCancelled: true,
                    reason: .cancelled
                )
            )
        }
        defer { activeBrainLeaseGate.release(brainLease) }

        var response = executionEngine.step(
            request: request,
            residentDisplayName: displayName,
            cancellationState: pendingCancellation
        )
        sessionContext = session
        resetCanonicalTurnCommitState(for: sessionID.rawValue)
        response.residentState.sessionID = sessionID.rawValue
        if !response.cancellationState.isCancelled {
            _ = commitCanonicalResidentTurn(
                canonicalResidentTurn(
                    lease: brainLease,
                    turnID: requestID.uuidString.lowercased(),
                    responseID: UUID().uuidString.lowercased(),
                    userInputReference: request.inputText,
                    residentResponseText: response.outputText,
                    completionState: .semanticCompleted
                ),
                lease: brainLease,
                session: session,
                lastActivity: response.residentState.lastActivitySummary,
                avatarState: response.avatarState
            )
        }
        return response
    }

    func compileResidentDialogueContext(
        currentUserInput: String
    ) -> ResidentDialogueContext? {
        compiledResidentDialogueContext(
            currentUserInput: currentUserInput
        )?.context
    }

    private func compiledResidentDialogueContext(
        currentUserInput: String
    ) -> RuntimeCompiledDialogueContext? {
        guard let source = currentDialogueContextSource,
              sessionContext?.residentID == source.identity.residentID else {
            return nil
        }
        let retrieved = retrieveNarrativeMemories(
            relevantTo: currentUserInput,
            residentID: source.identity.residentID
        )
        let context = source.compile(
            currentUserInput: currentUserInput,
            recentMessages: recentDialogueMessages(limit: Self.recentDialogueMessageLimit),
            recentMessageLimit: Self.recentDialogueMessageLimit,
            fewShotLimit: Self.fewShotSelectionLimit,
            relationshipProgression: relationshipDialogueContext(),
            narrativeMemories: retrieved.map(\.item)
        )
        return RuntimeCompiledDialogueContext(
            context: context,
            retrievedMemoryIDs: retrieved.map(\.memoryID)
        )
    }

    private func retrieveNarrativeMemories(
        relevantTo input: String,
        residentID: String
    ) -> [RuntimeNarrativeMemoryRetrieval] {
        guard let projection = currentNarrativeMemoryProjection,
              projection.enabled,
              Set(
                  projection.retrievalPolicy.allowedLifecycleStates
              ) == [.active],
              projection.retrievalPolicy.excludedLifecycleStates
                .contains(.deleted),
              projection.retrievalPolicy.excludedLifecycleStates
                .contains(.superseded),
              projection.retrievalPolicy.excludedLifecycleStates
                .contains(.rejected),
              let snapshot = try? narrativeMemoryStore.load(
                  residentID: residentID
              ) else {
            return []
        }
        return snapshot.records
            .filter {
                $0.residentID == residentID
                    && $0.status == .active
                    && projection.allowedMemoryTypes
                        .contains($0.type)
                    && (
                        $0.consentState == .notRequired
                            || $0.consentState == .granted
                    )
                    && !$0.summary.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty
                    && permanentlyForbiddenNarrativeContentCategory(
                        in: $0.summary
                    ) == nil
            }
            .compactMap { record -> (
                RuntimeNarrativeMemoryRecord,
                Int
            )? in
                let score = narrativeMemoryRelevanceScore(
                    input,
                    record.summary
                )
                return score > 0 ? (record, score) : nil
            }
            .sorted {
                $0.1 == $1.1
                    ? $0.0.updatedAt > $1.0.updatedAt
                    : $0.1 > $1.1
            }
            .prefix(Self.narrativeMemoryRetrievalLimit)
            .map {
                RuntimeNarrativeMemoryRetrieval(
                    memoryID: $0.0.memoryID,
                    item: RuntimeNarrativeMemoryContextItem(
                        type: $0.0.type,
                        summary: $0.0.summary,
                        temporalContext: narrativeMemoryTemporalContext(
                            for: $0.0.updatedAt
                        )
                    )
                )
            }
    }

    private func narrativeMemoryRelevanceScore(
        _ input: String,
        _ summary: String
    ) -> Int {
        let inputTerms = narrativeMemoryTopicTerms(input)
        let summaryTerms = narrativeMemoryTopicTerms(summary)
        return inputTerms.intersection(summaryTerms).count
    }

    private func narrativeMemoryTopicTerms(
        _ text: String
    ) -> Set<String> {
        let words = text.lowercased().split {
            !$0.isLetter && !$0.isNumber
        }.map(String.init)
        var terms = Set(words.filter { $0.count >= 2 })
        for word in words where containsCJK(word) {
            let characters = Array(word)
            guard characters.count >= 2 else { continue }
            for index in 0..<(characters.count - 1) {
                terms.insert(String(characters[index...index + 1]))
            }
        }
        return terms
    }

    private func containsCJK(_ value: String) -> Bool {
        value.unicodeScalars.contains {
            (0x3400...0x4DBF).contains($0.value)
                || (0x4E00...0x9FFF).contains($0.value)
                || (0xF900...0xFAFF).contains($0.value)
        }
    }

    private func narrativeMemoryTemporalContext(
        for date: Date
    ) -> String {
        let age = max(0, Date().timeIntervalSince(date))
        if age < 86_400 {
            return "recent"
        }
        if age < 604_800 {
            return "within_last_week"
        }
        if age < 2_592_000 {
            return "within_last_month"
        }
        return "earlier"
    }

    private func narrativeMemoryUserControl(
        for input: String
    ) -> RuntimeNarrativeMemoryUserControl? {
        let normalized = input.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).lowercased()
        let controls: [([String], RuntimeNarrativeMemoryUserControl)] = [
            (
                [
                    "清空全部叙事记忆",
                    "清空所有叙事记忆",
                    "清空我的全部记忆",
                    "清空当前居民全部叙事记忆",
                    "清空叙事记忆",
                    "clear all narrative memories"
                ],
                .clearAll
            ),
            (
                [
                    "不要记住",
                    "别记住",
                    "不要记录",
                    "不需要记",
                    "do not remember",
                    "don't remember"
                ],
                .doNotRemember
            ),
            (
                [
                    "我之前说错了",
                    "更正记忆",
                    "修正记忆",
                    "修正已有记忆",
                    "请改成",
                    "correct that memory"
                ],
                .correct
            ),
            (
                [
                    "请记住",
                    "帮我记住",
                    "记一下",
                    "不要忘记",
                    "别忘记",
                    "remember that"
                ],
                .remember
            ),
            (
                [
                    "忘记",
                    "删除这条记忆",
                    "forget"
                ],
                .forget
            )
        ]
        return controls.first {
            phrases, _ in phrases.contains {
                normalized.contains($0)
            }
        }?.1
    }

    private func applyNarrativeMemoryUserControl(
        _ control: RuntimeNarrativeMemoryUserControl?,
        input: String,
        residentID: String
    ) -> RuntimeNarrativeMemoryControlResult {
        guard let control else {
            return RuntimeNarrativeMemoryControlResult(
                control: nil,
                affectedMemoryIDs: [],
                decision: "no_change",
                reason: "no_user_control"
            )
        }
        guard let projection = currentNarrativeMemoryProjection,
              projection.enabled else {
            return RuntimeNarrativeMemoryControlResult(
                control: control,
                affectedMemoryIDs: [],
                decision: "feature_unavailable",
                reason: "projection_missing_or_disabled"
            )
        }
        switch control {
        case .clearAll:
            return clearNarrativeMemories(
                residentID: residentID,
                projection: projection
            )
        case .forget:
            return forgetNarrativeMemory(
                relevantTo: input,
                residentID: residentID,
                projection: projection
            )
        case .doNotRemember:
            return RuntimeNarrativeMemoryControlResult(
                control: control,
                affectedMemoryIDs: [],
                decision: "applied",
                reason: "user_blocked_memory_write"
            )
        case .remember, .correct:
            return RuntimeNarrativeMemoryControlResult(
                control: control,
                affectedMemoryIDs: [],
                decision: "pending_candidate",
                reason: "awaiting_valid_candidate"
            )
        }
    }

    private func clearNarrativeMemories(
        residentID: String,
        projection: RuntimeNarrativeMemoryProjection
    ) -> RuntimeNarrativeMemoryControlResult {
        guard projection.deletionPolicy.clearAll else {
            return narrativeMemoryControlFailure(
                .clearAll,
                reason: "clear_all_not_allowed"
            )
        }
        do {
            guard let snapshot = try narrativeMemoryStore.load(
                residentID: residentID
            ) else {
                return narrativeMemoryControlFailure(
                    .clearAll,
                    reason: "no_active_memory"
                )
            }
            var records = snapshot.records
            let indexes = records.indices.filter {
                records[$0].status == .active
            }
            guard !indexes.isEmpty else {
                return narrativeMemoryControlFailure(
                    .clearAll,
                    reason: "no_active_memory"
                )
            }
            let now = Date()
            for index in indexes {
                records[index].status = .deleted
                records[index].updatedAt = now
            }
            try narrativeMemoryStore.save(
                RuntimeNarrativeMemoryStoreSnapshot(
                    residentID: residentID,
                    records: records
                )
            )
            realtimeSpeechContextSourceRevision &+= 1
            return RuntimeNarrativeMemoryControlResult(
                control: .clearAll,
                affectedMemoryIDs: indexes.map {
                    records[$0].memoryID
                },
                decision: "applied",
                reason: "user_cleared_all"
            )
        } catch {
            return narrativeMemoryControlFailure(
                .clearAll,
                reason: "persistence_failed"
            )
        }
    }

    private func forgetNarrativeMemory(
        relevantTo input: String,
        residentID: String,
        projection: RuntimeNarrativeMemoryProjection
    ) -> RuntimeNarrativeMemoryControlResult {
        guard projection.deletionPolicy.singleItemDelete else {
            return narrativeMemoryControlFailure(
                .forget,
                reason: "single_delete_not_allowed"
            )
        }
        do {
            guard let snapshot = try narrativeMemoryStore.load(
                residentID: residentID
            ) else {
                return narrativeMemoryControlFailure(
                    .forget,
                    reason: "memory_not_found"
                )
            }
            var records = snapshot.records
            let match = records.indices
                .filter { records[$0].status == .active }
                .map {
                    (
                        $0,
                        narrativeMemoryRelevanceScore(
                            input,
                            records[$0].summary
                        )
                    )
                }
                .filter { $0.1 > 0 }
                .max {
                    $0.1 == $1.1
                        ? records[$0.0].updatedAt
                            < records[$1.0].updatedAt
                        : $0.1 < $1.1
                }
            guard let index = match?.0 else {
                return narrativeMemoryControlFailure(
                    .forget,
                    reason: "memory_not_found"
                )
            }
            records[index].status = .deleted
            records[index].updatedAt = Date()
            try narrativeMemoryStore.save(
                RuntimeNarrativeMemoryStoreSnapshot(
                    residentID: residentID,
                    records: records
                )
            )
            realtimeSpeechContextSourceRevision &+= 1
            return RuntimeNarrativeMemoryControlResult(
                control: .forget,
                affectedMemoryIDs: [records[index].memoryID],
                decision: "applied",
                reason: "user_forgot_memory"
            )
        } catch {
            return narrativeMemoryControlFailure(
                .forget,
                reason: "persistence_failed"
            )
        }
    }

    private func narrativeMemoryControlFailure(
        _ control: RuntimeNarrativeMemoryUserControl,
        reason: String
    ) -> RuntimeNarrativeMemoryControlResult {
        RuntimeNarrativeMemoryControlResult(
            control: control,
            affectedMemoryIDs: [],
            decision: "not_applied",
            reason: reason
        )
    }

    private func finalizedNarrativeMemoryControlResult(
        _ result: RuntimeNarrativeMemoryControlResult,
        candidateDecisions: [RuntimeNarrativeMemoryDecision],
        providerSucceeded: Bool
    ) -> RuntimeNarrativeMemoryControlResult {
        guard result.decision == "pending_candidate",
              let control = result.control else {
            return result
        }
        guard providerSucceeded else {
            return narrativeMemoryControlFailure(
                control,
                reason: "provider_failed"
            )
        }
        let acceptedKinds: Set<RuntimeNarrativeMemoryDecisionKind>
        switch control {
        case .remember:
            acceptedKinds = [.accept, .merge]
        case .correct:
            acceptedKinds = [.supersede]
        case .doNotRemember, .forget, .clearAll:
            acceptedKinds = []
        }
        let applied = candidateDecisions.filter {
            acceptedKinds.contains($0.decision)
        }
        guard !applied.isEmpty else {
            return narrativeMemoryControlFailure(
                control,
                reason: "valid_candidate_missing"
            )
        }
        return RuntimeNarrativeMemoryControlResult(
            control: control,
            affectedMemoryIDs: applied.compactMap(\.memoryID),
            decision: "applied",
            reason: control == .remember
                ? "user_remembered_memory"
                : "user_corrected_memory"
        )
    }

    private enum RelationshipUserControl {
        case disable
        case reset
        case downgrade
        case rejectUpgrade
    }

    private func relationshipDialogueContext()
        -> RuntimeRelationshipDialogueContext? {
        guard let projection = currentRelationshipProgressionProjection,
              let state = currentRelationshipState,
              state.enabled,
              projection.enabledStages.contains(state.currentStage),
              let boundary =
                projection.stageDefinitions[state.currentStage] else {
            return nil
        }
        return RuntimeRelationshipDialogueContext(
            stageID: state.currentStage.rawValue,
            stageBoundary: boundary,
            allowedEvidenceTypes:
                projection.allowedEvidenceTypes.sorted()
        )
    }

    private func loadRelationshipState(
        residentID: String,
        projection: RuntimeRelationshipProgressionProjection?
    ) -> RuntimeRelationshipInstanceState? {
        guard let projection else { return nil }
        if let stored = try? relationshipStateStore.load(
            residentID: residentID
        ),
           projection.enabledStages.contains(stored.currentStage),
           stored.revision > 0,
           stored.validEvidenceIDs.count
                == Set(stored.validEvidenceIDs).count,
           Set(stored.validEvidenceIDs).isSubset(
                of: projection.allowedEvidenceTypes
           ),
           Set(stored.validEvidenceIDs).isDisjoint(
                with: projection.forbiddenEvidenceTypes
           ) {
            return stored
        }

        let state = RuntimeRelationshipInstanceState(
            residentID: residentID,
            currentStage: projection.defaultStage
        )
        do {
            try relationshipStateStore.save(state)
            return state
        } catch {
            return RuntimeRelationshipInstanceState(
                residentID: residentID,
                currentStage: projection.defaultStage,
                lastTransitionReason: "persistence_failed"
            )
        }
    }

    private func relationshipUserControl(
        for input: String
    ) -> RelationshipUserControl? {
        let normalized = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let controls: [([String], RelationshipUserControl)] = [
            (
                [
                    "关闭关系演进",
                    "停止关系演进",
                    "disable relationship progression"
                ],
                .disable
            ),
            (
                [
                    "重置关系",
                    "恢复初识",
                    "reset relationship"
                ],
                .reset
            ),
            (
                [
                    "关系回退",
                    "退回上一个关系阶段",
                    "downgrade relationship"
                ],
                .downgrade
            ),
            (
                [
                    "拒绝关系升级",
                    "不要升级关系",
                    "不同意关系升级",
                    "撤回关系确认",
                    "撤回关系升级",
                    "reject relationship upgrade",
                    "revoke relationship confirmation"
                ],
                .rejectUpgrade
            )
        ]
        return controls.first {
            phrases, _ in phrases.contains {
                normalized.contains($0)
            }
        }?.1
    }

    private func currentRelationshipDecision(
        decision: String = "no_change",
        reason: String = "no_valid_evidence"
    ) -> RuntimeRelationshipDecision {
        guard currentRelationshipProgressionProjection != nil,
              let state = currentRelationshipState else {
            return .unavailable
        }
        return RuntimeRelationshipDecision(
            stageID: state.currentStage.rawValue,
            evidenceIDs: state.validEvidenceIDs,
            decision: decision,
            reason: reason
        )
    }

    private func applyRelationshipUserControl(
        _ control: RelationshipUserControl?
    ) -> RuntimeRelationshipDecision {
        guard let control else {
            return currentRelationshipDecision(
                reason: "no_user_control"
            )
        }
        guard let projection = currentRelationshipProgressionProjection,
              var state = currentRelationshipState else {
            return .unavailable
        }

        let decision: String
        let reason: String
        switch control {
        case .disable:
            state.enabled = false
            state.validEvidenceIDs = []
            decision = "disabled"
            reason = "user_disabled_progression"
        case .reset:
            state.currentStage = projection.resetTarget
            state.enabled = true
            state.validEvidenceIDs = []
            decision = "reset"
            reason = "user_reset_to_initial"
        case .downgrade:
            if let previous = state.currentStage.previous {
                state.currentStage = previous
                decision = "downgraded"
                reason = "user_requested_downgrade"
            } else {
                decision = "no_change"
                reason = "already_at_initial_stage"
            }
            state.validEvidenceIDs = []
        case .rejectUpgrade:
            state.validEvidenceIDs = []
            decision = "upgrade_rejected"
            reason = "user_rejected_upgrade"
        }
        return persistRelationshipState(
            state,
            decision: decision,
            reason: reason
        )
    }

    private func evaluateRelationshipEvidence(
        _ candidates: [ProviderRelationshipEvidenceCandidate]
    ) -> RuntimeRelationshipDecision {
        guard let projection = currentRelationshipProgressionProjection,
              var state = currentRelationshipState else {
            return .unavailable
        }
        guard state.enabled else {
            return currentRelationshipDecision(
                decision: "no_change",
                reason: "relationship_progression_disabled"
            )
        }

        let confirmedCandidates = candidates.filter {
            !$0.requiresUserConfirmation
        }
        guard !confirmedCandidates.isEmpty else {
            return currentRelationshipDecision(
                decision: "evidence_ignored",
                reason: candidates.isEmpty
                    ? "no_valid_evidence"
                    : "user_confirmation_required"
            )
        }

        let detectedUserEvidence = Set(
            confirmedCandidates.compactMap { candidate -> String? in
                let evidenceSource = candidate.evidenceSource
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                guard candidate.evidenceDetected,
                      evidenceSource == "explicit_user_expression" else {
                    return nil
                }
                return candidate.evidenceType
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
            }
        )
        guard detectedUserEvidence.isDisjoint(
            with: projection.forbiddenEvidenceTypes
        ),
        !detectedUserEvidence.contains(
            "user_requested_downgrade_or_reset"
        ) else {
            return currentRelationshipDecision(
                decision: "evidence_ignored",
                reason: "forbidden_evidence_present"
            )
        }

        let evidenceIDs = Set(confirmedCandidates.compactMap {
            candidate -> String? in
            let evidenceType = candidate.evidenceType
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let evidenceSource = candidate.evidenceSource
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard candidate.evidenceDetected,
                  evidenceSource == "explicit_user_expression",
                  projection.allowedEvidenceTypes.contains(evidenceType),
                  !projection.forbiddenEvidenceTypes.contains(evidenceType),
                  evidenceType != "user_requested_downgrade_or_reset",
                  evidenceType
                    != RuntimeRelationshipProgressionProjection
                        .reservedStageID else {
                return nil
            }
            return evidenceType
        })

        guard !evidenceIDs.isEmpty else {
            return currentRelationshipDecision(
                decision: "evidence_ignored",
                reason: "no_valid_evidence"
            )
        }

        guard let nextStage = state.currentStage.next,
              projection.enabledStages.contains(nextStage) else {
            return currentRelationshipDecision(
                decision: "no_change",
                reason: "highest_enabled_stage_reached"
            )
        }

        let existingEvidence = Set(state.validEvidenceIDs)
        let novelEvidence = evidenceIDs.subtracting(existingEvidence)
        guard !novelEvidence.isEmpty else {
            return currentRelationshipDecision(
                decision: "evidence_ignored",
                reason: "no_new_independent_evidence"
            )
        }
        let combinedEvidence = existingEvidence.union(evidenceIDs)
        let traceEvidenceIDs = combinedEvidence.sorted()
        if relationshipEvidenceSatisfiesTransition(
            from: state.currentStage,
            existingEvidence: existingEvidence,
            novelEvidence: novelEvidence,
            combinedEvidence: combinedEvidence
        ) {
            state.currentStage = nextStage
            state.validEvidenceIDs = []
            return persistRelationshipState(
                state,
                decision: "upgraded",
                reason: "evidence_combination_satisfied",
                decisionEvidenceIDs: traceEvidenceIDs
            )
        }

        state.validEvidenceIDs = traceEvidenceIDs
        return persistRelationshipState(
            state,
            decision: "evidence_recorded",
            reason: "evidence_combination_incomplete"
        )
    }

    private func relationshipEvidenceSatisfiesTransition(
        from stage: RuntimeRelationshipStage,
        existingEvidence: Set<String>,
        novelEvidence: Set<String>,
        combinedEvidence: Set<String>
    ) -> Bool {
        guard !existingEvidence.isEmpty,
              !novelEvidence.isEmpty,
              combinedEvidence.count >= 2 else {
            return false
        }

        let explicitRelationshipEvidence = Set([
            "explicit_willingness_to_continue",
            "explicit_familiarity_or_trust",
            "user_confirmed_relationship_change"
        ])
        switch stage {
        case .initialAcquaintance:
            return !combinedEvidence.isDisjoint(
                with: explicitRelationshipEvidence
            )
        case .growingFamiliarity:
            return combinedEvidence.contains(
                "explicit_willingness_to_continue"
            ) && combinedEvidence.count >= 2
        case .stableCompanionship:
            return combinedEvidence.contains(
                "explicit_familiarity_or_trust"
            ) && combinedEvidence.count >= 2
        case .trustedRelationship:
            return false
        }
    }

    private func persistRelationshipState(
        _ pendingState: RuntimeRelationshipInstanceState,
        decision: String,
        reason: String,
        decisionEvidenceIDs: [String]? = nil
    ) -> RuntimeRelationshipDecision {
        var state = pendingState
        state.lastTransitionReason = reason
        state.updatedAt = Date()
        state.revision += 1
        do {
            try relationshipStateStore.save(state)
            currentRelationshipState = state
            realtimeSpeechContextSourceRevision &+= 1
            return RuntimeRelationshipDecision(
                stageID: state.currentStage.rawValue,
                evidenceIDs:
                    decisionEvidenceIDs ?? state.validEvidenceIDs,
                decision: decision,
                reason: reason
            )
        } catch {
            return currentRelationshipDecision(
                decision: "persistence_failed",
                reason: "relationship_state_not_updated"
            )
        }
    }

    private func evaluateNarrativeMemoryCandidates(
        _ candidates: [ProviderNarrativeMemoryCandidate],
        session: RuntimeSessionContext,
        userControl: RuntimeNarrativeMemoryUserControl? = nil
    ) -> [RuntimeNarrativeMemoryDecision] {
        guard !candidates.isEmpty,
              let projection = currentNarrativeMemoryProjection,
              projection.enabled else {
            return []
        }
        if userControl == .doNotRemember
            || userControl == .forget
            || userControl == .clearAll {
            return candidates.map {
                rejectedNarrativeMemoryDecision(
                    candidateID: safeNarrativeCandidateID(
                        $0.candidateID
                    ),
                    memoryType: $0.memoryType,
                    reason: "user_control_preempted_candidate"
                )
            }
        }

        let existingSnapshot: RuntimeNarrativeMemoryStoreSnapshot?
        do {
            existingSnapshot = try narrativeMemoryStore.load(
                residentID: session.residentID
            )
        } catch {
            return candidates.map {
                rejectedNarrativeMemoryDecision(
                    candidateID: safeNarrativeCandidateID(
                        $0.candidateID
                    ),
                    memoryType: nil,
                    reason: "store_unavailable"
                )
            }
        }

        var records = existingSnapshot?.records ?? []
        var outcomes = [RuntimeNarrativeMemoryCandidateOutcome]()
        for candidate in candidates {
            outcomes.append(
                evaluateNarrativeMemoryCandidate(
                    candidate,
                    projection: projection,
                    session: session,
                    userControl: userControl,
                    records: &records
                )
            )
        }

        guard outcomes.contains(where: \.didMutateStore) else {
            return outcomes.map(\.decision)
        }
        do {
            try narrativeMemoryStore.save(
                RuntimeNarrativeMemoryStoreSnapshot(
                    residentID: session.residentID,
                    records: records
                )
            )
            realtimeSpeechContextSourceRevision &+= 1
            return outcomes.map(\.decision)
        } catch {
            return outcomes.map { outcome in
                guard outcome.didMutateStore else {
                    return outcome.decision
                }
                return rejectedNarrativeMemoryDecision(
                    candidateID: outcome.decision.candidateID,
                    memoryType: outcome.decision.memoryType,
                    reason: "persistence_failed"
                )
            }
        }
    }

    private func evaluateNarrativeMemoryCandidate(
        _ candidate: ProviderNarrativeMemoryCandidate,
        projection: RuntimeNarrativeMemoryProjection,
        session: RuntimeSessionContext,
        userControl: RuntimeNarrativeMemoryUserControl?,
        records: inout [RuntimeNarrativeMemoryRecord]
    ) -> RuntimeNarrativeMemoryCandidateOutcome {
        guard let normalized = normalizedNarrativeMemoryCandidate(
            candidate,
            projection: projection,
            userControl: userControl
        ) else {
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: rejectedNarrativeMemoryDecision(
                    candidateID: safeNarrativeCandidateID(
                        candidate.candidateID
                    ),
                    memoryType: RuntimeNarrativeMemoryType(
                        rawValue: candidate.memoryType
                            .trimmingCharacters(
                                in: .whitespacesAndNewlines
                            )
                            .lowercased()
                    )?.rawValue,
                    reason: narrativeMemoryCandidateRejectionReason(
                        candidate,
                        projection: projection
                    )
                ),
                didMutateStore: false
            )
        }

        if permanentlyForbiddenNarrativeContentCategory(
            in: normalized.summary
        ) != nil {
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: rejectedNarrativeMemoryDecision(
                    candidateID: normalized.candidateID,
                    memoryType: normalized.memoryType.rawValue,
                    reason: "permanently_forbidden_content"
                ),
                didMutateStore: false
            )
        }
        if !normalized.sensitivityFlags.isDisjoint(
            with: projection.sensitivityPolicy
                .permanentlyForbiddenCategories
        ) {
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: rejectedNarrativeMemoryDecision(
                    candidateID: normalized.candidateID,
                    memoryType: normalized.memoryType.rawValue,
                    reason: "permanently_forbidden_content"
                ),
                didMutateStore: false
            )
        }
        if !normalized.sensitivityFlags.isDisjoint(
            with: projection.forbiddenContentRules
        ) {
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: rejectedNarrativeMemoryDecision(
                    candidateID: normalized.candidateID,
                    memoryType: normalized.memoryType.rawValue,
                    reason: "forbidden_content"
                ),
                didMutateStore: false
            )
        }

        switch normalized.consentSignal {
        case "forget_requested":
            return deleteNarrativeMemory(
                normalized,
                records: &records
            )
        case "user_correction":
            return supersedeNarrativeMemory(
                normalized,
                session: session,
                records: &records
            )
        case "consent_missing":
            return rejectNarrativeMemoryCandidate(
                normalized,
                session: session,
                reason: "consent_required",
                records: &records
            )
        case "consent_rejected":
            return rejectNarrativeMemoryCandidate(
                normalized,
                session: session,
                reason: "consent_rejected",
                records: &records
            )
        case "not_required",
             "explicit_remember_request",
             "explicit_consent":
            break
        default:
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: rejectedNarrativeMemoryDecision(
                    candidateID: normalized.candidateID,
                    memoryType: normalized.memoryType.rawValue,
                    reason: "invalid_consent_signal"
                ),
                didMutateStore: false
            )
        }

        if !normalized.sensitivityFlags.isEmpty,
           normalized.consentSignal != "explicit_remember_request",
           normalized.consentSignal != "explicit_consent" {
            return rejectNarrativeMemoryCandidate(
                normalized,
                session: session,
                reason: "consent_required",
                records: &records
            )
        }
        return acceptOrMergeNarrativeMemory(
            normalized,
            session: session,
            records: &records
        )
    }

    private func normalizedNarrativeMemoryCandidate(
        _ candidate: ProviderNarrativeMemoryCandidate,
        projection: RuntimeNarrativeMemoryProjection,
        userControl: RuntimeNarrativeMemoryUserControl?
    ) -> RuntimeNormalizedNarrativeMemoryCandidate? {
        let candidateID = safeNarrativeCandidateID(
            candidate.candidateID
        )
        let rawMemoryType = candidate.memoryType
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let summary = candidate.summary.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let evidenceSource = candidate.evidenceSource
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let inputClassification = candidate.inputClassification
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        var consentSignal = candidate.consentSignal
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if userControl == .remember {
            consentSignal = "explicit_remember_request"
        } else if userControl == .correct {
            consentSignal = "user_correction"
        }
        let sourceTurnIDs = Array(Set(
            candidate.sourceTurnIDs.map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty }
        )).sorted()
        let sensitivityFlags = Set(
            candidate.sensitivityFlags.map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
            }.filter { !$0.isEmpty }
        )

        guard candidateID != "invalid_candidate",
              let memoryType = RuntimeNarrativeMemoryType(
                  rawValue: rawMemoryType
              ),
              projection.allowedMemoryTypes.contains(memoryType),
              !summary.isEmpty,
              summary.count <= 500,
              !sourceTurnIDs.isEmpty,
              sourceTurnIDs.count <= 16,
              evidenceSource == "explicit_user_statement",
              inputClassification == "explicit_memory_worthy",
              !consentSignal.isEmpty else {
            return nil
        }
        return RuntimeNormalizedNarrativeMemoryCandidate(
            candidateID: candidateID,
            memoryType: memoryType,
            summary: summary,
            sourceTurnIDs: sourceTurnIDs,
            consentSignal: consentSignal,
            sensitivityFlags: sensitivityFlags
        )
    }

    private func narrativeMemoryCandidateRejectionReason(
        _ candidate: ProviderNarrativeMemoryCandidate,
        projection: RuntimeNarrativeMemoryProjection
    ) -> String {
        let rawMemoryType = candidate.memoryType
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if RuntimeNarrativeMemoryType(rawValue: rawMemoryType) == nil {
            return "memory_type_not_allowed"
        }
        let evidenceSource = candidate.evidenceSource
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let inputClassification = candidate.inputClassification
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if evidenceSource != "explicit_user_statement"
            || projection.candidateEvidenceRules.excludedInputs
                .contains(inputClassification)
            || inputClassification != "explicit_memory_worthy" {
            return "source_not_eligible"
        }
        return "invalid_candidate"
    }

    private func acceptOrMergeNarrativeMemory(
        _ candidate: RuntimeNormalizedNarrativeMemoryCandidate,
        session: RuntimeSessionContext,
        records: inout [RuntimeNarrativeMemoryRecord]
    ) -> RuntimeNarrativeMemoryCandidateOutcome {
        if let index = records.firstIndex(where: {
            $0.status == .active
                && $0.type == candidate.memoryType
                && (
                    normalizedNarrativeSummary($0.summary)
                        == normalizedNarrativeSummary(
                            candidate.summary
                        )
                    || Set($0.sourceTurnIDs)
                        == Set(candidate.sourceTurnIDs)
                )
        }) {
            let existing = records[index]
            records[index] = RuntimeNarrativeMemoryRecord(
                memoryID: existing.memoryID,
                residentID: existing.residentID,
                type: existing.type,
                summary: existing.summary,
                sourceSessionID: existing.sourceSessionID,
                sourceTurnIDs: Array(Set(
                    existing.sourceTurnIDs
                        + candidate.sourceTurnIDs
                )).sorted(),
                status: .active,
                consentState: existing.consentState,
                createdAt: existing.createdAt,
                updatedAt: Date(),
                supersedesMemoryID: existing.supersedesMemoryID
            )
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: RuntimeNarrativeMemoryDecision(
                    candidateID: candidate.candidateID,
                    memoryID: existing.memoryID,
                    memoryType: existing.type.rawValue,
                    decision: .merge,
                    reason: "duplicate_merged"
                ),
                didMutateStore: true
            )
        }

        let record = activeNarrativeMemoryRecord(
            candidate,
            session: session,
            supersedesMemoryID: nil
        )
        records.append(record)
        return RuntimeNarrativeMemoryCandidateOutcome(
            decision: RuntimeNarrativeMemoryDecision(
                candidateID: candidate.candidateID,
                memoryID: record.memoryID,
                memoryType: record.type.rawValue,
                decision: .accept,
                reason: "candidate_accepted"
            ),
            didMutateStore: true
        )
    }

    private func supersedeNarrativeMemory(
        _ candidate: RuntimeNormalizedNarrativeMemoryCandidate,
        session: RuntimeSessionContext,
        records: inout [RuntimeNarrativeMemoryRecord]
    ) -> RuntimeNarrativeMemoryCandidateOutcome {
        guard let index = records.indices
            .filter({
                records[$0].status == .active
                    && records[$0].type == candidate.memoryType
            })
            .max(by: {
                records[$0].updatedAt < records[$1].updatedAt
            }) else {
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: rejectedNarrativeMemoryDecision(
                    candidateID: candidate.candidateID,
                    memoryType: candidate.memoryType.rawValue,
                    reason: "supersession_target_not_found"
                ),
                didMutateStore: false
            )
        }
        let existing = records[index]
        records[index] = RuntimeNarrativeMemoryRecord(
            memoryID: existing.memoryID,
            residentID: existing.residentID,
            type: existing.type,
            summary: existing.summary,
            sourceSessionID: existing.sourceSessionID,
            sourceTurnIDs: existing.sourceTurnIDs,
            status: .superseded,
            consentState: existing.consentState,
            createdAt: existing.createdAt,
            updatedAt: Date(),
            supersedesMemoryID: existing.supersedesMemoryID
        )
        let replacement = activeNarrativeMemoryRecord(
            candidate,
            session: session,
            supersedesMemoryID: existing.memoryID
        )
        records.append(replacement)
        return RuntimeNarrativeMemoryCandidateOutcome(
            decision: RuntimeNarrativeMemoryDecision(
                candidateID: candidate.candidateID,
                memoryID: replacement.memoryID,
                memoryType: replacement.type.rawValue,
                decision: .supersede,
                reason: "latest_user_correction"
            ),
            didMutateStore: true
        )
    }

    private func deleteNarrativeMemory(
        _ candidate: RuntimeNormalizedNarrativeMemoryCandidate,
        records: inout [RuntimeNarrativeMemoryRecord]
    ) -> RuntimeNarrativeMemoryCandidateOutcome {
        let exactIndex = records.firstIndex(where: {
            $0.status == .active
                && $0.type == candidate.memoryType
                && normalizedNarrativeSummary($0.summary)
                    == normalizedNarrativeSummary(candidate.summary)
        })
        let latestTypeIndex = records.indices
            .filter {
                records[$0].status == .active
                    && records[$0].type == candidate.memoryType
            }
            .max {
                records[$0].updatedAt < records[$1].updatedAt
            }
        guard let index = exactIndex ?? latestTypeIndex else {
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: rejectedNarrativeMemoryDecision(
                    candidateID: candidate.candidateID,
                    memoryType: candidate.memoryType.rawValue,
                    reason: "deletion_target_not_found"
                ),
                didMutateStore: false
            )
        }
        let existing = records[index]
        records[index] = RuntimeNarrativeMemoryRecord(
            memoryID: existing.memoryID,
            residentID: existing.residentID,
            type: existing.type,
            summary: existing.summary,
            sourceSessionID: existing.sourceSessionID,
            sourceTurnIDs: existing.sourceTurnIDs,
            status: .deleted,
            consentState: .granted,
            createdAt: existing.createdAt,
            updatedAt: Date(),
            supersedesMemoryID: existing.supersedesMemoryID
        )
        return RuntimeNarrativeMemoryCandidateOutcome(
            decision: RuntimeNarrativeMemoryDecision(
                candidateID: candidate.candidateID,
                memoryID: existing.memoryID,
                memoryType: existing.type.rawValue,
                decision: .delete,
                reason: "user_forget_request"
            ),
            didMutateStore: true
        )
    }

    private func rejectNarrativeMemoryCandidate(
        _ candidate: RuntimeNormalizedNarrativeMemoryCandidate,
        session: RuntimeSessionContext,
        reason: String,
        records: inout [RuntimeNarrativeMemoryRecord]
    ) -> RuntimeNarrativeMemoryCandidateOutcome {
        if let existing = records.first(where: {
            $0.status == .rejected
                && $0.type == candidate.memoryType
                && Set($0.sourceTurnIDs)
                    == Set(candidate.sourceTurnIDs)
        }) {
            return RuntimeNarrativeMemoryCandidateOutcome(
                decision: RuntimeNarrativeMemoryDecision(
                    candidateID: candidate.candidateID,
                    memoryID: existing.memoryID,
                    memoryType: existing.type.rawValue,
                    decision: .reject,
                    reason: "duplicate_rejected"
                ),
                didMutateStore: false
            )
        }
        let now = Date()
        let record = RuntimeNarrativeMemoryRecord(
            memoryID: UUID().uuidString.lowercased(),
            residentID: session.residentID,
            type: candidate.memoryType,
            summary: "[redacted]",
            sourceSessionID: session.sessionID.rawValue,
            sourceTurnIDs: candidate.sourceTurnIDs,
            status: .rejected,
            consentState: .rejected,
            createdAt: now,
            updatedAt: now,
            supersedesMemoryID: nil
        )
        records.append(record)
        return RuntimeNarrativeMemoryCandidateOutcome(
            decision: RuntimeNarrativeMemoryDecision(
                candidateID: candidate.candidateID,
                memoryID: record.memoryID,
                memoryType: record.type.rawValue,
                decision: .reject,
                reason: reason
            ),
            didMutateStore: true
        )
    }

    private func activeNarrativeMemoryRecord(
        _ candidate: RuntimeNormalizedNarrativeMemoryCandidate,
        session: RuntimeSessionContext,
        supersedesMemoryID: String?
    ) -> RuntimeNarrativeMemoryRecord {
        let now = Date()
        let consentState: RuntimeNarrativeMemoryConsentState =
            candidate.consentSignal == "not_required"
                ? .notRequired
                : .granted
        return RuntimeNarrativeMemoryRecord(
            memoryID: UUID().uuidString.lowercased(),
            residentID: session.residentID,
            type: candidate.memoryType,
            summary: candidate.summary,
            sourceSessionID: session.sessionID.rawValue,
            sourceTurnIDs: candidate.sourceTurnIDs,
            status: .active,
            consentState: consentState,
            createdAt: now,
            updatedAt: now,
            supersedesMemoryID: supersedesMemoryID
        )
    }

    private func rejectedNarrativeMemoryDecision(
        candidateID: String,
        memoryType: String?,
        reason: String
    ) -> RuntimeNarrativeMemoryDecision {
        RuntimeNarrativeMemoryDecision(
            candidateID: candidateID,
            memoryID: nil,
            memoryType: memoryType,
            decision: .reject,
            reason: reason
        )
    }

    private func safeNarrativeCandidateID(_ value: String) -> String {
        let normalized = value.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard normalized.range(
            of: "^[A-Za-z0-9._:-]{1,128}$",
            options: .regularExpression
        ) != nil else {
            return "invalid_candidate"
        }
        return normalized
    }

    private func normalizedNarrativeSummary(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private func permanentlyForbiddenNarrativeContentCategory(
        in summary: String
    ) -> String? {
        let patterns: [(String, String)] = [
            ("password", #"(?i)(password|passcode|密码|口令)\s*[:：是为]?"#),
            (
                "verification_code",
                #"(?i)(verification[ _-]?code|one[ _-]?time[ _-]?code|otp|验证码|校验码)\s*[:：是为]?"#
            ),
            (
                "api_key",
                #"(?i)(api[ _-]?key|access[ _-]?token|secret[ _-]?key|sk-[a-z0-9_-]{8,})\s*[:：是为]?"#
            ),
            (
                "payment_credential",
                #"(?i)(payment[ _-]?credential|card[ _-]?number|credit[ _-]?card|cvv|支付凭据|银行卡号|信用卡号)\s*[:：是为]?"#
            ),
            (
                "precise_identity_credential",
                #"(?i)(passport[ _-]?number|identity[ _-]?number|身份证号|护照号)\s*[:：是为]?"#
            ),
            (
                "authentication_information",
                #"(?i)(authentication[ _-]?information|auth[ _-]?token|login[ _-]?credential|认证信息|登录凭据)\s*[:：是为]?"#
            )
        ]
        return patterns.first {
            summary.range(
                of: $0.1,
                options: .regularExpression
            ) != nil
        }?.0
    }

    func configureTextProvider(profile: ProviderProfile) -> ProviderRequestError? {
        let error = executionEngine.configureTextProvider(profile: profile)
        if error == nil {
            activeExpressionRequestID = nil
        }
        #if DEBUG
        if error == nil {
            runtimeOrchestrationProviderMetadata = profile.enabled
                ? RuntimeOrchestrationProviderMetadata(
                    providerID: profile.providerID,
                    modelID: profile.modelID,
                    adapterType: profile.adapterType
                )
                : nil
        }
        #endif
        return error
    }

    func configureNativeSpeechProvider(
        profile: NativeSpeechProviderProfile
    ) -> NativeSpeechError? {
        executionEngine.configureNativeSpeechProvider(profile: profile)
    }

    #if DEBUG
    func testNativeSpeechConnectivity(
        profile: NativeSpeechProviderProfile
    ) async -> Result<Void, NativeSpeechError> {
        if let error = configureNativeSpeechProvider(profile: profile) {
            return .failure(error)
        }
        do {
            let interaction = try await startNativeSpeechInteraction()
            let created = try await receiveNativeSpeechEvent(
                interactionID: interaction.id
            )
            guard case .accepted(let createdEvent) = created,
                  createdEvent.kind == .connected else {
                throw NativeSpeechError.invalidEvent
            }
            let updated = try await receiveNativeSpeechEvent(
                interactionID: interaction.id
            )
            guard case .accepted(let updatedEvent) = updated,
                  updatedEvent.kind == .sessionUpdated else {
                throw NativeSpeechError.invalidEvent
            }
            try await closeActiveNativeSpeechInteraction()
            return .success(())
        } catch let error as NativeSpeechError {
            try? await closeActiveNativeSpeechInteraction()
            return .failure(error)
        } catch {
            try? await closeActiveNativeSpeechInteraction()
            return .failure(.transportFailure)
        }
    }
    #endif

    func startNativeSpeechInteraction() async throws -> NativeSpeechInteraction {
        await waitForRuntimeSessionReplacementCleanup()
        guard let session = sessionContext,
              currentResidentIdentity?.residentID == session.residentID,
              let providerProfileID =
                executionEngine.configuredNativeSpeechProfileID() else {
            throw NativeSpeechError.unavailable
        }

        let interaction = NativeSpeechInteraction(
            residentID: session.residentID,
            sessionID: session.sessionID.rawValue,
            providerProfileID: providerProfileID
        )
        guard let compiledContext = compiledResidentDialogueContext(
            currentUserInput: ""
        ) else {
            throw NativeSpeechError.unavailable
        }
        let refreshReason = RealtimeSpeechContextRefreshReason.interactionStarted
        let compilationKey = RealtimeSpeechContextCompilationKey(
            interactionID: interaction.id,
            refreshReason: refreshReason,
            sourceRevision: realtimeSpeechContextSourceRevision,
            currentUserInput: ""
        )
        let contextProjection = try realtimeSpeechContextCompiler.compile(
            context: compiledContext.context,
            interaction: interaction,
            refreshReason: refreshReason
        )
        guard let brainLease = activeBrainLeaseGate.acquire(
            residentID: session.residentID,
            runtimeSessionID: session.sessionID.rawValue,
            route: .nativeSpeech,
            generation: .nativeInteraction(interaction.id)
        ) else {
            throw NativeSpeechError.invalidConfiguration
        }
        guard nativeSpeechInteractionGate.reserve(
            interaction,
            contextProjection: contextProjection,
            compilationKey: compilationKey
        ) else {
            activeBrainLeaseGate.release(brainLease)
            throw NativeSpeechError.invalidConfiguration
        }

        guard activeBrainLeaseGate.beginProviderStart(for: brainLease) else {
            nativeSpeechInteractionGate.clear(matching: interaction.id)
            throw NativeSpeechError.cancelled
        }
        var startError: Error?
        do {
            try await executionEngine.startNativeSpeech(
                interaction: interaction,
                contextProjection: contextProjection,
                tools: runtimeToolDefinitions
            )
        } catch {
            startError = error
        }
        activeBrainLeaseGate.finishProviderStart(for: brainLease)
        if let startError {
            nativeSpeechInteractionGate.clear(matching: interaction.id)
            guard activeBrainLeaseGate.isCurrent(brainLease) else {
                throw NativeSpeechError.cancelled
            }
            try? await executionEngine.cancelNativeSpeech(
                interactionID: interaction.id,
                reason: .interrupted
            )
            if await settleNativeSpeechProvider(
                interactionID: interaction.id
            ) {
                activeBrainLeaseGate.release(brainLease)
            }
            throw startError
        }

        guard sessionContext == session,
              nativeSpeechInteractionGate.current()?.id == interaction.id,
              activeBrainLeaseGate.isCurrent(brainLease) else {
            nativeSpeechInteractionGate.clear(matching: interaction.id)
            resetRuntimeToolState(route: .nativeSpeech)
            if activeBrainLeaseGate.isCurrent(brainLease) {
                try? await executionEngine.cancelNativeSpeech(
                    interactionID: interaction.id,
                    reason: .superseded
                )
                if await settleNativeSpeechProvider(
                    interactionID: interaction.id
                ) {
                    activeBrainLeaseGate.release(brainLease)
                }
            }
            throw NativeSpeechError.cancelled
        }

        let active = NativeSpeechInteraction(
            id: interaction.id,
            residentID: interaction.residentID,
            sessionID: interaction.sessionID,
            providerProfileID: interaction.providerProfileID,
            lifecycleState: .active
        )
        guard nativeSpeechInteractionGate.activate(active) else {
            resetRuntimeToolState(route: .nativeSpeech)
            try? await executionEngine.cancelNativeSpeech(
                interactionID: interaction.id,
                reason: .superseded
            )
            if await settleNativeSpeechProvider(
                interactionID: interaction.id
            ) {
                activeBrainLeaseGate.release(brainLease)
            }
            throw NativeSpeechError.cancelled
        }
        return active
    }

    func startNativeSpeechInput(
        captureGeneration: UInt64
    ) async throws -> NativeSpeechInputBinding {
        let interaction = try await startNativeSpeechInteraction()
        let binding = NativeSpeechInputBinding(
            interactionID: interaction.id,
            residentID: interaction.residentID,
            sessionID: interaction.sessionID,
            captureGeneration: captureGeneration
        )
        nativeSpeechInputGate.activate(binding)
        let stateTransition = realtimeSpeechStateMachine.start(
            interaction: interaction
        )
        resetRuntimeToolState(route: .nativeSpeech)
        lastCommittedNativeSpeechTurn = nil
        lastAppliedNativeSpeechUserControls = nil
        realtimeSpeechSubtitleStateMachine.start(
            interactionID: interaction.id,
            turnNumber: stateTransition.snapshot.currentTurnNumber
        )
        scheduleRealtimeSpeechGuard(for: interaction)
        return binding
    }

    nonisolated func sendNativeSpeechInput(
        _ payload: NativeSpeechAudioPayload,
        context: NativeSpeechInputFrameContext
    ) async throws -> NativeSpeechInputFrameDisposition {
        guard let brainLease = activeBrainLeaseGate.current(
            residentID: context.binding.residentID,
            runtimeSessionID: context.binding.sessionID,
            route: .nativeSpeech,
            generation: .nativeInteraction(
                context.binding.interactionID
            )
        ), nativeSpeechInputGate.accepts(payload, context: context) else {
            return .rejectedStale
        }
        try await executionEngine.sendNativeSpeechAudio(payload)
        guard activeBrainLeaseGate.isCurrent(brainLease) else {
            return .rejectedStale
        }
        return .forwarded
    }

    func stopNativeSpeechInput(
        binding: NativeSpeechInputBinding,
        reason: NativeSpeechCancellationReason
    ) async throws {
        let wasCurrentInput = nativeSpeechInputGate.invalidate(
            binding: binding
        )
        if nativeSpeechInteractionGate.current()?.id
            == binding.interactionID {
            try await cancelActiveNativeSpeechInteraction(reason: reason)
            return
        }
        guard !wasCurrentInput,
              nativeSpeechInteractionGate.current() == nil else {
            return
        }
        realtimeSpeechGuardScheduler.cancel()
        realtimeSpeechStateMachine.stop(
            interactionID: binding.interactionID,
            reason: reason
        )
    }

    func closeNativeSpeechInput(
        binding: NativeSpeechInputBinding
    ) async throws {
        let wasCurrentInput = nativeSpeechInputGate.invalidate(
            binding: binding
        )
        if nativeSpeechInteractionGate.current()?.id
            == binding.interactionID {
            try await closeActiveNativeSpeechInteraction()
            return
        }
        guard !wasCurrentInput,
              nativeSpeechInteractionGate.current() == nil else {
            return
        }
        try await executionEngine.closeNativeSpeech(
            interactionID: binding.interactionID
        )
    }

    func sendNativeSpeechAudio(
        _ payload: NativeSpeechAudioPayload
    ) async throws {
        guard let interaction = nativeSpeechInteractionGate.current(),
              interaction.id == payload.interactionID,
              let brainLease = currentNativeSpeechBrainLease(
                interaction: interaction
              ) else {
            throw NativeSpeechError.interactionMismatch
        }
        try await executionEngine.sendNativeSpeechAudio(payload)
        guard activeBrainLeaseGate.isCurrent(brainLease) else {
            throw NativeSpeechError.interactionMismatch
        }
    }

    func receiveNativeSpeechEvent(
        interactionID: NativeSpeechInteractionID
    ) async throws -> NativeSpeechEventDisposition {
        guard let initialInteraction = nativeSpeechInteractionGate.current(),
              initialInteraction.id == interactionID,
              let brainLease = currentNativeSpeechBrainLease(
                interaction: initialInteraction
              ) else {
            recordNativeSpeechRuntimeRejection(
                eventKind: nil,
                interactionID: interactionID,
                stateBefore: realtimeSpeechStateMachine.snapshot(),
                stateAfter: realtimeSpeechStateMachine.snapshot(),
                disposition: .rejectedStale
            )
            return .rejectedStale
        }
        do {
            let event = try await executionEngine.receiveNativeSpeechEvent(
                interactionID: interactionID
            )
            guard let interaction = nativeSpeechInteractionGate.current(),
                  interaction.id == interactionID,
                  activeBrainLeaseGate.isCurrent(brainLease) else {
                recordNativeSpeechRuntimeRejection(
                    eventKind: event.kind,
                    interactionID: interactionID,
                    stateBefore: realtimeSpeechStateMachine.snapshot(),
                    stateAfter: realtimeSpeechStateMachine.snapshot(),
                    disposition: .rejectedStale
                )
                return .rejectedStale
            }
            let stateBefore = realtimeSpeechStateMachine.snapshot()
            let turnIdentity = NativeSpeechToolTurnIdentity(
                interactionID: interaction.id,
                turnNumber: stateBefore.currentTurnNumber,
                turnGeneration:
                    realtimeSpeechSubtitleStateMachine.snapshot()
                        .turnGeneration
            )
            if case .responseCompleted = event.kind,
               var toolState = nativeSpeechToolTurnState,
               toolState.identity == turnIdentity {
                toolState.responseBoundaryReceived = true
                nativeSpeechToolTurnState = toolState
                recordNativeSpeechToolDiagnostic(
                    category: "tool_response_segment_boundary",
                    identity: turnIdentity,
                    disposition: "awaiting_safe_continuation"
                )
                try await continueNativeSpeechToolTurnIfReady(
                    interaction: interaction
                )
                guard activeBrainLeaseGate.isCurrent(brainLease) else {
                    return .rejectedStale
                }
                return .accepted(event)
            }
            var stateTransition: RealtimeSpeechTransitionResult?
            var requiresInterruptCommit = false
            if realtimeSpeechStateMachine.tracks(interaction) {
                let transition = realtimeSpeechStateMachine.transition(
                    event: event,
                    interaction: interaction,
                    nowNanoseconds: DispatchTime.now().uptimeNanoseconds
                )
                stateTransition = transition
                switch transition.disposition {
                case .rejectedStale:
                    recordRejectedSubtitleEventIfNeeded(
                        event.kind,
                        disposition: .rejectedStale
                    )
                    recordNativeSpeechRuntimeRejection(
                        eventKind: event.kind,
                        interactionID: interactionID,
                        stateBefore: stateBefore,
                        stateAfter: transition.snapshot,
                        disposition: .rejectedStale
                    )
                    return .rejectedStale
                case .rejectedLate:
                    recordRejectedSubtitleEventIfNeeded(
                        event.kind,
                        disposition: .rejectedLate
                    )
                    recordNativeSpeechRuntimeRejection(
                        eventKind: event.kind,
                        interactionID: interactionID,
                        stateBefore: stateBefore,
                        stateAfter: transition.snapshot,
                        disposition: .rejectedLate
                    )
                    return .rejectedLate
                case .rejectedOutOfOrder:
                    recordRejectedSubtitleEventIfNeeded(
                        event.kind,
                        disposition: .rejectedOutOfOrder
                    )
                    recordNativeSpeechRuntimeRejection(
                        eventKind: event.kind,
                        interactionID: interactionID,
                        stateBefore: stateBefore,
                        stateAfter: transition.snapshot,
                        disposition: .rejectedOutOfOrder
                    )
                    return .rejectedOutOfOrder
                case .applied, .ignoredDuplicate:
                    scheduleRealtimeSpeechGuard(for: interaction)
                }
                requiresInterruptCommit =
                    transition.effect == .interruptProvider
            }
            if case .outputAudio = event.kind,
               stateTransition?.disposition == .applied
                    || stateTransition?.disposition == .ignoredDuplicate {
                nativeSpeechTurnsWithOutputAudio.insert(turnIdentity)
                if var toolState = nativeSpeechToolTurnState,
                   toolState.identity == turnIdentity {
                    toolState.waitsForPlaybackDrain = true
                    toolState.playbackDrained = false
                    nativeSpeechToolTurnState = toolState
                }
            }
            let disposition = nativeSpeechDisposition(
                for: event,
                expectedInteractionID: interactionID
            )
            if case .accepted = disposition,
               let subtitleDisposition = applyRealtimeSpeechSubtitleEvent(
                    event,
                    stateBefore: stateBefore,
                    transition: stateTransition
               ), subtitleDisposition != .accepted {
                switch subtitleDisposition {
                case .rejectedStale:
                    recordNativeSpeechRuntimeRejection(
                        eventKind: event.kind,
                        interactionID: interactionID,
                        stateBefore: stateBefore,
                        stateAfter: realtimeSpeechStateMachine.snapshot(),
                        disposition: .rejectedStale
                    )
                    return .rejectedStale
                case .rejectedLate:
                    recordNativeSpeechRuntimeRejection(
                        eventKind: event.kind,
                        interactionID: interactionID,
                        stateBefore: stateBefore,
                        stateAfter: realtimeSpeechStateMachine.snapshot(),
                        disposition: .rejectedLate
                    )
                    return .rejectedLate
                case .rejectedRevision, .rejectedFinalLocked,
                     .rejectedDuplicate, .rejectedOutOfOrder:
                    recordNativeSpeechRuntimeRejection(
                        eventKind: event.kind,
                        interactionID: interactionID,
                        stateBefore: stateBefore,
                        stateAfter: realtimeSpeechStateMachine.snapshot(),
                        disposition: .rejectedOutOfOrder
                    )
                    return .rejectedOutOfOrder
                case .accepted:
                    break
                }
            }
            let currentToolTurnIdentity = NativeSpeechToolTurnIdentity(
                interactionID: interaction.id,
                turnNumber: realtimeSpeechStateMachine.snapshot()
                    .currentTurnNumber,
                turnGeneration: realtimeSpeechSubtitleStateMachine.snapshot()
                    .turnGeneration
            )
            if currentToolTurnIdentity != turnIdentity,
               realtimeSpeechSubtitleStateMachine.snapshot()
                    .lastClosureReason != .completed {
                pruneStaleNativeSpeechToolCallHistory(
                    retaining: currentToolTurnIdentity
                )
            }
            if case .accepted(let acceptedEvent) = disposition,
               case .finalTranscript = acceptedEvent.kind {
                pruneStaleNativeSpeechToolCallHistory(
                    retaining: currentToolTurnIdentity
                )
            }
            if case .accepted(let acceptedEvent) = disposition,
               case .toolRequestCandidate(let request) =
                    acceptedEvent.kind {
                await handleNativeSpeechToolRequest(
                    request,
                    interaction: interaction,
                    identity: turnIdentity
                )
                guard activeBrainLeaseGate.isCurrent(brainLease) else {
                    return .rejectedStale
                }
            }
            if case .accepted(let acceptedEvent) = disposition,
               case .finalTranscript(let transcript) = acceptedEvent.kind {
                applyNativeSpeechUserFinalControls(
                    interaction: interaction,
                    userFinal: transcript
                )
                try await refreshNativeSpeechContext(
                    interactionID: interactionID,
                    currentUserInput: transcript,
                    reason: .finalTranscript
                )
                guard activeBrainLeaseGate.isCurrent(brainLease) else {
                    return .rejectedStale
                }
            }
            if requiresInterruptCommit {
                let subtitleSnapshot =
                    realtimeSpeechSubtitleStateMachine.snapshot()
                guard nativeSpeechInteractionGate.setPendingInterrupt(
                    interactionID: interactionID,
                    turnNumber: realtimeSpeechStateMachine.snapshot()
                        .currentTurnNumber,
                    turnGeneration: subtitleSnapshot.turnGeneration
                ) else {
                    recordNativeSpeechRuntimeRejection(
                        eventKind: event.kind,
                        interactionID: interactionID,
                        stateBefore: stateBefore,
                        stateAfter: realtimeSpeechStateMachine.snapshot(),
                        disposition: .rejectedStale
                    )
                    return .rejectedStale
                }
            }
            if case .accepted = disposition,
               nativeSpeechEventIsTerminal(event) {
                if await settleNativeSpeechProvider(
                    interactionID: interactionID
                ) {
                    releaseNativeSpeechBrainLease(
                        interactionID: interactionID
                    )
                }
            }
            return disposition
        } catch let error as NativeSpeechError {
            guard nativeSpeechInteractionGate.current()?.id
                    == interactionID,
                  activeBrainLeaseGate.isCurrent(brainLease) else {
                return .rejectedStale
            }
            await failActiveNativeSpeechInteraction(
                interactionID: interactionID,
                error: error
            )
            throw error
        } catch {
            guard nativeSpeechInteractionGate.current()?.id
                    == interactionID,
                  activeBrainLeaseGate.isCurrent(brainLease) else {
                return .rejectedStale
            }
            await failActiveNativeSpeechInteraction(
                interactionID: interactionID,
                error: .transportFailure
            )
            throw NativeSpeechError.transportFailure
        }
    }

    func commitNativeSpeechInterrupt(
        interactionID: NativeSpeechInteractionID,
        turnNumber: UInt64,
        turnGeneration: UInt64
    ) async throws -> Bool {
        guard let interaction = nativeSpeechInteractionGate.current(),
              interaction.id == interactionID,
              currentNativeSpeechBrainLease(
                interaction: interaction
              ) != nil,
              nativeSpeechInteractionGate.claimPendingInterrupt(
            interactionID: interactionID,
            turnNumber: turnNumber,
            turnGeneration: turnGeneration
        ) else {
            return false
        }
        do {
            try await executionEngine.cancelNativeSpeech(
                interactionID: interactionID,
                reason: .interrupted
            )
            return true
        } catch let error as NativeSpeechError {
            await failActiveNativeSpeechInteraction(
                interactionID: interactionID,
                error: error
            )
            throw error
        } catch {
            await failActiveNativeSpeechInteraction(
                interactionID: interactionID,
                error: .transportFailure
            )
            throw NativeSpeechError.transportFailure
        }
    }

    func handleNativeSpeechPlaybackEvent(
        _ event: RealtimeSpeechPlaybackEvent
    ) async -> RealtimeSpeechTransitionDisposition {
        guard let interaction = nativeSpeechInteractionGate.current(),
              interaction.id == event.interactionID,
              currentNativeSpeechBrainLease(
                interaction: interaction
              ) != nil else {
            recordNativeSpeechRuntimeRejection(
                eventKind: nil,
                interactionID: event.interactionID,
                stateBefore: realtimeSpeechStateMachine.snapshot(),
                stateAfter: realtimeSpeechStateMachine.snapshot(),
                disposition: .rejectedStale,
                category: "playback_\(Self.playbackEventCategory(event.kind))"
            )
            return .rejectedStale
        }
        let stateBefore = realtimeSpeechStateMachine.snapshot()
        let transition = realtimeSpeechStateMachine.transition(
            playbackEvent: event,
            interaction: interaction,
            nowNanoseconds: DispatchTime.now().uptimeNanoseconds
        )
        switch transition.disposition {
        case .applied, .ignoredDuplicate:
            scheduleRealtimeSpeechGuard(for: interaction)
        case .rejectedStale, .rejectedLate, .rejectedOutOfOrder:
            recordNativeSpeechRuntimeRejection(
                eventKind: nil,
                interactionID: event.interactionID,
                stateBefore: stateBefore,
                stateAfter: transition.snapshot,
                disposition: transition.disposition,
                category: "playback_\(Self.playbackEventCategory(event.kind))"
            )
            break
        }
        if transition.disposition == .applied,
           case .completed = event.kind {
            let identity = NativeSpeechToolTurnIdentity(
                interactionID: interaction.id,
                turnNumber: stateBefore.currentTurnNumber,
                turnGeneration:
                    realtimeSpeechSubtitleStateMachine.snapshot()
                        .turnGeneration
            )
            nativeSpeechTurnsWithOutputAudio.remove(identity)
            if var toolState = nativeSpeechToolTurnState,
               toolState.identity == identity {
                toolState.playbackDrained = true
                nativeSpeechToolTurnState = toolState
                do {
                    try await continueNativeSpeechToolTurnIfReady(
                        interaction: interaction
                    )
                } catch let error as NativeSpeechError {
                    await failActiveNativeSpeechInteraction(
                        interactionID: interaction.id,
                        error: error
                    )
                } catch {
                    await failActiveNativeSpeechInteraction(
                        interactionID: interaction.id,
                        error: .transportFailure
                    )
                }
            }
        }
        if transition.disposition == .applied {
            if transition.snapshot.lastTransitionReason
                    == .responseCompleted,
               transition.snapshot.currentTurnNumber
                    > stateBefore.currentTurnNumber {
                let subtitleDisposition =
                    realtimeSpeechSubtitleStateMachine.completeTurn(
                        interactionID: interaction.id,
                        completedTurnNumber: stateBefore.currentTurnNumber,
                        nextTurnNumber:
                            transition.snapshot.currentTurnNumber
                    )
                if subtitleDisposition == .accepted {
                    commitCompletedNativeSpeechTurn(
                        interaction: interaction,
                        completedTurnNumber: stateBefore.currentTurnNumber
                    )
                }
            } else if case .failed = event.kind {
                _ = realtimeSpeechSubtitleStateMachine.terminate(
                    interactionID: interaction.id,
                    reason: .failed
                )
            }
        }
        guard transition.effect == .terminateProvider else {
            return transition.disposition
        }
        realtimeSpeechGuardScheduler.cancel()
        resetRuntimeToolState(route: .nativeSpeech)
        nativeSpeechInteractionGate.clear(matching: interaction.id)
        invalidateNativeSpeechInput(for: interaction.id)
        try? await executionEngine.cancelNativeSpeech(
            interactionID: interaction.id,
            reason: .interrupted
        )
        if await settleNativeSpeechProvider(
            interactionID: interaction.id
        ) {
            releaseNativeSpeechBrainLease(interactionID: interaction.id)
        }
        return transition.disposition
    }

    private func applyRealtimeSpeechSubtitleEvent(
        _ event: NativeSpeechEvent,
        stateBefore: RealtimeSpeechStateSnapshot,
        transition: RealtimeSpeechTransitionResult?
    ) -> RealtimeSpeechSubtitleDisposition? {
        guard realtimeSpeechSubtitleStateMachine.tracks(
            event.interactionID
        ) else {
            return nil
        }
        let stateAfter = transition?.snapshot
            ?? realtimeSpeechStateMachine.snapshot()
        switch event.kind {
        case .partialTranscript(let text):
            return realtimeSpeechSubtitleStateMachine
                .applyProviderTranscript(
                    interactionID: event.interactionID,
                    turnNumber: stateAfter.currentTurnNumber,
                    direction: .user,
                    contentState: .partial,
                    text: text
                ).disposition
        case .finalTranscript(let text):
            return realtimeSpeechSubtitleStateMachine
                .applyProviderTranscript(
                    interactionID: event.interactionID,
                    turnNumber: stateAfter.currentTurnNumber,
                    direction: .user,
                    contentState: .final,
                    text: text
                ).disposition
        case .outputText(let text, let isFinal):
            return realtimeSpeechSubtitleStateMachine
                .applyProviderTranscript(
                    interactionID: event.interactionID,
                    turnNumber: stateAfter.currentTurnNumber,
                    direction: .resident,
                    contentState: isFinal ? .final : .partial,
                    text: text
                ).disposition
        case .inputSpeechStarted
            where transition?.effect == .interruptProvider:
            return realtimeSpeechSubtitleStateMachine.interrupt(
                interactionID: event.interactionID,
                interruptedTurnNumber: stateBefore.currentTurnNumber,
                nextTurnNumber: stateAfter.currentTurnNumber
            )
        case .responseCompleted:
            if stateAfter.lastTransitionReason == .responseCompleted,
               stateAfter.currentTurnNumber > stateBefore.currentTurnNumber {
                let disposition =
                    realtimeSpeechSubtitleStateMachine.completeTurn(
                        interactionID: event.interactionID,
                        completedTurnNumber: stateBefore.currentTurnNumber,
                        nextTurnNumber: stateAfter.currentTurnNumber
                    )
                if disposition == .accepted,
                   let interaction = nativeSpeechInteractionGate.current() {
                    commitCompletedNativeSpeechTurn(
                        interaction: interaction,
                        completedTurnNumber: stateBefore.currentTurnNumber
                    )
                }
                return disposition
            } else if transition?.disposition == .ignoredDuplicate {
                realtimeSpeechSubtitleStateMachine.recordRejectedEvent(
                    .rejectedDuplicate
                )
                return .rejectedDuplicate
            }
            return .accepted
        case .turnFailed:
            return realtimeSpeechSubtitleStateMachine.failTurn(
                interactionID: event.interactionID,
                failedTurnNumber: stateBefore.currentTurnNumber,
                nextTurnNumber: stateAfter.currentTurnNumber
            )
        case .cancelled:
            return realtimeSpeechSubtitleStateMachine.terminate(
                interactionID: event.interactionID,
                reason: .cancelled
            )
        case .failed:
            return realtimeSpeechSubtitleStateMachine.terminate(
                interactionID: event.interactionID,
                reason: .failed
            )
        case .closed:
            return realtimeSpeechSubtitleStateMachine.terminate(
                interactionID: event.interactionID,
                reason: .closed
            )
        case .connected, .sessionUpdated, .inputSpeechStarted,
             .inputSpeechEnded, .thinking, .outputAudio,
             .toolRequestCandidate:
            return nil
        }
    }

    private func commitCompletedNativeSpeechTurn(
        interaction: NativeSpeechInteraction,
        completedTurnNumber: UInt64
    ) {
        let subtitle = realtimeSpeechSubtitleStateMachine.snapshot()
        guard subtitle.lastClosureReason == .completed,
              let completed = subtitle.lastCompleted,
              completed.turnNumber == completedTurnNumber,
              let userFinal = completed.userFinal?.trimmingCharacters(
                  in: .whitespacesAndNewlines
              ),
              !userFinal.isEmpty,
              let residentFinal = completed.residentFinal?.trimmingCharacters(
                  in: .whitespacesAndNewlines
              ),
              !residentFinal.isEmpty,
              let session = sessionContext,
              session.residentID == interaction.residentID,
              session.sessionID.rawValue == interaction.sessionID,
              let brainLease = currentNativeSpeechBrainLease(
                interaction: interaction
              ) else {
            return
        }
        let identity = NativeSpeechTurnCommitIdentity(
            interactionID: interaction.id,
            turnNumber: completed.turnNumber,
            turnGeneration: completed.turnGeneration
        )
        guard lastCommittedNativeSpeechTurn != identity else { return }
        lastCommittedNativeSpeechTurn = identity

        let nativeTurnID = [
            interaction.id.rawValue.uuidString.lowercased(),
            String(completed.turnNumber),
            String(completed.turnGeneration)
        ].joined(separator: ":")
        guard commitCanonicalResidentTurn(
            canonicalResidentTurn(
                lease: brainLease,
                turnID: nativeTurnID,
                responseID: "\(nativeTurnID):response",
                userInputReference: userFinal,
                residentResponseText: residentFinal,
                completionState: .deliveryCompleted
            ),
            lease: brainLease,
            session: session
        ) else {
            return
        }
        let toolIdentity = NativeSpeechToolTurnIdentity(
            interactionID: identity.interactionID,
            turnNumber: identity.turnNumber,
            turnGeneration: identity.turnGeneration
        )
        if handledRuntimeToolCalls.contains(where: {
            $0.nativeSpeechTurn == toolIdentity
        }) {
            recordNativeSpeechToolDiagnostic(
                category: "tool_formal_turn_completed",
                identity: toolIdentity,
                disposition: "committed"
            )
        }
        pruneCompletedNativeSpeechToolCallHistory(toolIdentity)
    }

    private func pruneCompletedNativeSpeechToolCallHistory(
        _ identity: NativeSpeechToolTurnIdentity
    ) {
        guard !runtimeToolExecutionTasks.keys.contains(where: {
            $0.nativeSpeechTurn == identity
        }) else {
            recordNativeSpeechToolDiagnostic(
                category: "tool_call_history_prune_deferred",
                identity: identity,
                disposition: "pending_execution"
            )
            return
        }
        let retained = handledRuntimeToolCalls.filter {
            $0.nativeSpeechTurn != identity
        }
        let removedCount = handledRuntimeToolCalls.count
            - retained.count
        guard removedCount > 0 else { return }
        handledRuntimeToolCalls = Set(retained)
        recordNativeSpeechToolDiagnostic(
            category: "tool_call_history_pruned",
            identity: identity,
            disposition: "completed_turn_removed:\(removedCount)"
        )
    }

    private func pruneStaleNativeSpeechToolCallHistory(
        retaining identity: NativeSpeechToolTurnIdentity
    ) {
        invalidateStaleNativeSpeechToolExecutions(retaining: identity)
        invalidateStaleNativeSpeechToolPermissions(retaining: identity)
        discardStaleNativeSpeechToolTurnState(retaining: identity)
        nativeSpeechTurnsWithOutputAudio = Set(
            nativeSpeechTurnsWithOutputAudio.filter { $0 == identity }
        )
        let retained = handledRuntimeToolCalls.filter {
            $0.nativeSpeechTurn == nil || $0.nativeSpeechTurn == identity
        }
        let removedCount = handledRuntimeToolCalls.count
            - retained.count
        guard removedCount > 0 else { return }
        handledRuntimeToolCalls = Set(retained)
        recordNativeSpeechToolDiagnostic(
            category: "tool_call_history_pruned",
            identity: identity,
            disposition: "stale_turn_removed:\(removedCount)"
        )
    }

    private func invalidateStaleNativeSpeechToolExecutions(
        retaining identity: NativeSpeechToolTurnIdentity
    ) {
        let staleIdentities = runtimeToolExecutionTasks.keys.compactMap {
            callIdentity -> RuntimeToolCallIdentity? in
            guard let turn = callIdentity.nativeSpeechTurn,
                  turn != identity else { return nil }
            return callIdentity
        }
        for callIdentity in staleIdentities {
            runtimeToolExecutionTasks.removeValue(
                forKey: callIdentity
            )?.cancel()
            guard let turn = callIdentity.nativeSpeechTurn else { continue }
            recordNativeSpeechToolDiagnostic(
                category: "tool_execution_stale",
                identity: turn,
                disposition: "turn_invalidated"
            )
        }
    }

    private func invalidateStaleNativeSpeechToolPermissions(
        retaining identity: NativeSpeechToolTurnIdentity
    ) {
        let staleIdentities = Set(
            pendingRuntimeToolPermissions.keys.compactMap {
                callIdentity -> RuntimeToolCallIdentity? in
                guard let turn = callIdentity.nativeSpeechTurn,
                      turn != identity else { return nil }
                return callIdentity
            } + runtimeToolPermissionTasks.keys.compactMap {
                callIdentity -> RuntimeToolCallIdentity? in
                guard let turn = callIdentity.nativeSpeechTurn,
                      turn != identity else { return nil }
                return callIdentity
            }
        )
        for callIdentity in staleIdentities {
            let context = pendingRuntimeToolPermissions.removeValue(
                forKey: callIdentity
            )
            runtimeToolPermissionTasks.removeValue(
                forKey: callIdentity
            )?.cancel()
            guard let context,
                  let turn = callIdentity.nativeSpeechTurn else { continue }
            recordNativeSpeechToolDiagnostic(
                category: "tool_permission_stale",
                identity: turn,
                disposition: "turn_invalidated",
                correlationHash: context.permissionRequest.correlationHash,
                toolName: context.permissionRequest.toolName
            )
        }
    }

    private func discardStaleNativeSpeechToolTurnState(
        retaining identity: NativeSpeechToolTurnIdentity
    ) {
        nativeSpeechToolContinuationClaimLock.lock()
        defer { nativeSpeechToolContinuationClaimLock.unlock() }
        guard nativeSpeechToolTurnState?.identity != identity else { return }
        nativeSpeechToolTurnState = nil
    }

    private func applyNativeSpeechUserFinalControls(
        interaction: NativeSpeechInteraction,
        userFinal: String
    ) {
        guard let session = sessionContext,
              session.residentID == interaction.residentID,
              session.sessionID.rawValue == interaction.sessionID,
              currentNativeSpeechBrainLease(
                interaction: interaction
              ) != nil else {
            return
        }
        let identity = NativeSpeechTurnCommitIdentity(
            interactionID: interaction.id,
            turnNumber: realtimeSpeechStateMachine.snapshot()
                .currentTurnNumber,
            turnGeneration: realtimeSpeechSubtitleStateMachine.snapshot()
                .turnGeneration
        )
        guard lastAppliedNativeSpeechUserControls != identity else { return }
        lastAppliedNativeSpeechUserControls = identity

        _ = applyRelationshipUserControl(
            relationshipUserControl(for: userFinal)
        )
        _ = applyNarrativeMemoryUserControl(
            narrativeMemoryUserControl(for: userFinal),
            input: userFinal,
            residentID: session.residentID
        )
    }

    private func recordRejectedSubtitleEventIfNeeded(
        _ eventKind: NativeSpeechEventKind,
        disposition: RealtimeSpeechSubtitleDisposition
    ) {
        switch eventKind {
        case .partialTranscript, .finalTranscript, .outputText,
             .responseCompleted, .turnFailed, .cancelled, .closed,
             .failed:
            realtimeSpeechSubtitleStateMachine.recordRejectedEvent(
                disposition
            )
        default:
            break
        }
    }

    private func recordNativeSpeechRuntimeRejection(
        eventKind: NativeSpeechEventKind?,
        interactionID: NativeSpeechInteractionID,
        stateBefore: RealtimeSpeechStateSnapshot,
        stateAfter: RealtimeSpeechStateSnapshot,
        disposition: RealtimeSpeechTransitionDisposition,
        category: String? = nil
    ) {
        nativeSpeechDiagnosticBuffer?.append(
            NativeSpeechInternalDiagnosticEvent(
                source: .runtime,
                category: category
                    ?? Self.nativeSpeechEventCategory(eventKind),
                interactionShortID: String(
                    interactionID.rawValue.uuidString.prefix(8)
                ),
                turnNumber: stateAfter.currentTurnNumber,
                turnGeneration:
                    realtimeSpeechSubtitleStateMachine.snapshot()
                        .turnGeneration,
                stateBefore: stateBefore.state.rawValue,
                stateAfter: stateAfter.state.rawValue,
                disposition: disposition.rawValue,
                errorCode: stateAfter.lastStandardError
            )
        )
    }

    @MainActor
    private func handleNativeSpeechToolRequest(
        _ request: NativeSpeechToolRequest,
        interaction: NativeSpeechInteraction,
        identity: NativeSpeechToolTurnIdentity
    ) async {
        await handleRuntimeToolCall(.nativeSpeech(
            request: request,
            interaction: interaction,
            turn: identity
        ))
    }

    @MainActor
    private func handleRuntimeToolCall(
        _ call: RuntimeToolCallContext
    ) async {
        let callIdentity = call.identity
        if case .realtimeResidentBrain(let candidate) = call,
           !runtimeRealtimeToolCandidateIsCurrent(candidate) {
            recordRuntimeToolDiagnostic(
                category: "tool_request_stale",
                call: call,
                disposition: "rejected",
                toolName: call.toolName
            )
            return
        }
        guard handledRuntimeToolCalls.insert(callIdentity).inserted else {
            recordRuntimeToolDiagnostic(
                category: "tool_request_duplicate",
                call: call,
                disposition: "ignored"
            )
            if pendingRuntimeToolPermissions[callIdentity] != nil {
                recordRuntimeToolDiagnostic(
                    category: "tool_permission_duplicate",
                    call: call,
                    disposition: "ignored",
                    toolName: call.toolName
                )
            }
            return
        }

        if case .nativeSpeech(_, _, let turn) = call {
            stageNativeSpeechToolCall(
                callID: callIdentity.callID,
                identity: turn
            )
        }

        guard let argumentsObject =
                Self.runtimeToolArgumentsObject(call.arguments) else {
            recordRuntimeToolDiagnostic(
                category: "tool_request_rejected",
                call: call,
                disposition: "invalid_arguments"
            )
            await deliverRuntimeToolError(
                "invalid_arguments",
                call: call
            )
            return
        }
        guard let definition = runtimeToolDefinitions.first(where: {
            $0.name == call.toolName
        }) else {
            recordRuntimeToolDiagnostic(
                category: "tool_request_rejected",
                call: call,
                disposition: "unknown_tool"
            )
            await deliverRuntimeToolError("unknown_tool", call: call)
            return
        }
        guard Self.runtimeToolArguments(
            argumentsObject,
            satisfy: definition.parametersJSON
        ) else {
            recordRuntimeToolDiagnostic(
                category: "tool_request_rejected",
                call: call,
                disposition: "invalid_arguments",
                toolName: definition.name
            )
            await deliverRuntimeToolError(
                "invalid_arguments",
                call: call
            )
            return
        }
        guard runtimeToolExecutionTasks.count
                + runtimeToolPermissionTasks.count
                < Self.runtimeToolExecutionCapacity else {
            recordRuntimeToolDiagnostic(
                category: "tool_request_rejected",
                call: call,
                disposition: "executor_busy",
                toolName: definition.name
            )
            await deliverRuntimeToolError("executor_busy", call: call)
            return
        }

        switch definition.permission {
        case .permissionFree:
            await scheduleRuntimeToolExecution(
                call,
                definition: definition
            )
        case .requiresPermission:
            await scheduleRuntimeToolPermission(
                call,
                definition: definition
            )
        }
    }

    @MainActor
    private func deliverRuntimeToolError(
        _ code: String,
        call: RuntimeToolCallContext
    ) async {
        await deliverRuntimeToolOutput(
            Self.runtimeToolErrorOutput(code),
            isError: true,
            call: call
        )
    }

    @MainActor
    private func scheduleRuntimeToolExecution(
        _ call: RuntimeToolCallContext,
        definition: RuntimeToolDefinition
    ) async {
        guard runtimeToolExecutionTasks.count
                + runtimeToolPermissionTasks.count
                < Self.runtimeToolExecutionCapacity else {
            recordRuntimeToolDiagnostic(
                category: "tool_request_rejected",
                call: call,
                disposition: "executor_busy",
                toolName: definition.name
            )
            await deliverRuntimeToolError("executor_busy", call: call)
            return
        }

        let callIdentity = call.identity
        let executor = runtimeToolExecutor
        let executionRequest = RuntimeToolExecutionRequest(
            identity: callIdentity,
            toolName: call.toolName,
            arguments: call.arguments,
            correlationHash: call.correlationHash
        )
        let taskStartGate = RuntimeToolTaskStartGate()
        let attemptID = UUID()
        let worker = Task { @MainActor [weak self] in
            await taskStartGate.wait()
            guard !Task.isCancelled else { return }
            let outcome: RuntimeToolExecutionOutcome
            do {
                outcome = .success(
                    try await executor.execute(executionRequest)
                )
            } catch {
                outcome = .failed
            }
            guard !Task.isCancelled else { return }
            await self?.completeRuntimeToolExecution(
                outcome,
                call: call,
                definition: definition,
                callIdentity: callIdentity,
                attemptID: attemptID
            )
        }
        let timeout = Task { @MainActor [weak self] in
            await taskStartGate.wait()
            do {
                try await Task.sleep(for: definition.executionTimeout)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await self?.completeRuntimeToolExecution(
                .timedOut,
                call: call,
                definition: definition,
                callIdentity: callIdentity,
                attemptID: attemptID
            )
        }
        runtimeToolExecutionTasks[callIdentity] =
            RuntimeToolExecutionAttempt(
                id: attemptID,
                worker: worker,
                timeout: timeout
            )
        await taskStartGate.open()
        recordRuntimeToolDiagnostic(
            category: "tool_execution_scheduled",
            call: call,
            disposition: "scheduled",
            toolName: definition.name
        )
    }

    @MainActor
    private func scheduleRuntimeToolPermission(
        _ call: RuntimeToolCallContext,
        definition: RuntimeToolDefinition
    ) async {
        let callIdentity = call.identity
        let permissionRequest = RuntimeToolPermissionRequest(
            identity: callIdentity,
            toolName: definition.name,
            permission: definition.permission,
            displaySummary: definition.description,
            state: .pending,
            correlationHash: call.correlationHash
        )
        pendingRuntimeToolPermissions[callIdentity] =
            RuntimeToolPermissionContext(
                permissionRequest: permissionRequest,
                call: call,
                definition: definition
            )
        let resolver = runtimeToolPermissionResolver
        let taskStartGate = RuntimeToolTaskStartGate()
        let permissionTask = Task { @MainActor [weak self] in
            await taskStartGate.wait()
            guard !Task.isCancelled else { return }
            let decision = await resolver.resolve(permissionRequest)
            guard !Task.isCancelled else { return }
            await self?.completeRuntimeToolPermission(
                decision,
                request: permissionRequest
            )
        }
        runtimeToolPermissionTasks[callIdentity] = permissionTask
        await taskStartGate.open()
        recordRuntimeToolDiagnostic(
            category: "tool_permission_requested",
            call: call,
            disposition: "pending",
            toolName: definition.name
        )
    }

    @MainActor
    private func completeRuntimeToolPermission(
        _ decision: RuntimeToolPermissionDecision,
        request: RuntimeToolPermissionRequest
    ) async {
        let callIdentity = request.identity
        runtimeToolPermissionTasks[callIdentity] = nil
        guard let context = pendingRuntimeToolPermissions.removeValue(
            forKey: callIdentity
        ) else {
            recordRuntimeToolAudit(
                category: runtimeToolCallIdentityIsCurrent(callIdentity)
                    ? "tool_permission_duplicate"
                    : "tool_permission_stale",
                identity: callIdentity,
                disposition: "ignored",
                toolName: request.toolName
            )
            return
        }
        guard runtimeToolCallIsCurrent(context.call),
              handledRuntimeToolCalls.contains(callIdentity) else {
            recordRuntimeToolDiagnostic(
                category: "tool_permission_stale",
                call: context.call,
                disposition: "discarded",
                toolName: request.toolName
            )
            return
        }

        switch decision {
        case .approved:
            recordRuntimeToolDiagnostic(
                category: "tool_permission_approved",
                call: context.call,
                disposition: "approved",
                toolName: request.toolName
            )
            await scheduleRuntimeToolExecution(
                context.call,
                definition: context.definition
            )
        case .denied:
            await completeRuntimeToolPermissionRejection(
                code: "permission_denied",
                category: "tool_permission_denied",
                context: context
            )
        case .unavailable:
            await completeRuntimeToolPermissionRejection(
                code: "permission_unavailable",
                category: "tool_permission_unavailable",
                context: context
            )
        case .cancelled:
            await completeRuntimeToolPermissionRejection(
                code: "permission_cancelled",
                category: "tool_permission_cancelled",
                context: context
            )
        case .stale:
            await completeRuntimeToolPermissionRejection(
                code: "permission_stale",
                category: "tool_permission_stale",
                context: context
            )
        }
    }

    @MainActor
    private func completeRuntimeToolPermissionRejection(
        code: String,
        category: String,
        context: RuntimeToolPermissionContext
    ) async {
        let request = context.permissionRequest
        recordRuntimeToolDiagnostic(
            category: category,
            call: context.call,
            disposition: code,
            toolName: request.toolName
        )
        await deliverRuntimeToolError(code, call: context.call)
    }

    private func stageNativeSpeechToolCall(
        callID: String,
        identity: NativeSpeechToolTurnIdentity
    ) {
        var state = nativeSpeechToolTurnState
        if state?.identity != identity {
            state = NativeSpeechToolTurnState(
                identity: identity,
                outputs: [],
                pendingCallIDs: [],
                responseBoundaryReceived: false,
                waitsForPlaybackDrain:
                    nativeSpeechTurnsWithOutputAudio.contains(identity),
                playbackDrained: false,
                continuationRequested: false
            )
        }
        state?.pendingCallIDs.insert(callID)
        nativeSpeechToolTurnState = state
    }

    @MainActor
    private func completeRuntimeToolExecution(
        _ outcome: RuntimeToolExecutionOutcome,
        call: RuntimeToolCallContext,
        definition: RuntimeToolDefinition,
        callIdentity: RuntimeToolCallIdentity,
        attemptID: UUID
    ) async {
        guard let attempt = runtimeToolExecutionTasks[callIdentity],
              attempt.id == attemptID else { return }
        runtimeToolExecutionTasks[callIdentity] = nil
        switch outcome {
        case .timedOut:
            attempt.worker.cancel()
        case .success, .failed:
            attempt.timeout.cancel()
        }
        guard runtimeToolCallIsCurrent(call),
              handledRuntimeToolCalls.contains(callIdentity) else {
            recordRuntimeToolDiagnostic(
                category: "tool_execution_stale",
                call: call,
                disposition: "discarded",
                toolName: definition.name
            )
            return
        }
        let output: String
        let isError: Bool
        switch outcome {
        case .success(let value):
            output = value
            isError = false
            recordRuntimeToolDiagnostic(
                category: "tool_request_executed",
                call: call,
                disposition: "completed",
                toolName: definition.name
            )
            recordRuntimeToolDiagnostic(
                category: "tool_execution_completed",
                call: call,
                disposition: "completed",
                toolName: definition.name
            )
        case .timedOut:
            output = Self.runtimeToolErrorOutput("execution_timeout")
            isError = true
            recordRuntimeToolDiagnostic(
                category: "tool_execution_timeout",
                call: call,
                disposition: "execution_timeout",
                toolName: definition.name
            )
        case .failed:
            output = Self.runtimeToolErrorOutput("execution_failed")
            isError = true
            recordRuntimeToolDiagnostic(
                category: "tool_request_failed",
                call: call,
                disposition: "execution_failed",
                toolName: definition.name
            )
            recordRuntimeToolDiagnostic(
                category: "tool_execution_completed",
                call: call,
                disposition: "execution_failed",
                toolName: definition.name
            )
        }
        await deliverRuntimeToolOutput(
            output,
            isError: isError,
            call: call
        )
    }

    @MainActor
    private func deliverRuntimeToolOutput(
        _ output: String,
        isError: Bool,
        call: RuntimeToolCallContext
    ) async {
        switch call {
        case .nativeSpeech(let request, let interaction, let turn):
            await stageNativeSpeechToolOutput(
                NativeSpeechToolOutput(
                    callID: request.callID,
                    output: output
                ),
                interaction: interaction,
                identity: turn
            )
            do {
                try await continueNativeSpeechToolTurnIfReady(
                    interaction: interaction
                )
            } catch let error as NativeSpeechError {
                await failActiveNativeSpeechInteraction(
                    interactionID: interaction.id,
                    error: error
                )
            } catch {
                await failActiveNativeSpeechInteraction(
                    interactionID: interaction.id,
                    error: .transportFailure
                )
            }
        case .realtimeResidentBrain(let candidate):
            pendingRealtimeToolResults.append(PendingRealtimeToolResult(
                candidate: candidate,
                output: output,
                isError: isError
            ))
            startRealtimeToolResultDeliveryIfNeeded()
        }
    }

    @MainActor
    private func startRealtimeToolResultDeliveryIfNeeded() {
        guard realtimeToolResultDeliveryTask == nil else { return }
        let deliveryID = UUID()
        realtimeToolResultDeliveryID = deliveryID
        realtimeToolResultDeliveryTask = Task { @MainActor [weak self] in
            await self?.drainRealtimeToolResults(deliveryID: deliveryID)
        }
    }

    @MainActor
    private func drainRealtimeToolResults(deliveryID: UUID) async {
        defer {
            if realtimeToolResultDeliveryID == deliveryID {
                realtimeToolResultDeliveryID = nil
                realtimeToolResultDeliveryTask = nil
            }
        }
        while realtimeToolResultDeliveryID == deliveryID,
              !pendingRealtimeToolResults.isEmpty,
              !Task.isCancelled {
            let pending = pendingRealtimeToolResults.removeFirst()
            let candidate = pending.candidate
            guard runtimeToolCallIdentityIsCurrent(
                RuntimeToolCallIdentity(
                    realtime: candidate.identity,
                    callID: candidate.callID
                )
            ) else {
                recordRuntimeToolAudit(
                    category: "tool_result_stale",
                    identity: RuntimeToolCallIdentity(
                        realtime: candidate.identity,
                        callID: candidate.callID
                    ),
                    disposition: "discarded",
                    toolName: candidate.toolName
                )
                continue
            }
            let sequence = realtimeBrainToolResultSequence &+ 1
            let result = await submitRealtimeResidentBrainToolResult(
                RealtimeBrainToolResultCommand(
                    identity: candidate.identity,
                    sequence: sequence,
                    callID: candidate.callID,
                    output: pending.output,
                    isError: pending.isError
                )
            )
            guard realtimeToolResultDeliveryID == deliveryID,
                  !Task.isCancelled,
                  runtimeToolCallIdentityIsCurrent(
                    RuntimeToolCallIdentity(
                        realtime: candidate.identity,
                        callID: candidate.callID
                    )
                  ),
                  case .success = result else {
                recordRuntimeToolAudit(
                    category: "tool_result_rejected",
                    identity: RuntimeToolCallIdentity(
                        realtime: candidate.identity,
                        callID: candidate.callID
                    ),
                    disposition: "discarded",
                    toolName: candidate.toolName
                )
                continue
            }
            realtimeBrainToolResultSequence = sequence
            recordRuntimeToolAudit(
                category: "tool_result_submitted",
                identity: RuntimeToolCallIdentity(
                    realtime: candidate.identity,
                    callID: candidate.callID
                ),
                disposition: pending.isError ? "error" : "completed",
                toolName: candidate.toolName
            )
        }
    }

    private func stageNativeSpeechToolOutput(
        _ output: NativeSpeechToolOutput,
        interaction: NativeSpeechInteraction,
        identity: NativeSpeechToolTurnIdentity
    ) async {
        guard nativeSpeechToolTurnIsCurrent(
            identity,
            interaction: interaction
        ) else {
            recordNativeSpeechToolDiagnostic(
                category: "tool_execution_stale",
                identity: identity,
                disposition: "discarded"
            )
            return
        }
        var state = nativeSpeechToolTurnState
        if state?.identity != identity {
            state = NativeSpeechToolTurnState(
                identity: identity,
                outputs: [],
                pendingCallIDs: [],
                responseBoundaryReceived: false,
                waitsForPlaybackDrain:
                    nativeSpeechTurnsWithOutputAudio.contains(identity),
                playbackDrained: false,
                continuationRequested: false
            )
        }
        state?.pendingCallIDs.remove(output.callID)
        state?.outputs.append(output)
        nativeSpeechToolTurnState = state
    }

    private func continueNativeSpeechToolTurnIfReady(
        interaction: NativeSpeechInteraction
    ) async throws {
        guard let state = claimNativeSpeechToolContinuationIfReady() else {
            return
        }
        guard nativeSpeechToolTurnIsCurrent(
            state.identity,
            interaction: interaction
        ) else {
            discardNativeSpeechToolContinuationClaim(
                identity: state.identity
            )
            return
        }
        let transition = realtimeSpeechStateMachine.prepareToolContinuation(
            interaction: interaction,
            turnNumber: state.identity.turnNumber,
            nowNanoseconds: DispatchTime.now().uptimeNanoseconds
        )
        guard transition.disposition == .applied else {
            releaseNativeSpeechToolContinuationClaim(
                identity: state.identity
            )
            recordNativeSpeechToolDiagnostic(
                category: "tool_continuation_rejected",
                identity: state.identity,
                disposition: transition.disposition.rawValue
            )
            return
        }
        let subtitleDisposition = realtimeSpeechSubtitleStateMachine
            .prepareResidentContinuation(
                interactionID: interaction.id,
                turnNumber: state.identity.turnNumber,
                turnGeneration: state.identity.turnGeneration
            )
        guard subtitleDisposition == .accepted else {
            releaseNativeSpeechToolContinuationClaim(
                identity: state.identity
            )
            recordNativeSpeechToolDiagnostic(
                category: "tool_continuation_rejected",
                identity: state.identity,
                disposition: subtitleDisposition.rawValue
            )
            return
        }
        for output in state.outputs {
            try await executionEngine.submitNativeSpeechToolOutput(
                output,
                interactionID: interaction.id
            )
            guard nativeSpeechToolContinuationIsCurrent(
                state,
                interaction: interaction
            ) else {
                recordNativeSpeechToolDiagnostic(
                    category: "tool_continuation_stale",
                    identity: state.identity,
                    disposition: "terminated_after_output"
                )
                return
            }
        }
        try await executionEngine.requestNativeSpeechToolContinuation(
            interactionID: interaction.id
        )
        guard nativeSpeechToolContinuationIsCurrent(
            state,
            interaction: interaction
        ) else {
                recordNativeSpeechToolDiagnostic(
                    category: "tool_continuation_stale",
                    identity: state.identity,
                    disposition: "terminated_after_continuation_request"
                )
            return
        }
        recordNativeSpeechToolDiagnostic(
            category: "tool_continuation_started",
            identity: state.identity,
            disposition: "continuation_requested"
        )
        nativeSpeechTurnsWithOutputAudio.remove(state.identity)
        discardNativeSpeechToolContinuationClaim(identity: state.identity)
        scheduleRealtimeSpeechGuard(for: interaction)
    }

    private func nativeSpeechToolContinuationIsCurrent(
        _ state: NativeSpeechToolTurnState,
        interaction: NativeSpeechInteraction
    ) -> Bool {
        guard nativeSpeechToolTurnIsCurrent(
            state.identity,
            interaction: interaction
        ) else {
            return false
        }
        nativeSpeechToolContinuationClaimLock.lock()
        defer { nativeSpeechToolContinuationClaimLock.unlock() }
        return nativeSpeechToolTurnState?.identity == state.identity
            && nativeSpeechToolTurnState?.continuationRequested == true
    }

    private func runtimeToolCallIsCurrent(
        _ call: RuntimeToolCallContext
    ) -> Bool {
        guard handledRuntimeToolCalls.contains(call.identity) else {
            return false
        }
        switch call {
        case .nativeSpeech(let request, let interaction, let turn):
            return nativeSpeechToolTurnIsCurrent(
                turn,
                interaction: interaction
            )
                && nativeSpeechToolTurnState?.identity == turn
                && nativeSpeechToolTurnState?.pendingCallIDs.contains(
                    request.callID
                ) == true
        case .realtimeResidentBrain(let candidate):
            return runtimeRealtimeToolCandidateIsCurrent(candidate)
        }
    }

    private func runtimeRealtimeToolCandidateIsCurrent(
        _ candidate: RealtimeBrainToolCallCandidate
    ) -> Bool {
        candidate.identity.turnID != nil
            && candidate.identity.responseID != nil
            && currentRealtimeBrainLease(
                identity: candidate.identity.session
            ) != nil
            && realtimeBrainSessionGate.isCurrent(candidate.identity)
    }

    private func runtimeToolCallIdentityIsCurrent(
        _ identity: RuntimeToolCallIdentity
    ) -> Bool {
        switch identity.route {
        case .nativeSpeech(let turn):
            guard let interaction = nativeSpeechInteractionGate.current()
            else { return false }
            return nativeSpeechToolTurnIsCurrent(
                turn,
                interaction: interaction
            ) && handledRuntimeToolCalls.contains(identity)
        case .realtimeResidentBrain(let eventIdentity):
            return currentRealtimeBrainLease(
                identity: eventIdentity.session
            ) != nil
                && realtimeBrainSessionGate.isCurrent(eventIdentity)
                && handledRuntimeToolCalls.contains(identity)
        }
    }

    private func recordRuntimeToolDiagnostic(
        category: String,
        call: RuntimeToolCallContext,
        disposition: String,
        toolName: String? = nil
    ) {
        recordRuntimeToolAudit(
            category: category,
            identity: call.identity,
            disposition: disposition,
            toolName: toolName
        )
        guard case .nativeSpeech(let request, _, let turn) = call else {
            return
        }
        recordNativeSpeechToolDiagnostic(
            category: category,
            identity: turn,
            disposition: disposition,
            correlationHash: request.correlationHash,
            toolName: toolName
        )
    }

    private func recordRuntimeToolAudit(
        category: String,
        identity: RuntimeToolCallIdentity,
        disposition: String,
        toolName: String? = nil
    ) {
        let route: String
        let generation: UInt64
        switch identity.route {
        case .nativeSpeech(let turn):
            route = "native_speech"
            generation = turn.turnGeneration
        case .realtimeResidentBrain(let eventIdentity):
            route = "realtime_resident_brain"
            generation = eventIdentity.session.generation
            #if DEBUG && APPLE_VP_QWEN38_LAB
                nativeSpeechDiagnosticBuffer?.recordNativeVoiceAcceptance(
                    .init("tool_audit", session: eventIdentity.session, event: eventIdentity,
                          outcome: category + "/" + disposition)
                )
            #endif
        }
        runtimeToolAuditRecords.append(RuntimeToolAuditRecord(
            route: route,
            category: category,
            toolName: toolName,
            disposition: disposition,
            generation: generation
        ))
        if runtimeToolAuditRecords.count > Self.runtimeToolAuditCapacity {
            runtimeToolAuditRecords.removeFirst(
                runtimeToolAuditRecords.count - Self.runtimeToolAuditCapacity
            )
        }
    }

    private func claimNativeSpeechToolContinuationIfReady()
        -> NativeSpeechToolTurnState? {
        nativeSpeechToolContinuationClaimLock.lock()
        defer { nativeSpeechToolContinuationClaimLock.unlock() }
        guard var state = nativeSpeechToolTurnState,
              state.responseBoundaryReceived,
              state.pendingCallIDs.isEmpty,
              !pendingRuntimeToolPermissions.keys.contains(where: {
                  $0.nativeSpeechTurn == state.identity
              }),
              !runtimeToolPermissionTasks.keys.contains(where: {
                  $0.nativeSpeechTurn == state.identity
              }),
              !runtimeToolExecutionTasks.keys.contains(where: {
                  $0.nativeSpeechTurn == state.identity
              }),
              !state.outputs.isEmpty,
              !state.continuationRequested,
              !state.waitsForPlaybackDrain || state.playbackDrained else {
            return nil
        }
        state.continuationRequested = true
        nativeSpeechToolTurnState = state
        return state
    }

    private func releaseNativeSpeechToolContinuationClaim(
        identity: NativeSpeechToolTurnIdentity
    ) {
        nativeSpeechToolContinuationClaimLock.lock()
        defer { nativeSpeechToolContinuationClaimLock.unlock() }
        guard var state = nativeSpeechToolTurnState,
              state.identity == identity else {
            return
        }
        state.continuationRequested = false
        nativeSpeechToolTurnState = state
    }

    private func discardNativeSpeechToolContinuationClaim(
        identity: NativeSpeechToolTurnIdentity
    ) {
        nativeSpeechToolContinuationClaimLock.lock()
        defer { nativeSpeechToolContinuationClaimLock.unlock() }
        guard nativeSpeechToolTurnState?.identity == identity else {
            return
        }
        nativeSpeechToolTurnState = nil
    }

    private func nativeSpeechToolTurnIsCurrent(
        _ identity: NativeSpeechToolTurnIdentity,
        interaction: NativeSpeechInteraction
    ) -> Bool {
        guard nativeSpeechInteractionGate.current()?.id
                == identity.interactionID,
              interaction.id == identity.interactionID,
              currentNativeSpeechBrainLease(
                interaction: interaction
              ) != nil,
              realtimeSpeechStateMachine.snapshot().currentTurnNumber
                == identity.turnNumber,
              realtimeSpeechSubtitleStateMachine.snapshot().turnGeneration
                == identity.turnGeneration else {
            return false
        }
        return true
    }

    private func recordNativeSpeechToolDiagnostic(
        category: String,
        identity: NativeSpeechToolTurnIdentity,
        disposition: String,
        correlationHash: String? = nil,
        toolName: String? = nil
    ) {
        nativeSpeechDiagnosticBuffer?.append(
            NativeSpeechInternalDiagnosticEvent(
                source: .runtime,
                category: toolName.map { "\(category):\($0)" }
                    ?? category,
                interactionShortID: String(
                    identity.interactionID.rawValue.uuidString.prefix(8)
                ),
                turnNumber: identity.turnNumber,
                turnGeneration: identity.turnGeneration,
                stateBefore: realtimeSpeechStateMachine.snapshot()
                    .state.rawValue,
                stateAfter: realtimeSpeechStateMachine.snapshot()
                    .state.rawValue,
                disposition: disposition,
                itemCorrelationHash: correlationHash
            )
        )
    }

    private static func runtimeToolArgumentsObject(
        _ arguments: Data
    ) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: arguments))
            as? [String: Any]
    }

    private static func runtimeToolArguments(
        _ arguments: [String: Any],
        satisfy schemaData: Data
    ) -> Bool {
        guard let schema = try? JSONSerialization.jsonObject(
            with: schemaData
        ) as? [String: Any],
              (schema["type"] as? String).map({ $0 == "object" })
                ?? true else {
            return false
        }
        let required = schema["required"] as? [String] ?? []
        guard required.allSatisfy({ arguments[$0] != nil }) else {
            return false
        }
        guard let properties = schema["properties"]
                as? [String: [String: Any]] else {
            return true
        }
        for (name, value) in arguments {
            guard let property = properties[name],
                  let type = property["type"] as? String else {
                continue
            }
            let matches = switch type {
            case "string": value is String
            case "boolean": value is Bool
            case "number": value is NSNumber && !(value is Bool)
            case "integer": (value as? NSNumber).map {
                !(value is Bool)
                    && floor($0.doubleValue) == $0.doubleValue
            } ?? false
            case "object": value is [String: Any]
            case "array": value is [Any]
            case "null": value is NSNull
            default: false
            }
            guard matches else { return false }
        }
        return true
    }

    private static func runtimeToolErrorOutput(
        _ code: String
    ) -> String {
        "{\"error\":{\"code\":\"\(code)\"}}"
    }

    private static func nativeSpeechEventCategory(
        _ kind: NativeSpeechEventKind?
    ) -> String {
        guard let kind else { return "receive_request" }
        return switch kind {
        case .connected: "connected"
        case .sessionUpdated: "session_updated"
        case .inputSpeechStarted: "input_speech_started"
        case .inputSpeechEnded: "input_speech_ended"
        case .partialTranscript: "user_partial"
        case .finalTranscript: "user_final"
        case .thinking: "thinking"
        case .outputText(_, let isFinal):
            isFinal ? "resident_final" : "resident_partial"
        case .outputAudio: "output_audio"
        case .toolRequestCandidate: "tool_request_candidate"
        case .responseCompleted: "response_completed"
        case .turnFailed: "turn_failed"
        case .cancelled: "cancelled"
        case .closed: "closed"
        case .failed: "failed"
        }
    }

    private static func playbackEventCategory(
        _ kind: RealtimeSpeechPlaybackEventKind
    ) -> String {
        return switch kind {
        case .started: "started"
        case .stalled: "stalled"
        case .resumed: "resumed"
        case .completed: "completed"
        case .failed: "failed"
        }
    }

    private func failActiveNativeSpeechInteraction(
        interactionID: NativeSpeechInteractionID,
        error: NativeSpeechError
    ) async {
        guard let interaction = nativeSpeechInteractionGate.clear(
            matching: interactionID
        ) else {
            return
        }
        realtimeSpeechGuardScheduler.cancel()
        resetRuntimeToolState(route: .nativeSpeech)
        _ = realtimeSpeechStateMachine.fail(
            interactionID: interaction.id,
            error: error
        )
        if realtimeSpeechSubtitleStateMachine.tracks(interaction.id) {
            _ = realtimeSpeechSubtitleStateMachine.terminate(
                interactionID: interaction.id,
                reason: .failed
            )
        }
        invalidateNativeSpeechInput(for: interaction.id)
        try? await executionEngine.cancelNativeSpeech(
            interactionID: interaction.id,
            reason: .interrupted
        )
        if await settleNativeSpeechProvider(
            interactionID: interaction.id
        ) {
            releaseNativeSpeechBrainLease(interactionID: interaction.id)
        }
    }

    private func refreshNativeSpeechContext(
        interactionID: NativeSpeechInteractionID,
        currentUserInput: String,
        reason: RealtimeSpeechContextRefreshReason
    ) async throws {
        guard let interaction = nativeSpeechInteractionGate.current(),
              interaction.id == interactionID,
              sessionContext?.residentID == interaction.residentID,
              sessionContext?.sessionID.rawValue == interaction.sessionID,
              let brainLease = currentNativeSpeechBrainLease(
                interaction: interaction
              ) else {
            throw NativeSpeechError.interactionMismatch
        }
        let compilationKey = RealtimeSpeechContextCompilationKey(
            interactionID: interactionID,
            refreshReason: reason,
            sourceRevision: realtimeSpeechContextSourceRevision,
            currentUserInput: currentUserInput
        )
        guard !nativeSpeechInteractionGate.hasCompilationKey(
            compilationKey
        ) else {
            return
        }
        guard let compiledContext = compiledResidentDialogueContext(
            currentUserInput: currentUserInput
        ) else {
            throw NativeSpeechError.unavailable
        }
        let projection = try realtimeSpeechContextCompiler.compile(
            context: compiledContext.context,
            interaction: interaction,
            refreshReason: reason
        )
        if nativeSpeechInteractionGate.currentContextProjection(
            matching: interactionID
        )?.compilationVersion == projection.compilationVersion {
            guard activeBrainLeaseGate.isCurrent(brainLease),
                  nativeSpeechInteractionGate.updateCompilationKey(
                compilationKey
            ) else {
                throw NativeSpeechError.interactionMismatch
            }
            return
        }
        try await executionEngine.updateNativeSpeechContext(projection)
        guard activeBrainLeaseGate.isCurrent(brainLease),
              nativeSpeechInteractionGate.updateContextProjection(
            projection,
            compilationKey: compilationKey
        ) else {
            throw NativeSpeechError.interactionMismatch
        }
    }

    func cancelActiveNativeSpeechInteraction(
        reason: NativeSpeechCancellationReason
    ) async throws {
        guard let interaction = nativeSpeechInteractionGate.clear() else {
            return
        }
        guard let brainLease = currentNativeSpeechBrainLease(
            interaction: interaction
        ), let terminalLease = activeBrainLeaseGate.beginSettlement(
            for: brainLease
        ) else {
            throw NativeSpeechError.interactionMismatch
        }
        realtimeSpeechGuardScheduler.cancel()
        resetRuntimeToolState(route: .nativeSpeech)
        realtimeSpeechStateMachine.stop(
            interactionID: interaction.id,
            reason: reason
        )
        if realtimeSpeechSubtitleStateMachine.tracks(interaction.id) {
            _ = realtimeSpeechSubtitleStateMachine.terminate(
                interactionID: interaction.id,
                reason: Self.subtitleClosureReason(reason)
            )
        }
        invalidateNativeSpeechInput(for: interaction.id)
        await activeBrainLeaseGate.waitForProviderStartsToFinish(
            for: terminalLease
        )
        do {
            try await executionEngine.cancelNativeSpeech(
                interactionID: interaction.id,
                reason: reason
            )
        } catch {
            if await settleNativeSpeechProvider(
                interactionID: interaction.id
            ) {
                activeBrainLeaseGate.release(terminalLease)
            }
            throw error
        }
        guard await settleNativeSpeechProvider(
            interactionID: interaction.id
        ) else {
            throw NativeSpeechError.transportFailure
        }
        activeBrainLeaseGate.release(terminalLease)
    }

    func closeActiveNativeSpeechInteraction() async throws {
        guard let interaction = nativeSpeechInteractionGate.clear() else {
            return
        }
        guard let brainLease = currentNativeSpeechBrainLease(
            interaction: interaction
        ), let terminalLease = activeBrainLeaseGate.beginSettlement(
            for: brainLease
        ) else {
            throw NativeSpeechError.interactionMismatch
        }
        realtimeSpeechGuardScheduler.cancel()
        resetRuntimeToolState(route: .nativeSpeech)
        realtimeSpeechStateMachine.stop(
            interactionID: interaction.id,
            reason: .interrupted
        )
        if realtimeSpeechSubtitleStateMachine.tracks(interaction.id) {
            _ = realtimeSpeechSubtitleStateMachine.terminate(
                interactionID: interaction.id,
                reason: .closed
            )
        }
        invalidateNativeSpeechInput(for: interaction.id)
        await activeBrainLeaseGate.waitForProviderStartsToFinish(
            for: terminalLease
        )
        guard await settleNativeSpeechProvider(
            interactionID: interaction.id
        ) else {
            throw NativeSpeechError.transportFailure
        }
        activeBrainLeaseGate.release(terminalLease)
    }

    func nativeSpeechDisposition(
        for event: NativeSpeechEvent,
        expectedInteractionID: NativeSpeechInteractionID
    ) -> NativeSpeechEventDisposition {
        guard let interaction = nativeSpeechInteractionGate.current(),
              interaction.id == expectedInteractionID,
              event.interactionID == expectedInteractionID,
              currentNativeSpeechBrainLease(
                interaction: interaction
              ) != nil else {
            return .rejectedStale
        }
        if case .outputAudio(let payload) = event.kind,
           payload.interactionID != expectedInteractionID {
            return .rejectedStale
        }
        switch event.kind {
        case .cancelled, .closed, .failed:
            realtimeSpeechGuardScheduler.cancel()
            resetRuntimeToolState(route: .nativeSpeech)
            nativeSpeechInteractionGate.clear(
                matching: expectedInteractionID
            )
            invalidateNativeSpeechInput(for: expectedInteractionID)
        default:
            break
        }
        return .accepted(event)
    }

    private func invalidateNativeSpeechInput(
        for interactionID: NativeSpeechInteractionID? = nil
    ) {
        nativeSpeechInputGate.invalidate(interactionID: interactionID)
    }

    func realtimeSpeechStateSnapshot() -> RealtimeSpeechStateSnapshot {
        realtimeSpeechStateMachine.snapshot()
    }

    func realtimeSpeechSubtitleSnapshot()
        -> RealtimeSpeechSubtitleSnapshot {
        realtimeSpeechSubtitleStateMachine.snapshot()
    }

    #if DEBUG
    func handledNativeSpeechToolCallCountForTesting() -> Int {
        handledRuntimeToolCalls.count(where: {
            $0.nativeSpeechTurn != nil
        })
    }

    func pendingNativeSpeechToolPermissionCountForTesting() -> Int {
        pendingRuntimeToolPermissions.keys.count(where: {
            $0.nativeSpeechTurn != nil
        })
    }

    func nativeSpeechToolPermissionTaskCountForTesting() -> Int {
        runtimeToolPermissionTasks.keys.count(where: {
            $0.nativeSpeechTurn != nil
        })
    }

    func nativeSpeechToolLifecycleDebugSnapshot()
        -> NativeSpeechToolLifecycleDebugSnapshot {
        nativeSpeechToolContinuationClaimLock.lock()
        let turnState = nativeSpeechToolTurnState
        nativeSpeechToolContinuationClaimLock.unlock()
        return NativeSpeechToolLifecycleDebugSnapshot(
            executionTaskCount: runtimeToolExecutionTasks.keys.count(where: {
                $0.nativeSpeechTurn != nil
            }),
            permissionTaskCount: runtimeToolPermissionTasks.keys.count(where: {
                $0.nativeSpeechTurn != nil
            }),
            pendingPermissionCount:
                pendingRuntimeToolPermissions.keys.count(where: {
                    $0.nativeSpeechTurn != nil
                }),
            handledCallCount: handledRuntimeToolCalls.count(where: {
                $0.nativeSpeechTurn != nil
            }),
            hasTurnState: turnState != nil,
            playbackIdentityCount: nativeSpeechTurnsWithOutputAudio.count,
            continuationClaimed: turnState?.continuationRequested == true
        )
    }

    func applyNativeSpeechToolPermissionDecisionForTesting(
        _ decision: NativeSpeechToolPermissionDecision,
        request: NativeSpeechToolPermissionRequest
    ) async {
        await completeRuntimeToolPermission(
            decision,
            request: request
        )
    }

    func waitForNativeSpeechToolPermissionTasksForTesting() async {
        let tasks = runtimeToolPermissionTasks.compactMap {
            identity, task in
            identity.nativeSpeechTurn == nil ? nil : task
        }
        for task in tasks {
            await task.value
        }
    }

    func runtimeToolAuditRecordsForTesting() -> [RuntimeToolAuditRecord] {
        runtimeToolAuditRecords
    }

    func runtimeToolLifecycleCountsForTesting() -> (
        executions: Int,
        permissions: Int,
        pendingPermissions: Int,
        handledCalls: Int,
        pendingResults: Int
    ) {
        (
            runtimeToolExecutionTasks.count,
            runtimeToolPermissionTasks.count,
            pendingRuntimeToolPermissions.count,
            handledRuntimeToolCalls.count,
            pendingRealtimeToolResults.count
        )
    }
    #endif

    func useRealtimeSpeechTimeoutConfigurationForTesting(
        _ configuration: RealtimeSpeechTimeoutConfiguration
    ) {
        realtimeSpeechStateMachine.useTimeoutConfigurationForTesting(
            configuration
        )
    }

    private func scheduleRealtimeSpeechGuard(
        for interaction: NativeSpeechInteraction
    ) {
        let request = realtimeSpeechStateMachine.guardRequest(
            interaction: interaction,
            nowNanoseconds: DispatchTime.now().uptimeNanoseconds
        )
        realtimeSpeechGuardScheduler.schedule(request) {
            [realtimeSpeechTimeoutHandler] request in
            await realtimeSpeechTimeoutHandler.handle(request)
        }
    }

    private func resetRealtimeSpeechState() {
        realtimeSpeechGuardScheduler.cancel()
        realtimeSpeechStateMachine.reset()
        realtimeSpeechSubtitleStateMachine.reset()
        resetRuntimeToolState(route: .nativeSpeech)
    }

    private func resetRuntimeToolState(route: RuntimeToolRouteScope) {
        let executionIdentities = runtimeToolExecutionTasks.keys.filter {
            route.contains($0)
        }
        for identity in executionIdentities {
            runtimeToolExecutionTasks.removeValue(forKey: identity)?.cancel()
        }
        let permissionIdentities = Set(
            runtimeToolPermissionTasks.keys.filter { route.contains($0) }
                + pendingRuntimeToolPermissions.keys.filter {
                    route.contains($0)
                }
        )
        for identity in permissionIdentities {
            runtimeToolPermissionTasks.removeValue(forKey: identity)?.cancel()
            pendingRuntimeToolPermissions.removeValue(forKey: identity)
        }
        handledRuntimeToolCalls = Set(handledRuntimeToolCalls.filter {
            !route.contains($0)
        })

        switch route {
        case .all, .nativeSpeech:
            nativeSpeechToolContinuationClaimLock.lock()
            nativeSpeechToolTurnState = nil
            nativeSpeechToolContinuationClaimLock.unlock()
            nativeSpeechTurnsWithOutputAudio.removeAll(keepingCapacity: true)
        case .realtimeResidentBrain:
            break
        }
        switch route {
        case .all, .realtimeResidentBrain:
            realtimeToolResultDeliveryID = nil
            realtimeToolResultDeliveryTask?.cancel()
            realtimeToolResultDeliveryTask = nil
            pendingRealtimeToolResults.removeAll(keepingCapacity: true)
        case .nativeSpeech:
            break
        }
    }

    private func nativeSpeechEventIsTerminal(
        _ event: NativeSpeechEvent
    ) -> Bool {
        switch event.kind {
        case .cancelled, .closed, .failed:
            return true
        default:
            return false
        }
    }

    private static func subtitleClosureReason(
        _ reason: NativeSpeechCancellationReason
    ) -> RealtimeSpeechSubtitleClosureReason {
        switch reason {
        case .stopped: .stopped
        case .interrupted: .cancelled
        case .superseded: .superseded
        }
    }

    func requestResidentReply(
        inputText: String,
        interactionID: UUID? = nil,
        defersSuccessfulCommit: Bool = false,
        brainLease inheritedBrainLease: ActiveBrainLease? = nil
    ) async -> Result<RuntimeResidentReply, ProviderRequestError> {
        await waitForRuntimeSessionReplacementCleanup()
        #if DEBUG
        let orchestrationID = interactionID ?? UUID()
        let orchestrationStartedAt = Date()
        let orchestrationProviderMetadata = runtimeOrchestrationProviderMetadata
        let orchestrationEmotionalRulesEnabled =
            currentDialogueContextSource?.projection.emotionalDialogue?.enabled == true
        let orchestrationExpressionSnapshot = currentExpressionResult
        var orchestrationSteps = [runtimeOrchestrationStep(
            .inputReceived,
            status: .completed,
            startedAt: orchestrationStartedAt
        )]
        let sessionConfirmationStartedAt = Date()
        #endif

        guard let sessionAtStart = sessionContext else {
            #if DEBUG
            orchestrationSteps.append(runtimeOrchestrationStep(
                .residentSessionConfirmed,
                status: .failed,
                startedAt: sessionConfirmationStartedAt
            ))
            appendRuntimeOrchestrationRecord(
                id: orchestrationID,
                session: nil,
                startedAt: orchestrationStartedAt,
                context: nil,
                result: .failure(.residentUnavailable),
                expressionSnapshot: orchestrationExpressionSnapshot,
                sessionWriteStatus: .skipped,
                steps: orchestrationSteps,
                presentationPending: true,
                providerMetadata: orchestrationProviderMetadata,
                emotionalRulesEnabled: orchestrationEmotionalRulesEnabled
            )
            #endif
            return .failure(.residentUnavailable)
        }

        let expressionRequestID = UUID()
        let residentResponseID = UUID()
        let brainLease: ActiveBrainLease
        let ownsBrainLease: Bool
        if let inheritedBrainLease {
            guard inheritedBrainLease.residentID == sessionAtStart.residentID,
                  inheritedBrainLease.runtimeSessionID
                    == sessionAtStart.sessionID.rawValue,
                  inheritedBrainLease.route == .cascadedSpeech,
                  activeBrainLeaseGate.isCurrent(
                    inheritedBrainLease
                  ) else {
                return .failure(.cancelled)
            }
            brainLease = inheritedBrainLease
            ownsBrainLease = false
        } else {
            guard let acquired = activeBrainLeaseGate.acquire(
                residentID: sessionAtStart.residentID,
                runtimeSessionID: sessionAtStart.sessionID.rawValue,
                route: .textConversation,
                generation: .textRequest(expressionRequestID),
                replacingCurrentRoute: true
            ) else {
                return .failure(.cancelled)
            }
            brainLease = acquired
            ownsBrainLease = true
        }
        if ownsBrainLease {
            guard activeBrainLeaseGate.beginProviderStart(
                for: brainLease
            ) else {
                activeBrainLeaseGate.release(brainLease)
                return .failure(.cancelled)
            }
        }
        defer {
            if ownsBrainLease {
                activeBrainLeaseGate.finishTextProviderRequestAndRelease(
                    for: brainLease
                )
            }
        }

        #if DEBUG
        orchestrationSteps.append(runtimeOrchestrationStep(
            .residentSessionConfirmed,
            status: .completed,
            startedAt: sessionConfirmationStartedAt
        ))
        let contextCompilationStartedAt = Date()
        #endif
        let relationshipControl = relationshipUserControl(
            for: inputText
        )
        var relationshipDecision = defersSuccessfulCommit
            ? currentRelationshipDecision(reason: "playback_pending")
            : applyRelationshipUserControl(relationshipControl)
        let narrativeMemoryControl = narrativeMemoryUserControl(
            for: inputText
        )
        var narrativeMemoryControlResult = defersSuccessfulCommit
            ? RuntimeNarrativeMemoryControlResult(
                control: narrativeMemoryControl,
                affectedMemoryIDs: [],
                decision: "pending",
                reason: "playback_pending"
            )
            : applyNarrativeMemoryUserControl(
                narrativeMemoryControl,
                input: inputText,
                residentID: sessionAtStart.residentID
            )
        var narrativeMemoryDecisions =
            [RuntimeNarrativeMemoryDecision]()
        guard let compiledContext = compiledResidentDialogueContext(
            currentUserInput: inputText
        ) else {
            #if DEBUG
            orchestrationSteps.append(runtimeOrchestrationStep(
                .contextCompiled,
                status: .failed,
                startedAt: contextCompilationStartedAt
            ))
            appendRuntimeOrchestrationRecord(
                id: orchestrationID,
                session: sessionAtStart,
                startedAt: orchestrationStartedAt,
                context: nil,
                result: .failure(.residentUnavailable),
                expressionSnapshot: orchestrationExpressionSnapshot,
                sessionWriteStatus: .skipped,
                steps: orchestrationSteps,
                presentationPending: true,
                providerMetadata: orchestrationProviderMetadata,
                emotionalRulesEnabled: orchestrationEmotionalRulesEnabled,
                relationshipDecision: relationshipDecision,
                narrativeMemoryActivity:
                    runtimeNarrativeMemoryOrchestrationMetadata(
                        controlResult:
                            narrativeMemoryControlResult,
                        retrievedMemoryIDs: []
                    )
            )
            #endif
            return .failure(.residentUnavailable)
        }
        let context = compiledContext.context

        #if DEBUG
        orchestrationSteps.append(runtimeOrchestrationStep(
            .contextCompiled,
            status: .completed,
            startedAt: contextCompilationStartedAt
        ))
        orchestrationSteps.append(runtimeOrchestrationStep(
            .contextSelected,
            status: .completed,
            startedAt: Date()
        ))
        orchestrationSteps.append(runtimeOrchestrationStep(
            .memoryChecked,
            status: .completed,
            startedAt: Date()
        ))
        orchestrationSteps.append(runtimeOrchestrationStep(
            .providerRouted,
            status: orchestrationProviderMetadata == nil ? .failed : .completed,
            startedAt: Date()
        ))
        let requestStartedAt = Date()
        #endif
        activeExpressionRequestID = expressionRequestID
        let expressionMappingAtStart = currentVisualExpressionMapping
        let result = await executionEngine.requestResidentReply(
            context: context,
            expressionMapping: expressionMappingAtStart,
            narrativeMemoryProjection:
                currentNarrativeMemoryProjection
        )

        #if DEBUG
        orchestrationSteps.append(runtimeOrchestrationStep(
            .requestCompleted,
            status: runtimeOrchestrationStepStatus(for: result),
            startedAt: requestStartedAt
        ))
        #endif
        let staleSession = sessionContext != sessionAtStart
        let staleRequest = activeExpressionRequestID != expressionRequestID
        let staleBrainLease = !activeBrainLeaseGate.isCurrent(brainLease)
        let requestCancelled = Task.isCancelled || cancellationState.isCancelled
        guard !staleSession, !staleRequest, !staleBrainLease,
              !requestCancelled else {
            if activeExpressionRequestID == expressionRequestID {
                activeExpressionRequestID = nil
            }
            if requestCancelled, sessionContext == sessionAtStart {
                cancellationState = .none
            }
            #if DEBUG
            orchestrationSteps.append(runtimeOrchestrationStep(
                .sessionPersisted,
                status: .skipped,
                startedAt: Date()
            ))
            orchestrationSteps.append(runtimeOrchestrationStep(
                .presentationUpdated,
                status: .skipped,
                startedAt: Date()
            ))
            appendRuntimeOrchestrationRecord(
                id: orchestrationID,
                session: sessionAtStart,
                startedAt: orchestrationStartedAt,
                context: context,
                result: .failure(.cancelled),
                expressionSnapshot: orchestrationExpressionSnapshot,
                errorCategoryOverride:
                    staleSession ? "stale_session"
                    : (staleRequest ? "stale_request"
                        : (staleBrainLease ? "stale_brain_lease"
                            : "cancelled")),
                sessionWriteStatus: .skipped,
                steps: orchestrationSteps,
                presentationPending: false,
                providerMetadata: orchestrationProviderMetadata,
                emotionalRulesEnabled: orchestrationEmotionalRulesEnabled,
                relationshipDecision: relationshipDecision,
                narrativeMemoryActivity:
                    runtimeNarrativeMemoryOrchestrationMetadata(
                        controlResult:
                            narrativeMemoryControlResult,
                        retrievedMemoryIDs:
                            compiledContext.retrievedMemoryIDs
                    )
            )
            #endif
            return .failure(.cancelled)
        }
        activeExpressionRequestID = nil

        var sessionWriteSucceeded = false
        #if DEBUG
        let sessionWriteStartedAt = Date()
        #endif
        if case .success(let reply) = result,
           !defersSuccessfulCommit {
            let canonicalTurn = canonicalResidentTurn(
                lease: brainLease,
                turnID: expressionRequestID.uuidString.lowercased(),
                responseID: residentResponseID.uuidString.lowercased(),
                userInputReference: inputText,
                residentResponseText: reply.replyText,
                completionState: .semanticCompleted
            )
            sessionWriteSucceeded = commitCanonicalResidentTurn(
                canonicalTurn,
                lease: brainLease,
                session: sessionAtStart
            )
            if sessionWriteSucceeded {
                _ = commitExpressionResult(
                    reply.expression,
                    expectedSession: sessionAtStart
                )
                if relationshipControl == nil {
                    relationshipDecision = evaluateRelationshipEvidence(
                        reply.relationshipEvidenceCandidates
                    )
                }
                narrativeMemoryDecisions =
                    evaluateNarrativeMemoryCandidates(
                        reply.narrativeMemoryCandidates,
                        session: sessionAtStart,
                        userControl: narrativeMemoryControl
                    )
            }
        }
        let providerSucceeded: Bool
        if case .success = result {
            providerSucceeded = true
        } else {
            providerSucceeded = false
        }
        narrativeMemoryControlResult =
            finalizedNarrativeMemoryControlResult(
                narrativeMemoryControlResult,
                candidateDecisions: narrativeMemoryDecisions,
                providerSucceeded: providerSucceeded
            )
        #if DEBUG
        let sessionWriteStatus: RuntimeOrchestrationSessionWriteStatus
        let sessionStepStatus: RuntimeOrchestrationStepStatus
        switch result {
        case .success:
            if defersSuccessfulCommit {
                sessionWriteStatus = .skipped
                sessionStepStatus = .pending
            } else {
                sessionWriteStatus = sessionWriteSucceeded ? .saved : .failed
                sessionStepStatus = sessionWriteSucceeded ? .completed : .failed
            }
        case .failure:
            sessionWriteStatus = .skipped
            sessionStepStatus = .skipped
        }
        orchestrationSteps.append(runtimeOrchestrationStep(
            .sessionPersisted,
            status: sessionStepStatus,
            startedAt: sessionWriteStartedAt
        ))
        appendRuntimeOrchestrationRecord(
            id: orchestrationID,
            session: sessionAtStart,
            startedAt: orchestrationStartedAt,
            context: context,
            result: result,
            expressionSnapshot: orchestrationExpressionSnapshot,
            sessionWriteStatus: sessionWriteStatus,
            steps: orchestrationSteps,
            presentationPending: true,
            providerMetadata: orchestrationProviderMetadata,
            emotionalRulesEnabled: orchestrationEmotionalRulesEnabled,
            relationshipDecision: relationshipDecision,
            narrativeMemoryDecisions:
                narrativeMemoryDecisions,
            narrativeMemoryActivity:
                runtimeNarrativeMemoryOrchestrationMetadata(
                    controlResult: narrativeMemoryControlResult,
                    retrievedMemoryIDs:
                        compiledContext.retrievedMemoryIDs
                )
        )
        #endif
        return result
    }

    func testResidentReply(
        inputText: String,
        interactionID: UUID? = nil
    ) async -> Result<RuntimeResidentReply, ProviderRequestError> {
        await requestResidentReply(
            inputText: inputText,
            interactionID: interactionID
        )
    }

    @discardableResult
    func commitExpressionResult(
        _ result: RuntimeExpressionResult,
        expectedSession: RuntimeSessionContext
    ) -> Bool {
        guard sessionContext == expectedSession else { return false }
        currentExpressionResult = result
        return true
    }

    private func persistResidentDialogueExchange(
        userInput: String,
        residentReply: String,
        session: RuntimeSessionContext,
        lastActivity activityOverride: String? = nil,
        avatarState: AvatarState? = nil
    ) -> Bool {
        guard sessionContext == session else { return false }
        var writeSucceeded = true
        let now = Date()
        let existingRecord = try? sessionStore.load(sessionID: session.sessionID.rawValue)
        let lastActivity = activityOverride
            ?? existingRecord?.lastActivity
            ?? ""
        let record = SessionStoreRecord(
            schemaVersion: existingRecord?.schemaVersion ?? SessionStore.schemaVersion,
            residentID: session.residentID,
            sessionID: session.sessionID.rawValue,
            createdAt: existingRecord?.createdAt ?? now,
            updatedAt: now,
            lastUserInput: userInput,
            lastResidentOutput: residentReply,
            lastActivity: lastActivity,
            shutdownState: existingRecord?.shutdownState ?? .unclean,
            recoveryRequired: existingRecord?.recoveryRequired ?? false,
            recoveredAt: existingRecord?.recoveredAt
        )
        do {
            try sessionStore.save(record: record)
        } catch {
            writeSucceeded = false
        }

        let previousEntries = recentDialogueMessages(
            limit: max(0, Self.recentDialogueMessageLimit - 2)
        ).map {
            SessionDialogueEntry(role: $0.role, text: $0.text, timestamp: $0.timestamp)
        }
        let entries = Array((previousEntries + [
            SessionDialogueEntry(role: "user", text: userInput, timestamp: now),
            SessionDialogueEntry(role: "resident", text: residentReply, timestamp: now)
        ]).suffix(Self.recentDialogueMessageLimit))
        do {
            try sessionStore.saveDialogueEntries(entries, for: session.sessionID.rawValue)
        } catch {
            writeSucceeded = false
        }

        let savedDisplayCache = try? sessionStore.loadDisplayCache()
        let displayCache = savedDisplayCache?.residentID == session.residentID
            && savedDisplayCache?.sessionID == session.sessionID.rawValue
            ? savedDisplayCache
            : nil
        do {
            try sessionStore.saveDisplayCache(SessionDisplayCache(
                residentID: session.residentID,
                sessionID: session.sessionID.rawValue,
                lastUserInput: userInput,
                lastResidentOutput: residentReply,
                lastActivity: lastActivity,
                avatarMode: avatarState?.mode
                    ?? displayCache?.avatarMode
                    ?? "idle",
                avatarPresence: avatarState?.presence
                    ?? displayCache?.avatarPresence
                    ?? "unknown",
                avatarMoodHint: avatarState?.moodHint
                    ?? displayCache?.avatarMoodHint
                    ?? "",
                avatarActivityHint: avatarState?.activityHint
                    ?? displayCache?.avatarActivityHint
                    ?? "",
                avatarParticleHint: avatarState?.particleHint
                    ?? displayCache?.avatarParticleHint
                    ?? "",
                shutdownState: record.shutdownState,
                recoveryRequired: record.recoveryRequired,
                recoveredAt: record.recoveredAt,
                updatedAt: now
            ))
        } catch {
            writeSucceeded = false
        }
        return writeSucceeded
    }

    private func recentDialogueMessages(limit: Int) -> [ResidentDialogueMessage] {
        guard let sessionContext,
              let record = try? sessionStore.loadMostRecentRecord(),
              record.residentID == sessionContext.residentID,
              record.sessionID == sessionContext.sessionID.rawValue,
              let entries = try? sessionStore.loadMostRecentDialogueEntries(limit: limit) else {
            return []
        }
        return entries.map {
            ResidentDialogueMessage(role: $0.role, text: $0.text, timestamp: $0.timestamp)
        }
    }

    private func completeSpeechRoutePersistence(
        interactionID: UUID?,
        succeeded: Bool
    ) {
        #if DEBUG
        guard let interactionID,
              let index = runtimeOrchestrationRecords.firstIndex(where: {
                  $0.id == interactionID
              }) else {
            return
        }
        runtimeOrchestrationRecords[index].sessionWriteStatus =
            succeeded ? .saved : .failed
        if let stepIndex = runtimeOrchestrationRecords[index].steps.firstIndex(where: {
            $0.kind == .sessionPersisted
        }) {
            runtimeOrchestrationRecords[index].steps[stepIndex].status =
                succeeded ? .completed : .failed
        }
        runtimeOrchestrationRecords[index].endedAt = Date()
        #endif
    }

    #if DEBUG
    func useNarrativeMemoryStoreForTesting(
        _ store: NarrativeMemoryStore
    ) {
        narrativeMemoryStore = store
        realtimeSpeechContextSourceRevision &+= 1
    }

    func narrativeMemoryDebugSnapshot()
        -> RuntimeNarrativeMemoryStoreSnapshot? {
        guard let residentID = currentResidentIdentity?.residentID else {
            return nil
        }
        return try? narrativeMemoryStore.load(
            residentID: residentID
        )
    }

    func realtimeSpeechContextSourceRevisionForTesting() -> UInt64 {
        realtimeSpeechContextSourceRevision
    }

    func realtimeGrowthObservationDecisionCountForTesting() -> Int {
        lastRealtimeGrowthObservationDecisions.count
    }

    func realtimeGrowthObservationDecisionReasonsForTesting()
        -> [String] {
        lastRealtimeGrowthObservationDecisions.map(\.reason)
    }

    func useRelationshipStateStoreForTesting(
        _ store: RelationshipStateStore
    ) {
        relationshipStateStore = store
        realtimeSpeechContextSourceRevision &+= 1
    }

    func relationshipProgressionDebugSnapshot()
        -> RuntimeRelationshipDebugSnapshot {
        guard currentRelationshipProgressionProjection != nil,
              let state = currentRelationshipState else {
            return RuntimeRelationshipDebugSnapshot(
                isAvailable: false,
                stageID: nil,
                evidenceIDs: [],
                lastTransitionReason: nil,
                enabled: false,
                revision: nil
            )
        }
        return RuntimeRelationshipDebugSnapshot(
            isAvailable: true,
            stageID: state.currentStage.rawValue,
            evidenceIDs: state.validEvidenceIDs,
            lastTransitionReason: state.lastTransitionReason,
            enabled: state.enabled,
            revision: state.revision
        )
    }

    @discardableResult
    func resetRelationshipProgressionForDebug()
        -> RuntimeRelationshipDebugSnapshot {
        guard let projection = currentRelationshipProgressionProjection,
              let state = currentRelationshipState else {
            return relationshipProgressionDebugSnapshot()
        }
        let reset = RuntimeRelationshipInstanceState(
            residentID: state.residentID,
            currentStage: projection.resetTarget,
            enabled: true,
            lastTransitionReason: "debug_reset",
            updatedAt: Date(),
            revision: state.revision
        )
        _ = persistRelationshipState(
            reset,
            decision: "reset",
            reason: "debug_reset"
        )
        return relationshipProgressionDebugSnapshot()
    }

    func runtimeOrchestrationSnapshot() -> [RuntimeOrchestrationInteraction] {
        runtimeOrchestrationRecords
    }

    func completeRuntimeOrchestrationPresentation(
        interactionID: UUID,
        expectedSessionID: String,
        subtitleState: String,
        particleState: String,
        lifecycleState: RuntimeLifecycleState,
        status: RuntimeOrchestrationStepStatus
    ) {
        guard let index = runtimeOrchestrationRecords.firstIndex(where: { $0.id == interactionID }),
              runtimeOrchestrationRecords[index].sessionID == expectedSessionID,
              (sessionContext?.sessionID.rawValue ?? "") == expectedSessionID else {
            return
        }
        let completedAt = Date()
        let presentationStartedAt = runtimeOrchestrationRecords[index].endedAt
        let duration = max(0, Int(completedAt.timeIntervalSince(presentationStartedAt) * 1_000))
        if let stepIndex = runtimeOrchestrationRecords[index].steps.firstIndex(where: {
            $0.kind == .presentationUpdated
        }) {
            runtimeOrchestrationRecords[index].steps[stepIndex].status = status
            runtimeOrchestrationRecords[index].steps[stepIndex].durationMilliseconds = duration
        }
        runtimeOrchestrationRecords[index].subtitleState = runtimeOrchestrationPresentationState(
            subtitleState
        )
        runtimeOrchestrationRecords[index].particleState = runtimeOrchestrationPresentationState(
            particleState
        )
        runtimeOrchestrationRecords[index].lifecycleState = lifecycleState
        runtimeOrchestrationRecords[index].endedAt = completedAt
    }

    func clearRuntimeOrchestrationRecords() {
        runtimeOrchestrationRecords.removeAll(keepingCapacity: true)
    }

    func clearDialogueTestData() throws -> String? {
        beginRuntimeSessionReplacement()
        resetRealtimeBrainRuntimeBridge()
        let residentID = currentResidentIdentity?.residentID
        activeExpressionRequestID = nil
        try sessionStore.clearDialogueTestData(
            residentID: residentID,
            currentSessionID: sessionContext?.sessionID.rawValue
        )
        guard let residentID, !residentID.isEmpty else {
            sessionContext = nil
            resetCanonicalTurnCommitState(for: nil)
            cancellationState = .none
            return nil
        }

        let sessionID = RuntimeSessionID.make()
        sessionContext = RuntimeSessionContext(residentID: residentID, sessionID: sessionID)
        resetCanonicalTurnCommitState(for: sessionID.rawValue)
        currentExpressionResult = .neutral(
            source: currentVisualExpressionMapping.source,
            fallbackOccurred:
                currentVisualExpressionMapping.source == .compatibilityFallback
        )
        memoryController.setActiveResidentID(residentID)
        cancellationState = .none
        return sessionID.rawValue
    }

    private func appendRuntimeOrchestrationRecord(
        id: UUID,
        session: RuntimeSessionContext?,
        startedAt: Date,
        context: ResidentDialogueContext?,
        result: Result<RuntimeResidentReply, ProviderRequestError>,
        expressionSnapshot: RuntimeExpressionResult,
        errorCategoryOverride: String? = nil,
        sessionWriteStatus: RuntimeOrchestrationSessionWriteStatus,
        steps: [RuntimeOrchestrationStep],
        presentationPending: Bool,
        providerMetadata: RuntimeOrchestrationProviderMetadata?,
        emotionalRulesEnabled: Bool,
        relationshipDecision:
            RuntimeRelationshipDecision = .unavailable,
        narrativeMemoryDecisions:
            [RuntimeNarrativeMemoryDecision] = [],
        narrativeMemoryActivity:
            RuntimeNarrativeMemoryOrchestrationMetadata = .none
    ) {
        let expressionResult: RuntimeExpressionResult
        switch result {
        case .success(let reply):
            expressionResult = reply.expression
        case .failure:
            expressionResult = expressionSnapshot
        }
        let normalizedSteps = RuntimeOrchestrationStepKind.allCases.map { kind in
            if let step = steps.first(where: { $0.kind == kind }) {
                return step
            }
            return RuntimeOrchestrationStep(
                kind: kind,
                status: kind == .presentationUpdated && presentationPending ? .pending : .skipped,
                durationMilliseconds: 0
            )
        }
        let interaction = RuntimeOrchestrationInteraction(
            id: id,
            residentID: session?.residentID ?? currentResidentIdentity?.residentID ?? "",
            sessionID: session?.sessionID.rawValue ?? "",
            startedAt: startedAt,
            endedAt: Date(),
            dailyRulesEnabled: context != nil,
            emotionalRulesEnabled: context != nil && emotionalRulesEnabled,
            recentMessageCount: context?.summary.recentMessageCount ?? 0,
            fewShotReferences: context?.selectedFewShotReferences.map {
                RuntimeOrchestrationFewShotReference(exampleID: $0.exampleID, kind: $0.kind)
            } ?? [],
            approvedPreferenceCount: context?.summary.approvedPreferenceCount ?? 0,
            provider: providerMetadata,
            result: runtimeOrchestrationResultStatus(for: result),
            errorCategory: errorCategoryOverride ?? runtimeOrchestrationErrorCategory(for: result),
            sessionWriteStatus: sessionWriteStatus,
            subtitleState: presentationPending ? "pending" : "skipped",
            particleState: presentationPending ? "pending" : "skipped",
            lifecycleState: presentationPending ? .thinking : .idle,
            expressionState: expressionResult.expressionState.rawValue,
            expressionIntensity: expressionResult.expressionIntensity,
            expressionFallbackOccurred:
                expressionResult.expressionFallbackOccurred,
            expressionMapping: expressionResult.expressionMapping,
            expressionMappingSource: expressionResult.mappingSource.rawValue,
            relationshipStageID: relationshipDecision.stageID,
            relationshipEvidenceIDs: relationshipDecision.evidenceIDs,
            relationshipDecision: relationshipDecision.decision,
            relationshipReason: relationshipDecision.reason,
            narrativeMemoryDecisions: narrativeMemoryDecisions,
            narrativeMemoryActivity: narrativeMemoryActivity,
            steps: normalizedSteps
        )
        runtimeOrchestrationRecords.append(interaction)
        if runtimeOrchestrationRecords.count > Self.runtimeOrchestrationCapacity {
            runtimeOrchestrationRecords.removeFirst(
                runtimeOrchestrationRecords.count - Self.runtimeOrchestrationCapacity
            )
        }
    }

    private func runtimeNarrativeMemoryOrchestrationMetadata(
        controlResult: RuntimeNarrativeMemoryControlResult,
        retrievedMemoryIDs: [String]
    ) -> RuntimeNarrativeMemoryOrchestrationMetadata {
        RuntimeNarrativeMemoryOrchestrationMetadata(
            retrievalCount: retrievedMemoryIDs.count,
            retrievedMemoryIDs: retrievedMemoryIDs,
            affectedMemoryIDs: controlResult.affectedMemoryIDs,
            userOperation: controlResult.control?.rawValue ?? "none",
            decision: controlResult.decision,
            reason: controlResult.reason
        )
    }

    private func runtimeOrchestrationStep(
        _ kind: RuntimeOrchestrationStepKind,
        status: RuntimeOrchestrationStepStatus,
        startedAt: Date
    ) -> RuntimeOrchestrationStep {
        RuntimeOrchestrationStep(
            kind: kind,
            status: status,
            durationMilliseconds: max(0, Int(Date().timeIntervalSince(startedAt) * 1_000))
        )
    }

    private func runtimeOrchestrationStepStatus(
        for result: Result<RuntimeResidentReply, ProviderRequestError>
    ) -> RuntimeOrchestrationStepStatus {
        switch result {
        case .success:
            return .completed
        case .failure(.cancelled):
            return .cancelled
        case .failure:
            return .failed
        }
    }

    private func runtimeOrchestrationResultStatus(
        for result: Result<RuntimeResidentReply, ProviderRequestError>
    ) -> RuntimeOrchestrationResultStatus {
        switch result {
        case .success:
            return .success
        case .failure(.cancelled):
            return .cancelled
        case .failure:
            return .failure
        }
    }

    private func runtimeOrchestrationErrorCategory(
        for result: Result<RuntimeResidentReply, ProviderRequestError>
    ) -> String? {
        guard case .failure(let error) = result else { return nil }
        switch error {
        case .unconfigured:
            return "unconfigured"
        case .missingCredential:
            return "missing_credential"
        case .invalidURL:
            return "invalid_url"
        case .unauthorized:
            return "unauthorized"
        case .rateLimited:
            return "rate_limited"
        case .serverUnavailable:
            return "server_unavailable"
        case .timedOut:
            return "timed_out"
        case .cancelled:
            return "cancelled"
        case .networkFailure:
            return "network_failure"
        case .invalidResponse:
            return "invalid_response"
        case .emptyReply:
            return "empty_reply"
        case .residentUnavailable:
            return "resident_unavailable"
        }
    }

    private func runtimeOrchestrationPresentationState(_ value: String) -> String {
        let allowed = [
            "pending", "hidden", "showing", "fading", "idle", "loading", "thinking",
            "speaking", "error", "exit", "unchanged", "skipped", "unknown"
        ]
        return allowed.contains(value) ? value : "unknown"
    }

    #endif

    public func readMemoryValue(for key: String, residentID: String) -> String? {
        guard canAccessPreferenceMemory(residentID: residentID) else { return nil }
        return memoryController.loadValue(for: key, residentID: residentID)
    }

    public func saveMemoryValue(_ value: String, for key: String, residentID: String) {
        guard canAccessPreferenceMemory(residentID: residentID) else { return }
        memoryController.saveValue(value, for: key, residentID: residentID)
    }

    private func canAccessPreferenceMemory(residentID: String) -> Bool {
        guard currentResidentIdentity?.residentID == residentID,
              sessionContext?.residentID == residentID,
              currentMemoryPolicy?.preferenceMemory == .supportedMinimalKV else {
            return false
        }
        return true
    }

    public func cancelCurrentStep() {
        activeExpressionRequestID = nil
        settleActiveTextBrainLease()
        cancellationState = RuntimeCancellationState(isCancelled: true, reason: .cancelled)
    }

    public func interrupt(request: RuntimeCancellationRequest) {
        activeExpressionRequestID = nil
        settleActiveTextBrainLease()
        cancellationState = RuntimeCancellationState(isCancelled: true, reason: request.reason)
    }

    public func runtimeTick(request: RuntimeTickRequest = RuntimeTickRequest()) -> RuntimeTickResponse {
        clockState = RuntimeClockState(tickCount: clockState.tickCount + 1, lastTickAt: Date())
        let traceEvent = TraceEvent(type: .runtimeStep, message: "system.tick no-op")
        let diagnostics = RuntimeDiagnostics(cancellationState: "none")
        return RuntimeTickResponse(clockState: clockState, traceEvent: traceEvent, diagnostics: diagnostics)
    }

    public func currentRuntimeConfig() -> RuntimeConfig {
        hostEnv.runtimeConfig.currentRuntimeConfig()
    }

}
