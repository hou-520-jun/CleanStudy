import Foundation

/// Target execution platform for an AI connector.
/// Capabilities verified on one platform must NEVER be assumed on another.
public enum ConnectorPlatform: String, Codable, CaseIterable, Hashable, Sendable {
    case iOS
    case android
    case macOS
    case web

    public var displayName: String {
        switch self {
        case .iOS: return "iOS"
        case .android: return "Android"
        case .macOS: return "macOS"
        case .web: return "Web"
        }
    }
}

/// High-level connector category distinguishing consumer AI apps from provider APIs and local models.
public enum ConnectorCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case consumerApp
    case apiProvider
    case localModel

    public var displayName: String {
        switch self {
        case .consumerApp: return "消费者 AI App"
        case .apiProvider: return "服务商 API 接口"
        case .localModel: return "本地模型"
        }
    }
}

/// Five honest verification states required for every connector capability claim.
public enum CapabilityVerificationStatus: String, Codable, CaseIterable, Hashable, Sendable {
    case verifiedSupported
    case verifiedUnsupported
    case requiresManualAction
    case conditionallySupported
    case unverified

    public var displayName: String {
        switch self {
        case .verifiedSupported: return "已验证支持"
        case .verifiedUnsupported: return "已验证不支持"
        case .requiresManualAction: return "需要用户手动操作"
        case .conditionallySupported: return "有条件支持"
        case .unverified: return "尚未验证"
        }
    }
}

/// Core capabilities evaluated per platform for each AI connector.
public enum ConnectorCapabilityKey: String, Codable, CaseIterable, Hashable, Sendable {
    case openTargetApp
    case passText
    case passImage
    case autoSubmit
    case receiveReply
    case continuousConversation

    public var displayName: String {
        switch self {
        case .openTargetApp: return "打开目标 App"
        case .passText: return "传递文本"
        case .passImage: return "传递图片"
        case .autoSubmit: return "自动提交"
        case .receiveReply: return "接收回答"
        case .continuousConversation: return "连续对话"
        }
    }
}

/// Explicit API key policy separating consumer apps from developer API endpoints.
public enum APIKeyPolicy: String, Codable, CaseIterable, Hashable, Sendable {
    case notRequired
    case optionalForLocalEndpoint
    case required

    public var displayName: String {
        switch self {
        case .notRequired: return "免 API Key（使用用户自有 App 账号）"
        case .optionalForLocalEndpoint: return "云端需 API Key，本地端点可选免 Key"
        case .required: return "必须配置 API Key"
        }
    }
}

/// Single capability assertion with explicit scope and verifiable evidence.
public struct CapabilityClaim: Codable, Equatable, Hashable, Sendable {
    public var capability: ConnectorCapabilityKey
    public var status: CapabilityVerificationStatus
    public var scope: String
    public var evidence: String
    public var verifiedAt: String?

    public init(
        capability: ConnectorCapabilityKey,
        status: CapabilityVerificationStatus,
        scope: String,
        evidence: String,
        verifiedAt: String? = nil
    ) {
        self.capability = capability
        self.status = status
        self.scope = scope
        self.evidence = evidence
        self.verifiedAt = verifiedAt
    }
}

/// Per-platform capability matrix so iOS and Android claims remain strictly isolated.
public struct PlatformCapabilityProfile: Codable, Equatable, Hashable, Sendable {
    public var platform: ConnectorPlatform
    public var claims: [CapabilityClaim]

    public init(platform: ConnectorPlatform, claims: [CapabilityClaim]) {
        self.platform = platform
        self.claims = claims
    }

    public func claim(for capability: ConnectorCapabilityKey) -> CapabilityClaim? {
        claims.first { $0.capability == capability }
    }
}

/// Unified, extensible capability descriptor for an AI app, provider API, or local model connector.
public struct AIConnectorDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var vendor: String
    public var category: ConnectorCategory
    public var supportedPlatforms: [ConnectorPlatform]
    public var requiresAPIKey: Bool
    public var apiKeyPolicy: APIKeyPolicy
    public var requiresUserManualAction: Bool
    public var consumerAccountDoesNotGrantAPI: Bool
    public var applicableScope: String
    public var platformProfiles: [PlatformCapabilityProfile]
    public var extensibleMetadata: [String: String]

    public init(
        id: String,
        displayName: String,
        vendor: String,
        category: ConnectorCategory,
        supportedPlatforms: [ConnectorPlatform],
        requiresAPIKey: Bool,
        apiKeyPolicy: APIKeyPolicy,
        requiresUserManualAction: Bool,
        consumerAccountDoesNotGrantAPI: Bool = true,
        applicableScope: String,
        platformProfiles: [PlatformCapabilityProfile],
        extensibleMetadata: [String: String] = [:]
    ) {
        self.id = id
        self.displayName = displayName
        self.vendor = vendor
        self.category = category
        self.supportedPlatforms = supportedPlatforms
        self.requiresAPIKey = requiresAPIKey
        self.apiKeyPolicy = apiKeyPolicy
        self.requiresUserManualAction = requiresUserManualAction
        self.consumerAccountDoesNotGrantAPI = consumerAccountDoesNotGrantAPI
        self.applicableScope = applicableScope
        self.platformProfiles = platformProfiles
        self.extensibleMetadata = extensibleMetadata
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case displayName
        case vendor
        case category
        case supportedPlatforms
        case requiresAPIKey
        case apiKeyPolicy
        case requiresUserManualAction
        case consumerAccountDoesNotGrantAPI
        case applicableScope
        case platformProfiles
        case extensibleMetadata
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let displayName = try container.decode(String.self, forKey: .displayName)
        let vendor = try container.decode(String.self, forKey: .vendor)
        let category = try container.decode(ConnectorCategory.self, forKey: .category)
        let supportedPlatforms = try container.decodeIfPresent([ConnectorPlatform].self, forKey: .supportedPlatforms) ?? []
        let requiresAPIKey = try container.decodeIfPresent(Bool.self, forKey: .requiresAPIKey) ?? (category == .apiProvider)
        let defaultPolicy: APIKeyPolicy = requiresAPIKey ? .required : .notRequired
        let apiKeyPolicy = try container.decodeIfPresent(APIKeyPolicy.self, forKey: .apiKeyPolicy) ?? defaultPolicy
        let requiresUserManualAction = try container.decodeIfPresent(Bool.self, forKey: .requiresUserManualAction) ?? (category == .consumerApp)
        let consumerAccountDoesNotGrantAPI = try container.decodeIfPresent(Bool.self, forKey: .consumerAccountDoesNotGrantAPI) ?? true
        let applicableScope = try container.decodeIfPresent(String.self, forKey: .applicableScope) ?? ""
        let platformProfiles = try container.decodeIfPresent([PlatformCapabilityProfile].self, forKey: .platformProfiles) ?? []
        let extensibleMetadata = try container.decodeIfPresent([String: String].self, forKey: .extensibleMetadata) ?? [:]

        self.id = id
        self.displayName = displayName
        self.vendor = vendor
        self.category = category
        self.supportedPlatforms = supportedPlatforms
        self.requiresAPIKey = requiresAPIKey
        self.apiKeyPolicy = apiKeyPolicy
        self.requiresUserManualAction = requiresUserManualAction
        self.consumerAccountDoesNotGrantAPI = consumerAccountDoesNotGrantAPI
        self.applicableScope = applicableScope
        self.platformProfiles = platformProfiles
        self.extensibleMetadata = extensibleMetadata
    }

    public func supports(platform: ConnectorPlatform) -> Bool {
        supportedPlatforms.contains(platform)
    }

    public func profile(for platform: ConnectorPlatform) -> PlatformCapabilityProfile? {
        platformProfiles.first { $0.platform == platform }
    }

    public func claim(for capability: ConnectorCapabilityKey, on platform: ConnectorPlatform) -> CapabilityClaim? {
        profile(for: platform)?.claim(for: capability)
    }

    /// Returns `.unverified` whenever a capability or platform profile has not been explicitly recorded.
    public func status(for capability: ConnectorCapabilityKey, on platform: ConnectorPlatform) -> CapabilityVerificationStatus {
        claim(for: capability, on: platform)?.status ?? .unverified
    }
}
