#if DEBUG && NATIVE_VOICE_P3_OFFLINE_TEST && APPLE_VP_QWEN38_LAB
    private extension R81RealtimeProvider {
        func latestV3Revision() -> UInt64? { contextUpdates.last?.contextRevision }
    }

    private extension RealtimeInterruptionEvidenceTests {
        // Exercise the internal claim boundary separately from the accepted-event delivery path.
        static func auditDecisionClaim(fixture: Data) async throws {
            let stack = try await makeStack(fixture: fixture)
            let runtime = stack.runtime
            runtime.enableAppleVPQwen38LabModelVAD()
            let target = stack.target
            let valid = proposalEvent(target, sequence: 4)
            await stack.provider.holdInterrupt()
            await stack.provider.enqueue(valid)
            let accepted = try await runtime.receiveRealtimeResidentBrainEvent(session: target.session)
            expect(accepted == .accepted(valid), "control proposal reaches Runtime")
            for (turn, response) in [(target.turnID, RealtimeBrainResponseID()), (.init(), target.responseID)] {
                let wrong = R81Target(
                    session: target.session, turnID: turn, responseID: response, contextRevision: target.contextRevision
                )
                let mismatch = await runtime.claimRealtimeResidentBrainInterruptionDecision(
                    for: proposalEvent(wrong, sequence: valid.sequence)
                )
                expectDecision(mismatch, equals: .ignored(.staleEvidence), "wrong turn or response cannot claim")
            }
            let original = await runtime.claimRealtimeResidentBrainInterruptionDecision(for: valid)
            let decision = confirmedDecision(original, message: "valid claimant retains its decision")
            expectDecision(await runtime.claimRealtimeResidentBrainInterruptionDecision(for: valid),
                           equals: .ignored(.staleEvidence), "original can only claim once")
            await waitUntil("claim audit holds exactly one transition") { await stack.provider.isInterruptHeld() }
            await stack.provider.releaseInterrupt()
            let next = expectRealtimeIdentity(
                await runtime.completeRealtimeResidentBrainInterruption(decision), "claim audit settles"
            )
            let cancels = await stack.provider.interruptCount()
            expect(cancels == 1 && decision.responseID == target.responseID && next == decision.nextIdentity,
                   "claim attempt cannot retarget the stored cancellation")
            print("v3_internal_claim_turn_response_binding=PASS original_target_preserved=1 repeat_ignored=1")
        }

        static func testV3ProposalSafety(fixture: Data) async throws {
            let control = try await makeStack(fixture: fixture)
            let ordinary = try await receiveProposal(control, event: proposalEvent(control.target, sequence: 4))
            expectDecision(ordinary.decision, equals: .observed, "ordinary Runtime still requires acoustic evidence")
            let ordinaryCancels = await control.provider.interruptCount()
            expect(ordinaryCancels == 0, "the experiment policy is instance-local")

            let stack = try await makeStack(fixture: fixture)
            let runtime = stack.runtime
            runtime.enableAppleVPQwen38LabModelVAD()
            let target = stack.target
            let session = target.session
            let identity = eventIdentity(target)
            let history = try stack.sessionStore.loadMostRecentDialogueEntries()
            let memory = runtime.narrativeMemoryDebugSnapshot()
            let relationship = runtime.currentRelationshipState

            var sequence: UInt64 = 4
            func reject(
                _ label: String, _ envelope: RealtimeBrainEventIdentity,
                nested: RealtimeBrainEventIdentity? = nil, reason: String = "speech",
                timestamp: UInt64? = nil
            ) async throws {
                let event = RealtimeResidentBrainEvent(
                    identity: envelope, sequence: sequence,
                    kind: .interruptionProposed(.init(identity: nested ?? envelope, reason: reason)),
                    ingressTimestampNanoseconds: timestamp ?? monotonicNow()
                )
                let result = try await receiveProposal(stack, event: event)
                // Foreign sessions are rejected before consuming the active stream's sequence.
                if envelope.session != session {
                    expect(result.disposition == .rejectedStale, label)
                } else {
                    sequence += 1
                    if timestamp != nil {
                        expect(result.disposition == .accepted(event), "timestamp reaches the Runtime check")
                        expectDecision(result.decision, equals: .ignored(.invalidEvidence), label)
                    } else {
                        expect(result.disposition == .rejectedInvalidIdentity
                            || result.disposition == .rejectedInvalidEvent, label)
                    }
                }
                guard case .success(.ignored) = result.decision else {
                    fatalError("invalid proposal granted a decision: \(label)")
                }
                let cancels = await stack.provider.interruptCount()
                expect(cancels == 0 && runtime.realtimeInterruptionTimingForTesting() == nil, label)
            }

            let wrongResident = RealtimeBrainSessionIdentity(
                residentID: session.residentID + "-other", runtimeSessionID: session.runtimeSessionID,
                brainLeaseID: session.brainLeaseID, routeEpoch: session.routeEpoch, generation: session.generation
            )
            for stale in wrongSessions(for: session) + [wrongResident] {
                try await reject("wrong authority", .init(
                    session: stale, turnID: target.turnID, responseID: target.responseID, contextRevision: 1
                ))
            }
            let other = RealtimeBrainEventIdentity(
                session: session, turnID: target.turnID, responseID: .init(), contextRevision: 1
            )
            try await reject("wrong response", other)
            try await reject("payload identity mismatch", identity, nested: other)
            try await reject("empty reason", identity, reason: " ")
            try await reject("different turn", .init(
                session: session, turnID: .init(), responseID: target.responseID, contextRevision: 1
            ))
            try await reject("wrong revision", .init(
                session: session, turnID: target.turnID, responseID: target.responseID, contextRevision: 2
            ))
            try await reject("zero timestamp", identity, timestamp: 0)
            try await reject("future timestamp", identity, timestamp: .max)
            try await reject("expired proposal", identity, timestamp: monotonicNow() - 2_000_000_001)

            let duplicate = try await receiveProposal(stack, event: proposalEvent(target, sequence: sequence - 1))
            expect(duplicate.disposition == .rejectedDuplicate, "replayed sequence cannot become fresh")
            let valid = RealtimeResidentBrainEvent(
                identity: identity, sequence: sequence, kind: proposalEvent(target, sequence: sequence).kind,
                ingressTimestampNanoseconds: monotonicNow()
            )
            await stack.provider.holdInterrupt()
            let result = try await receiveProposal(stack, event: valid)
            let decision = confirmedDecision(result.decision, message: "fresh targeted model evidence")
            let timing = runtime.realtimeInterruptionTimingForTesting()
            expect(timing?.decisionID == decision.decisionID && decision.interruptedIdentity == session
                && decision.responseID == target.responseID && decision.turnID == target.turnID,
                "Runtime timestamp binds the exact response and decision")
            expectDecision(await runtime.claimRealtimeResidentBrainInterruptionDecision(for: valid),
                           equals: .ignored(.staleEvidence), "the decision is consumed only once")
            await waitUntil("one held interruption") { await stack.provider.isInterruptHeld() }
            let kernel = OrchestrationKernel(runtimeCore: runtime)
            let oldInput = await kernel.sendRealtimeResidentBrainAudio(inputFrame(session: session))
            expectFailure(oldInput, equals: .invalidIdentity, "no stale input during transition")
            await stack.provider.releaseInterrupt()
            let next = expectRealtimeIdentity(
                await runtime.completeRealtimeResidentBrainInterruption(decision), "one completion"
            )
            expect(next == decision.nextIdentity && next.generation == session.generation + 1
                && next.brainLeaseID == session.brainLeaseID && next.routeEpoch == session.routeEpoch
                && next.residentID == session.residentID && next.runtimeSessionID == session.runtimeSessionID,
                "one generation advance preserves all other authority")

            let staleOutput = RealtimeBrainSemanticOutput(
                canonicalText: "discard this old turn",
                narrativeMemoryCandidates: [.init(
                    identity: identity, candidateID: "stale-v3", memoryType: "confirmed_plan",
                    summary: "old turn", sourceTurnIDs: [target.turnID.rawValue.uuidString.lowercased()],
                    consentSignal: "explicit_remember_request", sensitivityFlags: [],
                    evidenceSource: "explicit_user_statement", inputClassification: "explicit_memory_worthy",
                    confidence: 0.95
                )],
                relationshipEvidenceCandidates: [.init(
                    identity: identity, evidenceType: "explicit_familiarity_or_trust", evidenceDetected: true,
                    evidenceSource: "explicit_user_expression", requiresUserConfirmation: false, confidence: 0.95
                )]
            )
            let staleTool = RealtimeBrainToolCallCandidate(
                identity: identity, callID: .init(rawValue: "old-tool"), toolName: "permission_test_action",
                arguments: Data("{}".utf8)
            )
            let staleEvents: [RealtimeResidentBrainEventKind] = [
                valid.kind, .residentSemanticFinal(staleOutput), .toolCall(staleTool),
                .residentAudioDelta(audioDelta(sequence: 2)), .residentSpeakingStopped
            ]
            for kind in staleEvents {
                await stack.provider.enqueue(.init(identity: identity, sequence: sequence, kind: kind))
                sequence += 1
                let disposition = try await runtime.receiveRealtimeResidentBrainEvent(session: next)
                expect(disposition == .rejectedStale, "old generation event cannot cross N+1")
            }
            let cancels = await stack.provider.interruptCount()
            let count = await stack.provider.responseCreateCount()
            let after = try stack.sessionStore.loadMostRecentDialogueEntries()
            expect(cancels == 1 && count == 1, "no repeated cancellation or generation of replies")
            expect(history == after && memory == runtime.narrativeMemoryDebugSnapshot()
                && relationship == runtime.currentRelationshipState, "no persistence from rejected events")
            print("v3_negative_proposals=13 replay_rejected=1 decision_claims=1 cancels=1 stale_rejected=5 persistence=unchanged")
        }

        static func testV3PlaybackTail(fixture: Data) async throws {
            for settled in [true, false] {
                let stack = try await makeStack(fixture: fixture)
                let runtime = stack.runtime
                runtime.enableAppleVPQwen38LabModelVAD()
                let playback = eventIdentity(stack.target)
                expectRealtimeSuccess(runtime.registerRealtimeResidentBrainPlaybackTarget(playback), "register target")
                let final = RealtimeResidentBrainEvent(
                    identity: playback, sequence: 4, kind: .residentSemanticFinal(.init(canonicalText: "completed"))
                )
                await stack.provider.enqueue(final)
                let disposition = try await runtime.receiveRealtimeResidentBrainEvent(session: playback.session)
                expect(disposition == .accepted(final), "model response reaches its terminal state")
                if settled {
                    expect(runtime.settleRealtimeResidentBrainPlaybackTarget(playback), "retire digital output")
                }
                guard let current = await stack.provider.latestV3Revision() else {
                    fatalError("missing context readback after the completed turn")
                }
                let onset = RealtimeResidentBrainEvent(
                    identity: .init(session: playback.session, turnID: .init(), responseID: nil, contextRevision: current),
                    sequence: 5, kind: .userSpeechStarted, ingressTimestampNanoseconds: monotonicNow()
                )
                await stack.provider.enqueue(onset)
                let accepted = try await runtime.receiveRealtimeResidentBrainEvent(session: onset.identity.session)
                expect(accepted == .accepted(onset), "new user activity is valid in either case")
                let wrongTrigger = RealtimeResidentBrainEvent(
                    identity: .init(session: playback.session, turnID: playback.turnID,
                                    responseID: nil, contextRevision: current),
                    sequence: onset.sequence, kind: onset.kind
                )
                expectDecision(await runtime.claimRealtimeResidentBrainInterruptionDecision(for: wrongTrigger),
                               equals: .ignored(.staleEvidence), "playing turn is not the triggering user turn")
                let result = await runtime.claimRealtimeResidentBrainInterruptionDecision(for: onset)
                if settled {
                    expectDecision(result, equals: .ignored(.staleEvidence), "no target after playback")
                } else {
                    let decision = confirmedDecision(result, message: "terminal response still playing")
                    expect(decision.responseID == playback.responseID && decision.turnID == playback.turnID,
                           "only the registered output is cleared")
                    _ = expectRealtimeIdentity(
                        await runtime.completeRealtimeResidentBrainInterruption(decision), "finish tail interruption"
                    )
                }
                let count = await stack.provider.interruptCount()
                expect(count == (settled ? 0 : 1), "one Runtime interruption only while playback remains")
            }
            print("v3_provider_terminal=playing_interrupt_once settled_no_interrupt=1")
        }

        static func testV3ClearTimingFailures() async throws {
            for (mode, outcome) in [("missingR", "invalidTiming"), ("reversed", "invalidTiming"),
                                    ("expiredR", "timedOut"), ("missingH", "timedOut")] {
                let hardware = FakeVoiceHardware()
                let adapter = MacSpeechNativeRealtimeSession(makeTransport: { hardware.makeTransport() })
                let session = RealtimeBrainSessionIdentity(
                    residentID: "fake", runtimeSessionID: mode, brainLeaseID: UUID(), routeEpoch: 1, generation: 1
                )
                let target = R81Target(session: session, turnID: .init(), responseID: .init(), contextRevision: 1)
                let generation = await adapter.reserveCaptureGeneration()!
                _ = try await adapter.startCapture(session: session, generation: generation) { _ in }
                let engine = hardware.update { $0.graphs[0] }
                let prepared = await adapter.preparePlayback(identity: eventIdentity(target))
                let pcm = nativeResidentPCM().bytes
                let queued = await adapter.enqueue(pcm16Bytes: pcm, sequence: 1, generation: prepared.generation)
                expect(queued.enqueuedChunkCount == 1, "old token has PCM before clear")
                let wrong = RealtimeConfirmedInterruption(
                    decisionID: UUID(), interruptedIdentity: session, nextIdentity: session,
                    turnID: target.turnID, responseID: .init(), hostCommand: .clearPlayback,
                    confirmedAtNanoseconds: monotonicNow()
                )
                let rejected = await adapter.clearConfirmed(
                    wrong, controllerReceivedAt: monotonicNow(), playbackToken: prepared.generation
                )
                expect(rejected.generation == prepared.generation
                    && rejected.lastError == MacSpeechAudioOutputHostError.staleGeneration.rawValue,
                       "wrong response cannot rotate the actual playback token")

                let receivedAt = monotonicNow()
                let confirmedAt: UInt64? = switch mode {
                case "missingR": nil
                case "reversed": receivedAt + 1
                case "expiredR": receivedAt - 60_000_000
                default: receivedAt
                }
                let decision = RealtimeConfirmedInterruption(
                    decisionID: UUID(), interruptedIdentity: session, nextIdentity: session,
                    turnID: target.turnID, responseID: target.responseID, hostCommand: .clearPlayback,
                    confirmedAtNanoseconds: confirmedAt
                )
                let staleToken = prepared.generation - 1
                let stale = await adapter.clearConfirmed(decision, controllerReceivedAt: receivedAt, playbackToken: staleToken)
                expect(stale.generation == prepared.generation
                    && stale.lastError == MacSpeechAudioOutputHostError.staleGeneration.rawValue,
                       "stale token cannot clear the current playback")
                let failed = await adapter.clearConfirmed(
                    decision, controllerReceivedAt: receivedAt, playbackToken: prepared.generation
                )
                let evidence = await adapter.nativeVoiceDiagnosticReadback().interruptionClears
                expect(evidence.count == 3 && evidence.prefix(2).allSatisfy {
                    $0.outcome == "identityMismatch" && $0.clearToken == nil && $0.hostCompletedAtNanoseconds == nil
                } && evidence[1].requestedPlaybackToken == staleToken,
                       "wrong response and stale token have no attributed clear")
                let record = evidence.last
                expect(record?.decisionID == decision.decisionID && record?.outcome == outcome
                    && record?.confirmedAtNanoseconds == confirmedAt
                    && record?.controllerReceivedAtNanoseconds == receivedAt
                    && record?.hostCompletedAtNanoseconds == nil, "no timestamp fabricated for \(mode)")
                expect(failed.lastError == MacSpeechAudioOutputHostError.consumerTimedOut.rawValue
                    && record?.playback?.token == prepared.generation && record?.clearToken == prepared.generation + 1,
                       "failed evidence still invalidates old PCM for \(mode)")
                let zeros = engine.render(113, sampleTime: 96_000, hostTime: mach_absolute_time(), flags: 3)
                expect(zeros.allSatisfy { $0 == 0 }, "old PCM cannot play after \(mode)")
                _ = await adapter.close()
                let sealed = await adapter.nativeVoiceDiagnosticReadback()
                expect(sealed.interruptionClears.last?.outcome == outcome && engine.read().stops == 1,
                       "closing the route keeps the diagnostic and stops once")
            }
            print("v3_clear_timing_controls=PASS missing_R reversed_R_C expired_R missing_H wrong_response stale_token")
        }

        static func verifyV3Recovery(
            _ adapter: MacSpeechNativeRealtimeSession, provider: R81RealtimeProvider, controller: AppController,
            engine: FakeVoiceEngine, next: RealtimeBrainSessionIdentity, samplePosition: Int
        ) async throws {
            let target = R81Target(session: next, turnID: .init(), responseID: .init(), contextRevision: 1)
            let user = RealtimeBrainEventIdentity(
                session: next, turnID: target.turnID, responseID: nil, contextRevision: 1
            )
            await provider.enqueue(.init(identity: user, sequence: 1, kind: .userSpeechStarted))
            try await feedNativeCapture(
                engine, packets: 10, samplePosition: samplePosition, hostStart: monotonicNow(), includeNearEnd: true
            )
            await provider.enqueue(.init(identity: user, sequence: 2, kind: .userSpeechStopped))
            await provider.enqueue(.init(identity: user, sequence: 3, kind: .userTranscriptFinal("next turn")))
            await waitUntil("Runtime authorizes N+1 before receiving its audio") {
                await provider.responseCreateCount() >= 2
            }
            let commands = await provider.recordedResponseCreateCommands()
            expect(commands.count == 2 && commands.last?.identity == user, "exactly one new response")
            await provider.enqueue(.init(
                identity: eventIdentity(target), sequence: 4, kind: .residentAudioDelta(nativeResidentPCM())
            ))
            await waitUntil("new generation plays") { controller.realtimeFullDuplexSpeechStatus.phase == .speaking }
            await provider.enqueue(.init(identity: eventIdentity(target), sequence: 5, kind: .residentSpeakingStopped))
            await waitUntil("new generation finishes") { controller.realtimeFullDuplexSpeechStatus.phase == .listening }
            let facts = try await nativeVoiceDiagnostic(adapter)
            let handoff = facts["lastDigitalHandoff"] as? [String: Any]
            let playback = handoff?["playback"] as? [String: Any]
            let authority = playback?["authority"] as? [String: Any]
            let cancels = await provider.interruptCount()
            expect(authority?["runtimeGeneration"] as? UInt64 == next.generation && cancels == 1,
                   "N+1 hands off on the same graph without a second cancellation")
            print("v3_recovery=authorized_played_eos_listening")
        }
    }
#endif
