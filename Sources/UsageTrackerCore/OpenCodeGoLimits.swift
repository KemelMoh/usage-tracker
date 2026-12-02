import Foundation

/// A model's monthly USD-equivalent allowance and an optional illustrative
/// request estimate, when an explicitly chosen source provides one.
public struct OpenCodeGoAllowance: Codable, Hashable, Sendable {
    public let monthlyLimitUSD: Double?
    public let estimatedRequestsPerMonth: Int?
    public let isUnlimited: Bool

    public init(
        monthlyLimitUSD: Double?,
        estimatedRequestsPerMonth: Int?,
        isUnlimited: Bool = false
    ) {
        self.monthlyLimitUSD = monthlyLimitUSD
        self.estimatedRequestsPerMonth = estimatedRequestsPerMonth
        self.isUnlimited = isUnlimited
    }
}

public struct OpenCodeGoPlanLimits: Codable, Hashable, Sendable {
    public let go: OpenCodeGoAllowance
    public let goPlus: OpenCodeGoAllowance
    public let goTeams: OpenCodeGoAllowance?

    public init(
        go: OpenCodeGoAllowance,
        goPlus: OpenCodeGoAllowance,
        goTeams: OpenCodeGoAllowance? = nil
    ) {
        self.go = go
        self.goPlus = goPlus
        self.goTeams = goTeams
    }
}

public enum OpenCodeGoLimitsSource: String, Codable, Hashable, Sendable {
    case publicAPI
    case bundledFallback
    case legacyStored
}

public struct OpenCodeGoLimitsMetadata: Codable, Hashable, Sendable {
    public static let maximumAge: TimeInterval = 24 * 3_600

    public let source: OpenCodeGoLimitsSource
    public let asOf: Date?
    public let refreshError: String?

    public init(source: OpenCodeGoLimitsSource, asOf: Date?, refreshError: String? = nil) {
        self.source = source
        self.asOf = asOf
        self.refreshError = refreshError
    }

    public func isFresh(at now: Date) -> Bool {
        guard source == .publicAPI,
              refreshError == nil,
              let asOf else {
            return false
        }
        let age = now.timeIntervalSince(asOf)
        return age >= 0 && age < Self.maximumAge
    }
}

public struct OpenCodeGoLimitsResolution: Sendable {
    public let limits: [String: OpenCodeGoPlanLimits]
    public let metadata: OpenCodeGoLimitsMetadata

    public init(limits: [String: OpenCodeGoPlanLimits], metadata: OpenCodeGoLimitsMetadata) {
        self.limits = limits
        self.metadata = metadata
    }
}

/// Plan limits from OpenCode's public models API, with a dated bundled fallback
/// for offline use. The fallback was last verified against the Console on
/// 2026-11-04 and must be displayed as backup data, not a current API result.
public enum OpenCodeGoUsageLimits {
    private typealias Plans = OpenCodeGoPlanLimits

    public static let fallbackAsOf = DateUtils.parseISO("2026-11-04T00:00:00Z")!

    private static let unlimited = OpenCodeGoAllowance(
        monthlyLimitUSD: nil,
        estimatedRequestsPerMonth: nil,
        isUnlimited: true
    )

    public static let fallback: [String: OpenCodeGoPlanLimits] = [
        "beam-free": Plans(go: unlimited, goPlus: unlimited),
        "claude-haiku-5-5": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 19_230),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 76_920)
        ),
        "deepseek-v4-pro": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 5_200),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 20_800)
        ),
        "deepseek-v4.1-flash": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 100, estimatedRequestsPerMonth: 216_670),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 200, estimatedRequestsPerMonth: 433_330)
        ),
        "gemini-4-argon": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 30, estimatedRequestsPerMonth: 2_120),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 120, estimatedRequestsPerMonth: 8_480)
        ),
        "glm-5.2": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 4_300),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 180, estimatedRequestsPerMonth: 12_900)
        ),
        "glm-5.3": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 1_080),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 120, estimatedRequestsPerMonth: 8_640)
        ),
        "glm-5.3-flash": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 31_580),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 180, estimatedRequestsPerMonth: 94_740)
        ),
        "gpt-5.6-luna": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 10_250),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 41_000)
        ),
        "gpt-6-luna": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 21_130),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 84_520)
        ),
        "grok-4.7": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 845),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 3_380)
        ),
        "hy3": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 21_500),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 240, estimatedRequestsPerMonth: 86_000)
        ),
        "hy4-preview": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 30, estimatedRequestsPerMonth: 6_770),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 120, estimatedRequestsPerMonth: 27_080)
        ),
        "iceman-contributor-free": Plans(go: unlimited, goPlus: unlimited),
        "kimi-k2.7-code": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 6_750),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 180, estimatedRequestsPerMonth: 20_250)
        ),
        "kimi-k3": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 490),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 1_960)
        ),
        "kimi-k3.1-pro": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 735),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 2_941)
        ),
        "longcat-2.0": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 57_200),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 240, estimatedRequestsPerMonth: 228_800)
        ),
        "minimax-m3": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 16_000),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 180, estimatedRequestsPerMonth: 48_000)
        ),
        "minimax-m3.1-flash": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 20, estimatedRequestsPerMonth: 19_380),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 80, estimatedRequestsPerMonth: 77_520)
        ),
        "mimo-v2.5": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 150_400),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 120, estimatedRequestsPerMonth: 300_800)
        ),
        "mimo-v2.5-pro": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 16_300),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 65_200)
        ),
        "mimo-v2.6-flash": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 150_400),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 120, estimatedRequestsPerMonth: 300_800)
        ),
        "mimo-v2.6-pro": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 16_300),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 65_200)
        ),
        "muse-spark-1.2-contributor": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 226_600),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 120, estimatedRequestsPerMonth: 453_200)
        ),
        "muse-spark-1.3-contributor": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 226_600),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 120, estimatedRequestsPerMonth: 453_200)
        ),
        "qwen3.7-plus": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 21_600),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 180, estimatedRequestsPerMonth: 64_800)
        ),
        "qwen3.8-flash": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 30, estimatedRequestsPerMonth: 27_000),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 90, estimatedRequestsPerMonth: 81_000)
        ),
        "qwen3.8-max": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 810),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 3_240)
        ),
        "step-5-preview": Plans(
            go: OpenCodeGoAllowance(monthlyLimitUSD: 15, estimatedRequestsPerMonth: 2_130),
            goPlus: OpenCodeGoAllowance(monthlyLimitUSD: 60, estimatedRequestsPerMonth: 8_520)
        )
    ]

    public static func normalized(
        _ limits: [String: OpenCodeGoPlanLimits]
    ) -> [String: OpenCodeGoPlanLimits] {
        limits.reduce(into: [:]) { result, entry in
            result[normalizedModelID(entry.key)] = entry.value
        }
    }

    public static func resolve(
        remoteLimits: [String: OpenCodeGoPlanLimits]?,
        refreshError: String?,
        previousLimits: [String: OpenCodeGoPlanLimits]?,
        previousMetadata: OpenCodeGoLimitsMetadata?,
        now: Date = Date()
    ) -> OpenCodeGoLimitsResolution {
        if let remoteLimits, !remoteLimits.isEmpty {
            return OpenCodeGoLimitsResolution(
                limits: normalized(remoteLimits),
                metadata: OpenCodeGoLimitsMetadata(source: .publicAPI, asOf: now)
            )
        }

        let error = refreshError ?? "La API pública no devolvió límites de OpenCode Go."
        if let previousLimits, !previousLimits.isEmpty {
            return OpenCodeGoLimitsResolution(
                limits: normalized(previousLimits),
                metadata: OpenCodeGoLimitsMetadata(
                    source: previousMetadata?.source ?? .legacyStored,
                    asOf: previousMetadata?.asOf,
                    refreshError: error
                )
            )
        }

        return OpenCodeGoLimitsResolution(
            limits: fallback,
            metadata: OpenCodeGoLimitsMetadata(
                source: .bundledFallback,
                asOf: fallbackAsOf,
                refreshError: error
            )
        )
    }

    public static func allowance(
        for modelID: String,
        planName: String,
        limits: [String: OpenCodeGoPlanLimits]? = nil
    ) -> OpenCodeGoAllowance? {
        let key = normalizedModelID(modelID)
        guard let plans = limits?[key] else { return nil }
        if planName.localizedCaseInsensitiveContains("team") {
            return plans.goTeams
        }
        return planName.localizedCaseInsensitiveContains("plus") ? plans.goPlus : plans.go
    }

    static func normalizedModelID(_ modelID: String) -> String {
        let suffix = modelID.split(separator: "/").last.map(String.init) ?? modelID
        let normalized = suffix.lowercased().replacingOccurrences(of: "@", with: "-")
        return normalized == "deepseek-flash" ? "deepseek-v4.1-flash" : normalized
    }
}

public struct OpenCodeGoModelsCatalog: Sendable {
    public let modelIDs: [String]
    public let limits: [String: OpenCodeGoPlanLimits]

    public init(modelIDs: [String], limits: [String: OpenCodeGoPlanLimits]) {
        self.modelIDs = modelIDs
        self.limits = limits
    }
}

/// Parses the public models response, using only `go.monthly_usage` for
/// allowances. The endpoint's `cost` fields are list prices; token prices and
/// any campaigns continue to come from their existing sources.
public enum OpenCodeGoModelsParser {
    public static func parse(data: Data) throws -> OpenCodeGoModelsCatalog {
        let response: Response
        do {
            response = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw ProviderError.decoding(
                "No se pudo leer el catálogo público de modelos y límites de OpenCode Go: \(error.localizedDescription)"
            )
        }

        var modelIDs: [String] = []
        var seenIDs: Set<String> = []
        var limits: [String: OpenCodeGoPlanLimits] = [:]

        func allowance(_ monthlyLimitUSD: Double?) -> OpenCodeGoAllowance {
            OpenCodeGoAllowance(
                monthlyLimitUSD: monthlyLimitUSD,
                estimatedRequestsPerMonth: nil
            )
        }

        for model in response.data {
            let modelID = model.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !modelID.isEmpty, seenIDs.insert(modelID).inserted else { continue }

            modelIDs.append(modelID)
            let monthlyUsage = model.go?.monthlyUsage
            limits[OpenCodeGoUsageLimits.normalizedModelID(modelID)] = OpenCodeGoPlanLimits(
                go: allowance(monthlyUsage?.go),
                goPlus: allowance(monthlyUsage?.goPlus),
                goTeams: monthlyUsage?.goTeams.map(allowance)
            )
        }

        guard !modelIDs.isEmpty else {
            throw ProviderError.decoding("El catálogo público de OpenCode Go está vacío.")
        }
        guard limits.values.contains(where: { planLimits in
            planLimits.go.monthlyLimitUSD != nil
                || planLimits.goPlus.monthlyLimitUSD != nil
                || planLimits.goTeams?.monthlyLimitUSD != nil
        }) else {
            throw ProviderError.decoding("No se encontraron límites mensuales en la respuesta de OpenCode Go.")
        }

        return OpenCodeGoModelsCatalog(modelIDs: modelIDs, limits: limits)
    }

    private struct Response: Decodable {
        let data: [Model]
    }

    private struct Model: Decodable {
        let id: String
        let go: Go?
    }

    private struct Go: Decodable {
        let monthlyUsage: MonthlyUsage?

        enum CodingKeys: String, CodingKey {
            case monthlyUsage = "monthly_usage"
        }
    }

    private struct MonthlyUsage: Decodable {
        let go: Double?
        let goPlus: Double?
        let goTeams: Double?

        enum CodingKeys: String, CodingKey {
            case go
            case goPlus = "go-plus"
            case goTeams = "go-teams"
        }
    }
}
