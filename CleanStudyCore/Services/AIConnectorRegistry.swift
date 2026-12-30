import Foundation

/// Central registry of known AI connectors and their honest per-platform capability descriptors.
public struct AIConnectorRegistry: Sendable {
    public private(set) var allConnectors: [AIConnectorDescriptor]

    public init(connectors: [AIConnectorDescriptor]) {
        self.allConnectors = connectors
    }

    public func descriptor(forID id: String) -> AIConnectorDescriptor? {
        allConnectors.first { $0.id == id }
    }

    public func connectors(supporting platform: ConnectorPlatform) -> [AIConnectorDescriptor] {
        allConnectors.filter { $0.supports(platform: platform) }
    }

    public func connectors(in category: ConnectorCategory) -> [AIConnectorDescriptor] {
        allConnectors.filter { $0.category == category }
    }

    public func keylessConnectors(on platform: ConnectorPlatform) -> [AIConnectorDescriptor] {
        allConnectors.filter { $0.supports(platform: platform) && !$0.requiresAPIKey }
    }

    public mutating func register(_ descriptor: AIConnectorDescriptor) {
        if let index = allConnectors.firstIndex(where: { $0.id == descriptor.id }) {
            allConnectors[index] = descriptor
        } else {
            allConnectors.append(descriptor)
        }
    }

    public func registering(_ descriptor: AIConnectorDescriptor) -> AIConnectorRegistry {
        var copy = self
        copy.register(descriptor)
        return copy
    }

    // MARK: - Built-in Initial Registry

    public static let builtIn = AIConnectorRegistry(connectors: [
        makeConsumerAppDescriptor(
            id: "qianwen",
            displayName: "千问",
            vendor: "Alibaba",
            applicableScope: "通过系统分享或剪贴板将便携上下文包交由用户手机端已安装的千问 App 处理，并由用户手动回填结果。"
        ),
        makeConsumerAppDescriptor(
            id: "doubao",
            displayName: "豆包",
            vendor: "ByteDance",
            applicableScope: "通过系统分享或剪贴板将便携上下文包交由用户手机端已安装的豆包 App 处理，并由用户手动回填结果。"
        ),
        makeConsumerAppDescriptor(
            id: "yuanbao",
            displayName: "元宝",
            vendor: "Tencent",
            applicableScope: "通过系统分享或剪贴板将便携上下文包交由用户手机端已安装的腾讯元宝 App 处理，并由用户手动回填结果。"
        ),
        makeConsumerAppDescriptor(
            id: "chatgpt",
            displayName: "ChatGPT",
            vendor: "OpenAI",
            applicableScope: "通过系统分享或剪贴板将便携上下文包交由用户手机端已安装的 ChatGPT App 处理；ChatGPT 消费者会员不等于 OpenAI API 权限。"
        ),
        makeConsumerAppDescriptor(
            id: "gemini",
            displayName: "Gemini",
            vendor: "Google",
            applicableScope: "通过系统分享或剪贴板将便携上下文包交由用户手机端已安装的 Gemini App 处理；消费者订阅权益不等于 Gemini API 权限。"
        ),
        makeCustomAPIDescriptor()
    ])

    private static func makeConsumerAppDescriptor(
        id: String,
        displayName: String,
        vendor: String,
        applicableScope: String
    ) -> AIConnectorDescriptor {
        let iosClaims: [CapabilityClaim] = [
            CapabilityClaim(
                capability: .openTargetApp,
                status: .unverified,
                scope: "iOS 端尚未完成目标 App URL Scheme / Universal Link 真机跳转实测",
                evidence: "当前暂未在真机验证 \(displayName) 的公开唤起协议，保持诚实未验证状态。"
            ),
            CapabilityClaim(
                capability: .passText,
                status: .requiresManualAction,
                scope: "iOS 端通过系统分享菜单（UIActivityViewController）或剪贴板复制便携上下文包",
                evidence: "已实现 PromptBuilder.buildPortableContextPacket，需用户在系统分享/粘贴中手动选择目标 App。"
            ),
            CapabilityClaim(
                capability: .passImage,
                status: .requiresManualAction,
                scope: "iOS 端通过系统分享传入图片给目标 App",
                evidence: "依赖系统 Share Sheet 手动选择，尚无第三方 App 静默传图公开接口。"
            ),
            CapabilityClaim(
                capability: .autoSubmit,
                status: .verifiedUnsupported,
                scope: "iOS 消费者 App 无公开自动发送/静默提交接口",
                evidence: "受 iOS 沙盒与已核实的第三方 iOS 公开接口限制，禁止静默操控其他 App 自动发送。"
            ),
            CapabilityClaim(
                capability: .receiveReply,
                status: .requiresManualAction,
                scope: "用户从外部 AI App 复制回答并回填到 CleanStudy",
                evidence: "V1.5 已在 HistoryStore.appendMessage 与 QAMessage 中支持手动回填与可信度分级。"
            ),
            CapabilityClaim(
                capability: .continuousConversation,
                status: .requiresManualAction,
                scope: "借助 CleanStudy 便携上下文包手动接力多轮对话",
                evidence: "可通过再次生成 ContextPacket 实现跨轮次接力，但每次仍需用户手动交互。"
            )
        ]

        // Android is intentionally kept completely unverified until an Android client exists and is tested.
        let androidClaims = ConnectorCapabilityKey.allCases.map { key in
            CapabilityClaim(
                capability: key,
                status: .unverified,
                scope: "Android 端尚未立项实现与真机测试",
                evidence: "不得将 iOS 端能力状态直接推论到 Android 端。"
            )
        }

        return AIConnectorDescriptor(
            id: id,
            displayName: displayName,
            vendor: vendor,
            category: .consumerApp,
            supportedPlatforms: [.iOS, .android],
            requiresAPIKey: false,
            apiKeyPolicy: .notRequired,
            requiresUserManualAction: true,
            consumerAccountDoesNotGrantAPI: true,
            applicableScope: applicableScope,
            platformProfiles: [
                PlatformCapabilityProfile(platform: .iOS, claims: iosClaims),
                PlatformCapabilityProfile(platform: .android, claims: androidClaims)
            ],
            extensibleMetadata: [
                "handoffProtocol": "ContextPacket-V1.5",
                "defaultUserTier": "keyless"
            ]
        )
    }

    private static func makeCustomAPIDescriptor() -> AIConnectorDescriptor {
        let iosClaims: [CapabilityClaim] = [
            CapabilityClaim(
                capability: .openTargetApp,
                status: .verifiedUnsupported,
                scope: "纯 HTTP 接口连接器无对应第三方客户端可打开",
                evidence: "直接通过 URLSession 请求用户配置的 OpenAI 兼容端点。"
            ),
            CapabilityClaim(
                capability: .passText,
                status: .verifiedSupported,
                scope: "iOS 端发送文本消息与最近 8 轮上下文",
                evidence: "由 OpenAICompatibleAIAssistant 实现，并经 AIAssistantTests 云端单测验证。"
            ),
            CapabilityClaim(
                capability: .passImage,
                status: .conditionallySupported,
                scope: "取决于用户配置的模型是否支持多模态视觉载荷，且当前尚未接入图片 payload 组装",
                evidence: "OpenAICompatibleAIAssistant 当前仅组装文本 messages，未来可扩展 image_url 内容块。"
            ),
            CapabilityClaim(
                capability: .autoSubmit,
                status: .verifiedSupported,
                scope: "用户主动触发问答后自动向配置端点发起 POST /chat/completions",
                evidence: "OpenAICompatibleAIAssistant.answer(question:record:) 自动构造并发送请求。"
            ),
            CapabilityClaim(
                capability: .receiveReply,
                status: .verifiedSupported,
                scope: "直接解析响应 JSON 中的 choices[0].message.content",
                evidence: "经 AIAssistantTests 与 MockURLProtocol 测试验证。"
            ),
            CapabilityClaim(
                capability: .continuousConversation,
                status: .verifiedSupported,
                scope: "自动携带 record.qaMessages 最近 8 轮历史记录",
                evidence: "OpenAICompatibleAIAssistant 拼接历史消息并在 TaskContextTests/AIAssistantTests 中验证。"
            )
        ]

        let androidClaims = ConnectorCapabilityKey.allCases.map { key in
            CapabilityClaim(
                capability: key,
                status: .unverified,
                scope: "Android 端尚未实现 HTTP 连接器客户端",
                evidence: "跨平台共享配置协议，但 Android 端实际运行尚未验证。"
            )
        }

        return AIConnectorDescriptor(
            id: "custom-openai-api",
            displayName: "自定义 API 连接器",
            vendor: "OpenAI-Compatible / Local Ollama",
            category: .apiProvider,
            supportedPlatforms: [.iOS, .android],
            requiresAPIKey: true,
            apiKeyPolicy: .optionalForLocalEndpoint,
            requiresUserManualAction: false,
            consumerAccountDoesNotGrantAPI: true,
            applicableScope: "高级可选路径：连接用户自行配置的 OpenAI 兼容云端 API（需 API Key，存 Keychain）或局域网 Ollama（可选免 Key）。",
            platformProfiles: [
                PlatformCapabilityProfile(platform: .iOS, claims: iosClaims),
                PlatformCapabilityProfile(platform: .android, claims: androidClaims)
            ],
            extensibleMetadata: [
                "protocol": "openai-chat-completions",
                "keyStorage": "KeychainStore"
            ]
        )
    }
}
