import XCTest
@testable import CleanStudyCore

final class AIConnectorTests: XCTestCase {
    func testBuiltInRegistryContainsAllExpectedInitialConnectors() {
        let registry = AIConnectorRegistry.builtIn
        let expectedIDs = ["qianwen", "doubao", "yuanbao", "chatgpt", "gemini", "custom-openai-api"]

        for id in expectedIDs {
            XCTAssertNotNil(registry.descriptor(forID: id), "Missing built-in connector: \(id)")
        }
        XCTAssertEqual(registry.allConnectors.count, expectedIDs.count)
    }

    func testAllFiveVerificationStatusesAreRepresentedAndDistinct() {
        let registry = AIConnectorRegistry.builtIn
        let allStatuses = Set(
            registry.allConnectors
                .flatMap(\.platformProfiles)
                .flatMap(\.claims)
                .map(\.status)
        )

        XCTAssertEqual(allStatuses, Set(CapabilityVerificationStatus.allCases))
        XCTAssertEqual(CapabilityVerificationStatus.allCases.count, 5)
    }

    func testConsumerAppsDoNotRequireAPIKeyAndSeparateMembershipFromAPI() {
        let registry = AIConnectorRegistry.builtIn
        let consumerIDs = ["qianwen", "doubao", "yuanbao", "chatgpt", "gemini"]

        for id in consumerIDs {
            guard let descriptor = registry.descriptor(forID: id) else {
                return XCTFail("Missing consumer connector: \(id)")
            }
            XCTAssertEqual(descriptor.category, .consumerApp)
            XCTAssertFalse(descriptor.requiresAPIKey)
            XCTAssertEqual(descriptor.apiKeyPolicy, .notRequired)
            XCTAssertTrue(descriptor.requiresUserManualAction)
            XCTAssertTrue(descriptor.consumerAccountDoesNotGrantAPI)

            // Opening app is unverified until real device check; auto-submit is unsupported; text passing is manual.
            XCTAssertEqual(descriptor.status(for: .openTargetApp, on: .iOS), .unverified)
            XCTAssertEqual(descriptor.status(for: .passText, on: .iOS), .requiresManualAction)
            XCTAssertEqual(descriptor.status(for: .autoSubmit, on: .iOS), .verifiedUnsupported)
            XCTAssertEqual(descriptor.status(for: .receiveReply, on: .iOS), .requiresManualAction)
        }
    }

    func testCustomAPIConnectorDistinguishesAPIPathFromConsumerApps() {
        guard let api = AIConnectorRegistry.builtIn.descriptor(forID: "custom-openai-api") else {
            return XCTFail("Missing custom-openai-api connector")
        }

        XCTAssertEqual(api.category, .apiProvider)
        XCTAssertTrue(api.requiresAPIKey)
        XCTAssertEqual(api.apiKeyPolicy, .optionalForLocalEndpoint)
        XCTAssertFalse(api.requiresUserManualAction)
        XCTAssertTrue(api.consumerAccountDoesNotGrantAPI)

        XCTAssertEqual(api.status(for: .openTargetApp, on: .iOS), .verifiedUnsupported)
        XCTAssertEqual(api.status(for: .passText, on: .iOS), .verifiedSupported)
        XCTAssertEqual(api.status(for: .passImage, on: .iOS), .conditionallySupported)
        XCTAssertEqual(api.status(for: .autoSubmit, on: .iOS), .verifiedSupported)
        XCTAssertEqual(api.status(for: .receiveReply, on: .iOS), .verifiedSupported)
        XCTAssertEqual(api.status(for: .continuousConversation, on: .iOS), .verifiedSupported)
    }

    func testPlatformIsolationKeepsAndroidCapabilitiesUnverified() {
        let registry = AIConnectorRegistry.builtIn

        for descriptor in registry.allConnectors {
            for capability in ConnectorCapabilityKey.allCases {
                XCTAssertEqual(
                    descriptor.status(for: capability, on: .android),
                    .unverified,
                    "Android capability \(capability.rawValue) for \(descriptor.id) must remain unverified"
                )
            }
            // Web profile is not registered yet; querying it must return .unverified, never .verifiedUnsupported.
            XCTAssertEqual(descriptor.status(for: .passText, on: .web), .unverified)
        }
    }

    func testRegistryExtensibilityAndCodableCompatibility() throws {
        let localOllama = AIConnectorDescriptor(
            id: "local-ollama",
            displayName: "本地 Ollama",
            vendor: "Ollama",
            category: .localModel,
            supportedPlatforms: [.iOS, .macOS],
            requiresAPIKey: false,
            apiKeyPolicy: .notRequired,
            requiresUserManualAction: false,
            applicableScope: "局域网或本机免 Key 模型服务",
            platformProfiles: [
                PlatformCapabilityProfile(
                    platform: .iOS,
                    claims: [
                        CapabilityClaim(
                            capability: .passText,
                            status: .conditionallySupported,
                            scope: "需同一局域网可达",
                            evidence: "OpenAICompatibleAIAssistant 支持自定义局域网 URL"
                        )
                    ]
                )
            ],
            extensibleMetadata: ["defaultModel": "qwen2.5:7b"]
        )

        let extended = AIConnectorRegistry.builtIn.registering(localOllama)
        XCTAssertEqual(extended.allConnectors.count, 7)
        XCTAssertEqual(extended.descriptor(forID: "local-ollama")?.status(for: .passText, on: .iOS), .conditionallySupported)
        XCTAssertEqual(extended.descriptor(forID: "local-ollama")?.status(for: .passImage, on: .iOS), .unverified)

        let encoded = try JSONEncoder().encode(localOllama)
        let decoded = try JSONDecoder().decode(AIConnectorDescriptor.self, from: encoded)
        XCTAssertEqual(decoded, localOllama)

        let minimalJSON = """
        {
          "id": "future-ai",
          "displayName": "Future AI",
          "vendor": "Future",
          "category": "consumerApp"
        }
        """.data(using: .utf8)!
        let minimalDecoded = try JSONDecoder().decode(AIConnectorDescriptor.self, from: minimalJSON)
        XCTAssertEqual(minimalDecoded.apiKeyPolicy, .notRequired)
        XCTAssertTrue(minimalDecoded.consumerAccountDoesNotGrantAPI)
        XCTAssertEqual(minimalDecoded.status(for: .openTargetApp, on: .iOS), .unverified)
    }
}
