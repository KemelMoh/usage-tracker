import Foundation

/// OpenCode's published monthly allowance and typical request estimate for a
/// model under one Go plan. The request count is illustrative, not a hard cap.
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

    public init(go: OpenCodeGoAllowance, goPlus: OpenCodeGoAllowance) {
        self.go = go
        self.goPlus = goPlus
    }
}

/// Plan limits refreshed from OpenCode's public Console source, with a bundled
/// fallback for offline use or upstream source changes. The fallback mirrors
/// https://opencode.ai/v2/docs/console/go/ (verified 2026-11-04).
public enum OpenCodeGoUsageLimits {
    private typealias Plans = OpenCodeGoPlanLimits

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

    public static func merged(
        with remote: [String: OpenCodeGoPlanLimits]?
    ) -> [String: OpenCodeGoPlanLimits] {
        var limits = fallback
        for (modelID, planLimits) in remote ?? [:] {
            limits[normalizedModelID(modelID)] = planLimits
        }
        return limits
    }

    public static func allowance(
        for modelID: String,
        planName: String,
        limits: [String: OpenCodeGoPlanLimits]? = nil
    ) -> OpenCodeGoAllowance? {
        let key = normalizedModelID(modelID)
        guard let plans = merged(with: limits)[key] else { return nil }
        return planName.localizedCaseInsensitiveContains("plus") ? plans.goPlus : plans.go
    }

    static func normalizedModelID(_ modelID: String) -> String {
        let suffix = modelID.split(separator: "/").last.map(String.init) ?? modelID
        let normalized = suffix.lowercased().replacingOccurrences(of: "@", with: "-")
        return normalized == "deepseek-flash" ? "deepseek-v4.1-flash" : normalized
    }
}

public enum OpenCodeGoLimitsClient {
    private static let endpoint = URL(
        string: "https://api.github.com/repos/anomalyco/opencode/contents/packages/console/app/src/component/go-models.ts?ref=dev"
    )!

    public static func fetch() async throws -> [String: OpenCodeGoPlanLimits] {
        let (data, _) = try await HTTPClient.shared.get(url: endpoint, headers: [
            "Accept": "application/vnd.github+json",
            "User-Agent": "UsageTracker/0.1"
        ])
        let response = try JSONDecoder().decode(GitHubContentsResponse.self, from: data)
        guard response.encoding == "base64",
              let sourceData = Data(
                base64Encoded: response.content,
                options: .ignoreUnknownCharacters
              ),
              let source = String(data: sourceData, encoding: .utf8) else {
            throw ProviderError.decoding("No se pudo leer la tabla pública de límites de OpenCode Go.")
        }

        let limits = try OpenCodeGoLimitsParser.parse(source: source)
        guard limits.count >= 20 else {
            throw ProviderError.decoding("La tabla remota de límites de OpenCode Go está incompleta.")
        }
        return limits
    }
}

public enum OpenCodeGoLimitsParser {
    private struct RawAllowance {
        let requestsPerFiveHours: Int?
        let monthlyLimitUSD: Double?
        let isUnlimited: Bool

        var allowance: OpenCodeGoAllowance {
            OpenCodeGoAllowance(
                monthlyLimitUSD: monthlyLimitUSD,
                estimatedRequestsPerMonth: requestsPerFiveHours.map { $0 * 5 },
                isUnlimited: isUnlimited
            )
        }
    }

    public static func parse(source: String) throws -> [String: OpenCodeGoPlanLimits] {
        guard let goArray = section(
            in: source,
            after: "export const goModels: GoModel[] = [",
            before: "].sort"
        ),
        let plusLimits = section(
            in: source,
            after: "const plusLimits: Record<string, [number, number]> = {",
            before: "}"
        ) else {
            throw ProviderError.decoding("Formato de límites de OpenCode Go no reconocido.")
        }

        var goByModelID: [String: RawAllowance] = [:]
        for object in captures(#"\{([^{}]*)\}"#, in: goArray) {
            guard let id = capture(#"\bid:\s*"([^"]+)""#, in: object),
                  let requests = capture(#"\brequests:\s*(Infinity|\d+)"#, in: object),
                  let allowance = capture(#"\ballowance:\s*(Infinity|\d+)"#, in: object) else {
                continue
            }
            goByModelID[OpenCodeGoUsageLimits.normalizedModelID(id)] = rawAllowance(
                requests: requests,
                allowance: allowance
            )
        }

        var plusByModelID: [String: RawAllowance] = [:]
        let plusPattern = #"(?m)^\s*"?([A-Za-z0-9._-]+)"?\s*:\s*\[\s*(Infinity|\d+)\s*,\s*(Infinity|\d+)\s*\]"#
        for match in captureGroups(plusPattern, in: plusLimits) {
            guard match.count == 4 else { continue }
            plusByModelID[OpenCodeGoUsageLimits.normalizedModelID(match[1])] = rawAllowance(
                requests: match[2],
                allowance: match[3]
            )
        }

        var limits: [String: OpenCodeGoPlanLimits] = [:]
        for (modelID, go) in goByModelID {
            guard let plus = plusByModelID[modelID] else { continue }
            limits[modelID] = OpenCodeGoPlanLimits(
                go: go.allowance,
                goPlus: plus.allowance
            )
        }

        guard !limits.isEmpty else {
            throw ProviderError.decoding("La tabla de límites de OpenCode Go está vacía.")
        }
        return limits
    }

    private static func rawAllowance(requests: String, allowance: String) -> RawAllowance {
        let isUnlimited = requests == "Infinity" || allowance == "Infinity"
        return RawAllowance(
            requestsPerFiveHours: isUnlimited ? nil : Int(requests),
            monthlyLimitUSD: isUnlimited ? nil : Double(allowance),
            isUnlimited: isUnlimited
        )
    }

    private static func section(in source: String, after start: String, before end: String) -> String? {
        guard let startRange = source.range(of: start),
              let endRange = source.range(of: end, range: startRange.upperBound..<source.endIndex) else {
            return nil
        }
        return String(source[startRange.upperBound..<endRange.lowerBound])
    }

    private static func capture(_ pattern: String, in source: String) -> String? {
        captureGroups(pattern, in: source).first?.dropFirst().first
    }

    private static func captures(_ pattern: String, in source: String) -> [String] {
        captureGroups(pattern, in: source).compactMap { $0.dropFirst().first }
    }

    private static func captureGroups(_ pattern: String, in source: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
        return regex.matches(in: source, range: fullRange).map { match in
            (0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                guard range.location != NSNotFound,
                      let swiftRange = Range(range, in: source) else {
                    return ""
                }
                return String(source[swiftRange])
            }
        }
    }
}

private struct GitHubContentsResponse: Decodable {
    let content: String
    let encoding: String
}
