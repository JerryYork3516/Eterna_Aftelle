import Foundation

enum QwenRealtimeRuntimeComposition {
    static func makeRuntimeCore(
        credentialReader: ProviderCredentialReading,
        realtimeBrainConfiguration: QwenRealtimeResidentBrainConfiguration,
        realtimeBrainConfigurationProvider:
            (@Sendable () -> QwenRealtimeResidentBrainConfiguration)? = nil
    ) -> RuntimeCore {
        let realtimeResidentBrainProvider =
            QwenRealtimeResidentBrainAdapter(
                credentialReader: credentialReader,
                transport: URLSessionRealtimeWebSocketTransport(),
                configuration: realtimeBrainConfiguration,
                configurationProvider: realtimeBrainConfigurationProvider
            )
        let router = ProviderRouter(
            credentialReader: credentialReader,
            realtimeResidentBrainProvider: realtimeResidentBrainProvider
        )
        return makeRuntimeCore(router: router)
    }

    #if DEBUG
    @MainActor
    static func makeDebugRuntimeCore(
        credentialReader: ProviderCredentialReading,
        diagnosticBuffer: NativeSpeechDiagnosticBuffer,
        realtimeBrainConfiguration: QwenRealtimeResidentBrainConfiguration,
        asrConfiguration: QwenRealtimeASRConfiguration,
        ttsConfiguration: QwenRealtimeTTSConfiguration,
        realtimeBrainConfigurationProvider:
            (@Sendable () -> QwenRealtimeResidentBrainConfiguration)? = nil
    ) -> RuntimeCore {
        let realtimeResidentBrainProvider =
            QwenRealtimeResidentBrainAdapter(
                credentialReader: credentialReader,
                transport: URLSessionRealtimeWebSocketTransport(
                    diagnosticBuffer: diagnosticBuffer,
                    diagnosticRouteKind: .realtimeBrain
                ),
                configuration: realtimeBrainConfiguration,
                diagnosticBuffer: diagnosticBuffer,
                configurationProvider: realtimeBrainConfigurationProvider
            )
        let nativeSpeechProvider = QwenRealtimeAdapter(
            credentialReader: credentialReader,
            transport: URLSessionRealtimeWebSocketTransport(
                diagnosticBuffer: diagnosticBuffer,
                diagnosticRouteKind: .nativeSpeech
            ),
            diagnosticBuffer: diagnosticBuffer
        )
        let asrProvider = QwenRealtimeASRAdapter(
            credentialReader: credentialReader,
            transport: URLSessionRealtimeWebSocketTransport(
                diagnosticBuffer: diagnosticBuffer,
                diagnosticRouteKind: .cascadedASR
            ),
            configuration: asrConfiguration,
            diagnosticBuffer: diagnosticBuffer
        )
        let ttsProvider = QwenRealtimeTTSAdapter(
            credentialReader: credentialReader,
            transport: URLSessionRealtimeWebSocketTransport(
                diagnosticBuffer: diagnosticBuffer,
                diagnosticRouteKind: .cascadedTTS
            ),
            configuration: ttsConfiguration
        )
        let router = ProviderRouter(
            credentialReader: credentialReader,
            asrProvider: asrProvider,
            ttsProvider: ttsProvider,
            nativeSpeechProvider: nativeSpeechProvider,
            realtimeResidentBrainProvider:
                realtimeResidentBrainProvider
        )
        let runtime = makeRuntimeCore(router: router)
        runtime.attachNativeSpeechDiagnosticBuffer(diagnosticBuffer)
        #if APPLE_VP_QWEN38_LAB
        if realtimeBrainConfiguration.isAppleVPQwen38Lab {
            runtime.enableAppleVPQwen38LabModelVAD()
        }
        #endif
        return runtime
    }
    #endif

    private static func makeRuntimeCore(
        router: ProviderRouter
    ) -> RuntimeCore {
        let runtime = RuntimeCore(
            executionEngine: ExecutionEngine(providerRouter: router),
            providerRouter: router
        )
        return runtime
    }
}
