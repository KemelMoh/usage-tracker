import Foundation

// MARK: - HTTP

public final class HTTPClient {
    public static let shared = HTTPClient()

    static var allowedHosts: Set<String> {
        var hosts: Set<String> = [
            "opencode.ai",
            "api.github.com",
            "github.com",
            "objects.githubusercontent.com",
            "release-assets.githubusercontent.com",
            "api.anthropic.com",
            "models.dev"
        ]
        if let host = EndpointConfiguration.liteLLMProxyBaseURL?.host { hosts.insert(host) }
        return hosts
    }

    private let session: URLSession

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpMaximumConnectionsPerHost = 2
        session = URLSession(
            configuration: configuration,
            delegate: RedirectGuard(),
            delegateQueue: nil
        )
    }

    public func get(url: URL, headers: [String: String]) async throws -> (Data, HTTPURLResponse) {
        let (data, http) = try await perform(url: url, headers: headers)

        guard (200..<300).contains(http.statusCode) else {
            let snippet = Self.sanitize(String(data: data, encoding: .utf8) ?? "")
            if http.statusCode == 401 || http.statusCode == 403 {
                throw ProviderError.auth("Credenciales rechazadas (HTTP \(http.statusCode)). Reautentica el proveedor.")
            }
            throw ProviderError.http(http.statusCode, snippet)
        }

        return (data, http)
    }

    /// Ejecuta la petición y devuelve la respuesta tal cual, sin comprobar el
    /// código de estado.
    ///
    /// Lo usan los proveedores en los que un error HTTP es parte del contrato:
    /// el proxy de LiteLLM responde 422 cuando se excede el presupuesto e
    /// incluye en el cuerpo los números que hay que mostrar.
    public func perform(url: URL, headers: [String: String]) async throws -> (Data, HTTPURLResponse) {
        guard let host = url.host, Self.allowedHosts.contains(host) else {
            throw ProviderError.network("Host no permitido: \(url.host ?? "desconocido").")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ProviderError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.network("Respuesta no HTTP.")
        }

        return (data, http)
    }

    private static func sanitize(_ text: String) -> String {
        var result = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let patterns = [
            "sk-[A-Za-z0-9_-]{8,}",
            "gho_[A-Za-z0-9_]{8,}",
            "github_pat_[A-Za-z0-9_]{8,}",
            "Bearer [A-Za-z0-9._-]{8,}"
        ]
        for pattern in patterns {
            result = result.replacingOccurrences(
                of: pattern,
                with: "[redacted]",
                options: .regularExpression
            )
        }
        return String(result.prefix(200))
    }
}

private final class RedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let host = request.url?.host,
              HTTPClient.allowedHosts.contains(host) else {
            completionHandler(nil)
            return
        }

        // La clave de LiteLLM solo puede seguir redirecciones dentro del
        // propio proxy. No debe enviarse a otro host permitido por el cliente
        // (p. ej. GitHub o Anthropic).
        if let proxyHost = EndpointConfiguration.liteLLMProxyBaseURL?.host,
           task.originalRequest?.url?.host == proxyHost,
           host != proxyHost {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

// MARK: - OpenCode Go

public struct OpenCodeGoClient: Sendable {
    public init() {}

    public func fetch(apiKey: String?, planName: String) async -> ProviderSnapshot {
        guard let apiKey, !apiKey.isEmpty else {
            return .failure(
                provider: .opencodeGo,
                planName: planName,
                error: ProviderError.missingCredential(
                    "No se encontró la API key de OpenCode Go. Conecta OpenCode Go en OpenCode o pega una key en Ajustes."
                )
            )
        }

        do {
            guard let url = URL(string: "https://opencode.ai/zen/go/v1/usage") else {
                throw ProviderError.network("URL no válida.")
            }
            let (data, _) = try await HTTPClient.shared.get(url: url, headers: [
                "Authorization": "Bearer \(apiKey)",
                "Accept": "application/json",
                "User-Agent": "UsageTracker/0.1"
            ])

            let response = try JSONDecoder().decode(OpenCodeUsageResponse.self, from: data)
            let windows = [
                quota(id: "rolling5h", label: "5 horas", window: response.usage.rolling, duration: 5 * 3_600),
                quota(id: "weekly", label: "Semanal", window: response.usage.weekly, duration: 7 * 86_400),
                quota(id: "monthly", label: "Mensual", window: response.usage.monthly, duration: 30 * 86_400)
            ]

            return ProviderSnapshot(
                provider: .opencodeGo,
                planName: planName,
                status: .ok,
                windows: windows
            )
        } catch let error as ProviderError {
            if case .auth = error {
                return .failure(
                    provider: .opencodeGo,
                    planName: planName,
                    error: ProviderError.auth("La API key de OpenCode Go no es válida o ha caducado.")
                )
            }
            return .failure(provider: .opencodeGo, planName: planName, error: error)
        } catch {
            return .failure(provider: .opencodeGo, planName: planName, error: error)
        }
    }

    private func quota(
        id: String,
        label: String,
        window: OpenCodeUsageResponse.Window,
        duration: TimeInterval
    ) -> QuotaWindow {
        QuotaWindow(
            id: id,
            label: label,
            usedPercent: window.percent ?? 0,
            resetsAt: DateUtils.parseISO(window.resetsAt),
            windowDuration: duration
        )
    }
}

private struct OpenCodeUsageResponse: Decodable {
    let usage: Usage

    struct Usage: Decodable {
        let rolling: Window
        let weekly: Window
        let monthly: Window
    }

    struct Window: Decodable {
        let status: String?
        let percent: Double?
        let resetsAt: String?
    }
}

/// El listado público de OpenCode Go no requiere autenticación. La misma
/// respuesta contiene IDs y límites mensuales, así que se reutiliza para ambas
/// cosas en vez de hacer una segunda petición.
public struct OpenCodeModelsClient: Sendable {
    public init() {}

    public func fetchCatalog() async throws -> OpenCodeGoModelsCatalog {
        guard let url = URL(string: "https://opencode.ai/inference/go/v1/models") else {
            throw ProviderError.network("URL no válida.")
        }
        let (data, _) = try await HTTPClient.shared.get(url: url, headers: [
            "Accept": "application/json",
            "User-Agent": "UsageTracker/0.2"
        ])
        return try OpenCodeGoModelsParser.parse(data: data)
    }

    public func fetchIDs() async throws -> [String] {
        let catalog = try await fetchCatalog()
        return catalog.modelIDs
    }
}

// MARK: - GitHub Copilot

public struct CopilotClient: Sendable {
    public init() {}

    /// Duración del ciclo mensual que termina en `resetDate`.
    ///
    /// Se usa el calendario gregoriano en la zona local en que se interpreta
    /// `quota_reset_date`, para respetar tanto la longitud del mes como los
    /// cambios de horario.
    public static func monthlyWindowDuration(
        endingAt resetDate: Date,
        timeZone: TimeZone = .current
    ) -> TimeInterval? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let previousResetDate = calendar.date(byAdding: .month, value: -1, to: resetDate) else {
            return nil
        }

        let duration = resetDate.timeIntervalSince(previousResetDate)
        return duration > 0 ? duration : nil
    }

    public func fetch(token: String?, fallbackPlan: String = "Business") async -> ProviderSnapshot {
        guard let token, !token.isEmpty else {
            return .failure(
                provider: .copilot,
                planName: fallbackPlan,
                error: ProviderError.missingCredential(
                    "No se encontró un token de GitHub. Ejecuta `gh auth login` o pega un token en Ajustes."
                )
            )
        }

        do {
            guard let url = URL(string: "https://api.github.com/copilot_internal/user") else {
                throw ProviderError.network("URL no válida.")
            }
            let (data, _) = try await HTTPClient.shared.get(url: url, headers: [
                "Authorization": "Bearer \(token)",
                "Accept": "application/json",
                "User-Agent": "UsageTracker/0.1"
            ])

            let response = try JSONDecoder().decode(CopilotUserResponse.self, from: data)
            let planName = CopilotPlanCatalog.normalizedName(response.copilot_plan)
            let resetDate = DateUtils.parseDay(response.quota_reset_date)
            let windowDuration = resetDate.flatMap {
                Self.monthlyWindowDuration(endingAt: $0)
            }

            guard let quota = response.quota_snapshots?["premium_interactions"] else {
                throw ProviderError.decoding("No se encontró el cupo de AI credits.")
            }

            let window: QuotaWindow
            if quota.unlimited == true {
                window = QuotaWindow(
                    id: "credits",
                    label: "AI credits",
                    usedPercent: 0,
                    resetsAt: resetDate,
                    windowDuration: windowDuration,
                    detail: "Ilimitado",
                    isUnlimited: true,
                    usedValue: 0,
                    limitValue: 0
                )
            } else {
                let entitlement = quota.entitlement ?? 0
                // `credits_used` es el contador real de credits consumidos en
                // el ciclo. Antes se deducía de entitlement - remaining, que
                // redondea a enteros y pierde decimales.
                let used = quota.credits_used
                    ?? max(0, entitlement - (quota.quota_remaining ?? quota.remaining ?? 0))
                let percentUsed: Double
                if let percentRemaining = quota.percent_remaining {
                    percentUsed = max(0, 100 - percentRemaining)
                } else if entitlement > 0 {
                    percentUsed = used / entitlement * 100
                } else {
                    percentUsed = 0
                }

                let spentUSD = used * PricingCatalog.copilotCreditUSD
                window = QuotaWindow(
                    id: "credits",
                    label: "AI credits",
                    usedPercent: percentUsed,
                    resetsAt: resetDate,
                    windowDuration: windowDuration,
                    detail: "\(NumberFormat.decimal(used))/\(NumberFormat.decimal(entitlement))"
                        + " · \(NumberFormat.usd(spentUSD))",
                    usedValue: used,
                    limitValue: entitlement
                )
            }

            return ProviderSnapshot(
                provider: .copilot,
                planName: planName,
                status: .ok,
                windows: [window],
                accountLabel: response.login
            )
        } catch let error as ProviderError {
            if case .auth = error {
                return .failure(
                    provider: .copilot,
                    planName: fallbackPlan,
                    error: ProviderError.auth("El token de GitHub no tiene acceso a Copilot o ha caducado. Ejecuta `gh auth login`.")
                )
            }
            return .failure(provider: .copilot, planName: fallbackPlan, error: error)
        } catch {
            return .failure(provider: .copilot, planName: fallbackPlan, error: error)
        }
    }
}

public struct CopilotUserResponse: Decodable {
    public let copilot_plan: String?
    public let quota_reset_date: String?
    public let login: String?
    public let quota_snapshots: [String: Quota]?
    /// A partir de junio de 2026 la facturacion es por AI credits, no por
    /// premium requests.
    public let token_based_billing: Bool?

    public struct Quota: Decodable {
        public let entitlement: Double?
        public let remaining: Double?
        /// Restante con decimales. `remaining` viene redondeado.
        public let quota_remaining: Double?
        public let percent_remaining: Double?
        public let unlimited: Bool?
        public let quota_id: String?
        /// Credits consumidos en el ciclo actual.
        public let credits_used: Double?
    }
}

// MARK: - Claude

public struct ClaudeClient: Sendable {
    public init() {}

    public func fetch(credentials: ClaudeCredentials?, fallbackPlan: String) async -> ProviderSnapshot {
        guard let credentials else {
            return .failure(
                provider: .claude,
                planName: fallbackPlan,
                error: ProviderError.missingCredential(
                    "No se encontró la sesión de Claude Code. Inicia sesión con `claude` o pega un token en Ajustes."
                )
            )
        }

        if credentials.isExpired {
            return .failure(
                provider: .claude,
                planName: credentials.inferredPlan ?? fallbackPlan,
                error: ProviderError.auth(
                    "La sesión de Claude caducó. Abre Claude Code para renovarla."
                )
            )
        }

        do {
            guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else {
                throw ProviderError.network("URL no válida.")
            }
            let (data, _) = try await HTTPClient.shared.get(url: url, headers: [
                "Authorization": "Bearer \(credentials.accessToken)",
                "anthropic-beta": "oauth-2025-04-20",
                "anthropic-version": "2023-06-01",
                "Accept": "application/json",
                "User-Agent": "UsageTracker/0.1"
            ])

            let response = try JSONDecoder().decode(ClaudeUsageResponse.self, from: data)
            var windows: [QuotaWindow] = []

            if let fiveHour = response.five_hour {
                windows.append(fiveHour.quota(id: "five_hour", label: "5 horas", duration: 5 * 3_600))
            }
            if let sevenDay = response.seven_day {
                windows.append(sevenDay.quota(id: "seven_day", label: "7 días", duration: 7 * 86_400))
            }
            if let opus = response.seven_day_opus {
                windows.append(opus.quota(id: "seven_day_opus", label: "7 días · Opus", duration: 7 * 86_400))
            }
            if let sonnet = response.seven_day_sonnet {
                windows.append(sonnet.quota(id: "seven_day_sonnet", label: "7 días · Sonnet", duration: 7 * 86_400))
            }

            if let extra = response.extra_usage, extra.is_enabled == true, let utilization = extra.utilization {
                let detail: String?
                if let used = extra.used_credits, let limit = extra.monthly_limit {
                    detail = "\(NumberFormat.money(used, currency: .usd, eurRate: 1)) de \(NumberFormat.money(limit, currency: .usd, eurRate: 1))"
                } else {
                    detail = nil
                }
                windows.append(QuotaWindow(
                    id: "extra_usage",
                    label: "Créditos extra",
                    usedPercent: utilization,
                    windowDuration: 30 * 86_400,
                    detail: detail
                ))
            }

            guard !windows.isEmpty else {
                throw ProviderError.decoding("La respuesta no contiene ventanas de uso.")
            }

            return ProviderSnapshot(
                provider: .claude,
                planName: credentials.inferredPlan ?? fallbackPlan,
                status: .ok,
                windows: windows,
                accountLabel: credentials.subscriptionType
            )
        } catch let error as ProviderError {
            if case .auth = error {
                return .failure(
                    provider: .claude,
                    planName: credentials.inferredPlan ?? fallbackPlan,
                    error: ProviderError.auth(
                        "La sesión de Claude caducó o no es válida. Abre Claude Code para renovarla."
                    )
                )
            }
            return .failure(
                provider: .claude,
                planName: credentials.inferredPlan ?? fallbackPlan,
                error: error
            )
        } catch {
            return .failure(
                provider: .claude,
                planName: credentials.inferredPlan ?? fallbackPlan,
                error: error
            )
        }
    }
}

private struct ClaudeUsageResponse: Decodable {
    let five_hour: Window?
    let seven_day: Window?
    let seven_day_opus: Window?
    let seven_day_sonnet: Window?
    let extra_usage: Extra?

    struct Window: Decodable {
        let utilization: Double?
        let resets_at: String?

        func quota(id: String, label: String, duration: TimeInterval) -> QuotaWindow {
            QuotaWindow(
                id: id,
                label: label,
                usedPercent: utilization ?? 0,
                resetsAt: DateUtils.parseISO(resets_at),
                windowDuration: duration
            )
        }
    }

    struct Extra: Decodable {
        let is_enabled: Bool?
        let monthly_limit: Double?
        let used_credits: Double?
        let utilization: Double?
    }
}
