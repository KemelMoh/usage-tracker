import Foundation
import Darwin
import UsageTrackerCore

// Comprobaciones del núcleo sin dependencias externas.
// Uso: swift run UsageTrackerSelfTest

var totalChecks = 0
var failures = 0

func check(_ condition: Bool, _ message: String, line: UInt = #line) {
    totalChecks += 1
    if !condition {
        failures += 1
        print("✗ \(message) (línea \(line))")
    }
}

func checkEqual<T: Equatable>(_ lhs: T, _ rhs: T, _ message: String, line: UInt = #line) {
    totalChecks += 1
    if lhs != rhs {
        failures += 1
        print("✗ \(message): «\(lhs)» != «\(rhs)» (línea \(line))")
    }
}

func checkClose(_ lhs: Double, _ rhs: Double, _ message: String, tolerance: Double = 0.0001, line: UInt = #line) {
    totalChecks += 1
    if abs(lhs - rhs) > tolerance {
        failures += 1
        print("✗ \(message): \(lhs) != \(rhs) (línea \(line))")
    }
}

func section(_ name: String) {
    print("• \(name)")
}

// MARK: - Modelos

section("Modelos y formato")

let tokens = TokenBreakdown(input: 1, output: 2, cacheRead: 3, cacheWrite: 4, unknown: 5)
checkEqual(tokens.total, 15, "suma de tokens")
checkEqual((tokens + tokens).total, 30, "suma de desgloses")

checkEqual(QuotaWindow(id: "w", label: "W", usedPercent: 130).clampedPercent, 100, "porcentaje limitado a 100")
checkEqual(QuotaWindow(id: "w", label: "W", usedPercent: 130).remainingPercent, 0, "restante nunca negativo")
checkEqual(QuotaWindow(id: "w", label: "W", usedPercent: -5).clampedPercent, 0, "porcentaje limitado a 0")
checkEqual(QuotaWindow(id: "w", label: "W", usedPercent: 25).remainingPercent, 75, "porcentaje restante")

let defaultSettings = AppSettings.default
checkEqual(defaultSettings.refreshMinutes, 5, "el refresco mínimo son 5 minutos")
checkEqual(AppSettings.refreshMinuteOptions, [5, 15, 30, 60], "opciones de refresco sin intervalo de 1 minuto")
checkEqual(AppSettings(refreshMinutes: 1).refreshMinutes, 5, "un intervalo menor se ajusta al mínimo")
checkEqual(defaultSettings.menuBarMode, .compact, "la barra muestra iconos por proveedor por defecto")
check(defaultSettings.launchAtLogin, "el arranque al iniciar sesión está activado por defecto")
check(defaultSettings.showEstimates, "el valor de uso estimado está activado por defecto")
checkEqual(defaultSettings.appearance, .system, "la apariencia por defecto sigue al sistema")
checkEqual(defaultSettings.subscriptions.count, ProviderID.allCases.count, "suscripción por proveedor")
checkClose(defaultSettings.totalMonthlyUSD, 49, "coste mensual por defecto")
checkEqual(defaultSettings.activeSubscriptions.count, 4, "suscripciones activas por defecto")
checkClose(Currency.usdToEURRate, 0.92, "tipo de cambio interno fijo")

let customSettings = AppSettings(subscriptions: [
    Subscription(id: .claude, planName: "Pro", monthlyPriceUSD: 20, isActive: false),
    Subscription(id: .copilot, planName: "Business", monthlyPriceUSD: 19, isActive: true)
])
checkClose(customSettings.totalMonthlyUSD, 19, "solo cuenta suscripciones activas")
checkEqual(customSettings.activeSubscriptions.count, 1, "filtro de activas")
checkEqual(defaultSettings.activeProviderIDs.count, 4, "todos los proveedores activos por defecto")
check(!customSettings.activeProviderIDs.contains(.claude), "un proveedor desactivado no está activo")
check(customSettings.activeProviderIDs.contains(.copilot), "un proveedor activo sigue presente")
checkEqual(CredentialStatus.disabled.label, "Desactivada", "etiqueta de credencial desactivada")
checkEqual(customSettings.subscription(for: .claude)?.planName, "Pro", "búsqueda de suscripción")
checkEqual(ProviderID.claude.displayName, "Anthropic", "nombre visible del proveedor Anthropic")
checkEqual(ProviderID.claude.shortName, "AN", "abreviatura visible de Anthropic")

do {
    let legacySettings = try JSONDecoder().decode(
        AppSettings.self,
        from: Data("{\"refreshMinutes\":1}".utf8)
    )
    checkEqual(legacySettings.refreshMinutes, 5, "ajusta el antiguo refresco de 1 minuto")
    checkEqual(legacySettings.menuBarMode, .compact, "un ajuste antiguo sin modo de barra usa iconos por proveedor")
    check(legacySettings.launchAtLogin, "un ajuste antiguo sin preferencia de arranque la activa")
    check(legacySettings.showEstimates, "un ajuste antiguo sin preferencia de estimación la activa")
    checkEqual(legacySettings.appearance, .system, "un ajuste antiguo conserva la apariencia del sistema")
    checkEqual(legacySettings.subscriptions.count, ProviderID.allCases.count, "ajustes antiguos reciben suscripciones por defecto")
} catch {
    check(false, "decodificación de ajustes antiguos: \(error)")
}

let expired = ClaudeCredentials(accessToken: "token", expiresAt: Date().addingTimeInterval(-3_600))
check(expired.isExpired, "token caducado detectado")
let valid = ClaudeCredentials(accessToken: "token", expiresAt: Date().addingTimeInterval(3_600))
check(!valid.isExpired, "token vigente detectado")
checkEqual(ClaudeCredentials(accessToken: "t", rateLimitTier: "max_20x").inferredPlan, "Max 20x", "plan Max 20x")
checkEqual(ClaudeCredentials(accessToken: "t", rateLimitTier: "max_5x").inferredPlan, "Max 5x", "plan Max 5x")
checkEqual(ClaudeCredentials(accessToken: "t", subscriptionType: "pro").inferredPlan, "Pro", "plan Pro")
checkEqual(ClaudeCredentials(accessToken: "t", subscriptionType: "enterprise").inferredPlan, "Enterprise", "plan Enterprise")
checkEqual(ClaudeCredentials(accessToken: "t", subscriptionType: "team").inferredPlan, "Team", "plan Team")
checkEqual(ClaudeCredentials(accessToken: "t", rateLimitTier: "default_claude_zero").inferredPlan, "Enterprise", "tier zero = Enterprise")
checkEqual(ClaudeCredentials(accessToken: "t").inferredPlan, nil, "plan desconocido")

checkEqual(ProviderID.claude.planOption(named: "Enterprise")?.priceUSD, 0, "Enterprise sin coste directo")
checkEqual(ProviderID.claude.planOption(named: "Enterprise")?.kind, .included, "Enterprise incluido")
checkEqual(ProviderID.copilot.planOption(named: "Business")?.priceUSD, 19, "precio Copilot Business")
checkEqual(ProviderID.copilot.planOption(named: "Business")?.kind, .perSeat, "Business por asiento")
check(ProviderID.copilot.supportsPlanDetection, "Copilot detecta el plan")
check(ProviderID.claude.supportsPlanDetection, "Claude detecta el plan")
check(!ProviderID.opencodeGo.supportsPlanDetection, "OpenCode no detecta el plan")
checkEqual(CopilotPlanCatalog.normalizedName("individual_pro"), "Pro", "normaliza Copilot Pro")
checkEqual(CopilotPlanCatalog.normalizedName("individual_pro_plus"), "Pro+", "normaliza Copilot Pro+")
checkEqual(CopilotPlanCatalog.normalizedName("business"), "Business", "normaliza Copilot Business")
checkEqual(CopilotPlanCatalog.normalizedName(nil), "Copilot", "normaliza Copilot desconocido")
checkEqual(Subscription.default(for: .claude).priceSource, .auto, "las suscripciones nuevas son automáticas")

let legacySubscriptionJSON = """
{"id":"claude","planName":"Pro","monthlyPriceUSD":20,"autoRenewal":true,"isActive":true}
""".data(using: .utf8)!
do {
    let decoded = try JSONDecoder().decode(Subscription.self, from: legacySubscriptionJSON)
    checkEqual(decoded.priceSource, .manual, "suscripción antigua decodificada como manual")
    checkEqual(decoded.planName, "Pro", "plan antiguo conservado")
} catch {
    check(false, "decodificación de suscripción antigua: \(error)")
}

let autoSubscription = Subscription(
    id: .claude,
    planName: "Enterprise",
    monthlyPriceUSD: 0,
    priceSource: .auto
)
do {
    let data = try JSONEncoder().encode(autoSubscription)
    let decoded = try JSONDecoder().decode(Subscription.self, from: data)
    checkEqual(decoded.priceSource, .auto, "origen del precio persistido")
} catch {
    check(false, "ida y vuelta de suscripción: \(error)")
}

if let day = DateUtils.parseDay("2026-10-27") {
    checkEqual(DateUtils.dayKey(day), "2026-10-27", "ida y vuelta de fecha")
} else {
    check(false, "parseDay debería aceptar 2026-10-27")
}

// La vía rápida de parseo debe coincidir exactamente con `DateFormatter`.
let referenceFormatter = DateFormatter()
referenceFormatter.locale = Locale(identifier: "en_US_POSIX")
referenceFormatter.timeZone = TimeZone.current
referenceFormatter.dateFormat = "yyyy-MM-dd"
for sample in ["1970-01-01", "1999-12-31", "2024-02-29", "2026-06-15", "2038-01-19"] {
    let expected = referenceFormatter.date(from: sample)
    let actual = DateUtils.fastParseDay(sample)
    if let expected, let actual {
        checkEqual(actual.timeIntervalSince1970, expected.timeIntervalSince1970,
                   "parseo rápido coincide con DateFormatter para \(sample)")
    } else {
        check(false, "parseo rápido debería aceptar \(sample)")
    }
}
check(DateUtils.fastParseDay("no-es-fecha") == nil, "el parseo rápido rechaza formatos inválidos")
check(DateUtils.fastParseDay("2026-13-01") == nil, "el parseo rápido rechaza meses inválidos")
check(DateUtils.fastParseDay("2026-01-32") == nil, "el parseo rápido rechaza días inválidos")

let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
checkEqual(DateUtils.countdown(to: fixedNow.addingTimeInterval(3_661), now: fixedNow), "1h 1m", "cuenta atrás con horas")
checkEqual(DateUtils.countdown(to: fixedNow.addingTimeInterval(90), now: fixedNow), "1m", "cuenta atrás con minutos")
checkEqual(DateUtils.countdown(to: nil, now: fixedNow), "sin fecha", "cuenta atrás sin fecha")

checkEqual(NumberFormat.compact(999), "999", "formato compacto de 999")
checkEqual(NumberFormat.compact(1_500), "1.5K", "formato compacto de 1,5K")
checkEqual(NumberFormat.compact(2_000_000), "2.0M", "formato compacto de 2M")

checkEqual(MenuBarMode.allCases.count, 4, "modos de barra de menús")
checkEqual(MenuBarMode.selectableCases.count, 3, "modos de barra de menús visibles")
check(!MenuBarMode.selectableCases.contains(.monthlyCost), "el coste mensual ya no se ofrece en la barra")
checkEqual(Currency.eur.symbol, "€", "símbolo EUR")
checkEqual(Currency.usd.symbol, "$", "símbolo USD")
checkEqual(ProviderID.opencodeGo.shortName, "OC", "abreviatura OpenCode")
checkEqual(ProviderID.allCases.map(\.rawValue), ["copilot", "claude", "opencode-go", "litellm"], "orden de proveedores")

let legacyLiteLLMIdentifier = ProviderID.legacyLiteLLMIdentifier
let legacyProviderData = Data("\"\(legacyLiteLLMIdentifier)\"".utf8)
if let legacyProvider = try? JSONDecoder().decode(ProviderID.self, from: legacyProviderData) {
    checkEqual(legacyProvider, .liteLLM, "identificador anterior de proveedor migra a LiteLLM")
} else {
    check(false, "decodificación del identificador anterior de LiteLLM")
}
checkEqual(ProviderID.persistedID(legacyLiteLLMIdentifier), .liteLLM, "claves antiguas de snapshots migran a LiteLLM")
let legacyLiteLLMSubscriptionJSON = Data("""
{"id":"\(legacyLiteLLMIdentifier)","planName":"Iron","monthlyPriceUSD":0}
""".utf8)
if let legacySubscription = try? JSONDecoder().decode(Subscription.self, from: legacyLiteLLMSubscriptionJSON) {
    checkEqual(legacySubscription.id, .liteLLM, "suscripción anterior se conserva al migrar a LiteLLM")
} else {
    check(false, "decodificación de suscripción anterior de LiteLLM")
}

// MARK: - Previsión

section("Previsión")

let forecastNow = Date(timeIntervalSince1970: 1_800_000_000)
let monthlyWindow = QuotaWindow(
    id: "monthly",
    label: "Mensual",
    usedPercent: 50,
    resetsAt: forecastNow.addingTimeInterval(5 * 3_600),
    windowDuration: 10 * 3_600
)
if let forecast = ForecastCalculator.forecast(window: monthlyWindow, now: forecastNow) {
    checkClose(forecast.projectedPercent, 100, "proyección al final de la ventana")
    checkClose(forecast.burnPerHour, 10, "consumo por hora")
    checkEqual(forecast.confidence, .high, "confianza alta con la mitad transcurrida")
    check(forecast.willExceed, "la previsión debe marcar exceso")
} else {
    check(false, "se esperaba una previsión para la ventana mensual")
}

func forecastFor(elapsedHours: Double) -> Forecast? {
    let duration = 10 * 3_600.0
    return ForecastCalculator.forecast(
        window: QuotaWindow(
            id: "w",
            label: "Ventana",
            usedPercent: 10,
            resetsAt: forecastNow.addingTimeInterval(duration - elapsedHours * 3_600),
            windowDuration: duration
        ),
        now: forecastNow
    )
}

checkEqual(forecastFor(elapsedHours: 0.5)?.confidence, .low, "confianza baja al inicio")
checkEqual(forecastFor(elapsedHours: 2)?.confidence, .medium, "confianza media")
checkEqual(forecastFor(elapsedHours: 6)?.confidence, .high, "confianza alta")

check(ForecastCalculator.forecast(
    window: QuotaWindow(id: "w", label: "Sin reset", usedPercent: 40),
    now: forecastNow
) == nil, "sin fecha de reinicio no hay previsión")

check(ForecastCalculator.forecast(
    window: QuotaWindow(id: "w", label: "Sin duración", usedPercent: 40, resetsAt: forecastNow.addingTimeInterval(3_600)),
    now: forecastNow
) == nil, "sin duración no hay previsión")

check(ForecastCalculator.forecast(
    window: QuotaWindow(
        id: "w",
        label: "Ilimitada",
        usedPercent: 40,
        resetsAt: forecastNow.addingTimeInterval(3_600),
        windowDuration: 10 * 3_600,
        isUnlimited: true
    ),
    now: forecastNow
) == nil, "una ventana ilimitada no tiene previsión")

check(ForecastCalculator.forecast(
    window: QuotaWindow(
        id: "w",
        label: "Caducada",
        usedPercent: 40,
        resetsAt: forecastNow.addingTimeInterval(-60),
        windowDuration: 10 * 3_600
    ),
    now: forecastNow
) == nil, "una ventana ya reiniciada no tiene previsión")

// MARK: - Alertas

section("Alertas")

func alertSnapshot(percent: Double, resetsAt: Date? = nil) -> ProviderSnapshot {
    ProviderSnapshot(
        provider: .opencodeGo,
        planName: "Go",
        status: .ok,
        windows: [QuotaWindow(id: "monthly", label: "Mensual", usedPercent: percent, resetsAt: resetsAt)]
    )
}

let alertSettings = AppSettings(alertsEnabled: true, alertThresholds: [75, 90, 100])

let firstAlert = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 80)],
    settings: alertSettings,
    existingKeys: [:],
    now: forecastNow
)
checkEqual(firstAlert.newAlerts.count, 1, "una alerta al cruzar el 75%")
checkEqual(firstAlert.newAlerts.first?.severity, .info, "severidad informativa")
checkEqual(firstAlert.keys.count, 1, "clave de deduplicación creada")
check(firstAlert.newAlerts.first?.title.contains("75%") == true, "el título menciona el umbral")

let warningAlert = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 95)],
    settings: alertSettings,
    existingKeys: [:],
    now: forecastNow
)
checkEqual(warningAlert.newAlerts.first?.severity, .warning, "severidad de aviso al 90%")

let criticalAlert = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 100)],
    settings: alertSettings,
    existingKeys: [:],
    now: forecastNow
)
checkEqual(criticalAlert.newAlerts.first?.severity, .critical, "severidad crítica al 100%")

let repeatedAlert = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 82)],
    settings: alertSettings,
    existingKeys: firstAlert.keys,
    now: forecastNow
)
check(repeatedAlert.newAlerts.isEmpty, "no se repite la alerta en la misma ventana")

let escalatedAlert = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 95)],
    settings: alertSettings,
    existingKeys: firstAlert.keys,
    now: forecastNow
)
checkEqual(escalatedAlert.newAlerts.count, 1, "sí avisa al cruzar un umbral nuevo")
checkEqual(escalatedAlert.newAlerts.first?.severity, .warning, "aviso del nuevo umbral")

let firstReset = forecastNow.addingTimeInterval(86_400)
let windowAlert = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 80, resetsAt: firstReset)],
    settings: AppSettings(alertsEnabled: true, alertThresholds: [75]),
    existingKeys: [:],
    now: forecastNow
)
checkEqual(windowAlert.newAlerts.count, 1, "alerta con fecha de reinicio")

let nextWindowAlert = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 80, resetsAt: firstReset.addingTimeInterval(30 * 86_400))],
    settings: AppSettings(alertsEnabled: true, alertThresholds: [75]),
    existingKeys: windowAlert.keys,
    now: forecastNow
)
checkEqual(nextWindowAlert.newAlerts.count, 1, "una ventana nueva vuelve a avisar")

let disabledAlerts = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 99)],
    settings: AppSettings(alertsEnabled: false, alertThresholds: [75]),
    existingKeys: [:],
    now: forecastNow
)
check(disabledAlerts.newAlerts.isEmpty, "las alertas desactivadas no se disparan")

var failedSnapshot = alertSnapshot(percent: 99)
failedSnapshot.status = .error
let failedAlerts = AlertEngine.evaluate(
    snapshots: [.opencodeGo: failedSnapshot],
    settings: AppSettings(alertsEnabled: true, alertThresholds: [75]),
    existingKeys: [:],
    now: forecastNow
)
check(failedAlerts.newAlerts.isEmpty, "un proveedor con error no genera alertas de cuota")

var inactiveProviderSettings = AppSettings(alertsEnabled: true, alertThresholds: [75])
if let index = inactiveProviderSettings.subscriptions.firstIndex(where: { $0.id == .opencodeGo }) {
    inactiveProviderSettings.subscriptions[index].isActive = false
}
let inactiveProviderAlerts = AlertEngine.evaluate(
    snapshots: [.opencodeGo: alertSnapshot(percent: 99)],
    settings: inactiveProviderSettings,
    existingKeys: [:],
    now: forecastNow
)
check(inactiveProviderAlerts.newAlerts.isEmpty, "un proveedor desactivado no genera alertas")

// MARK: - Historial

section("Historial")

let today = DateUtils.startOfDay(Date())
let yesterday = DateUtils.daysAgo(1, from: today)

let merged = HistoryMerger.merge(
    existing: [
        DailyUsage(date: yesterday, provider: .claude, tokens: TokenBreakdown(input: 10)),
        DailyUsage(date: today, provider: .claude, tokens: TokenBreakdown(input: 20))
    ],
    incoming: [
        DailyUsage(date: today, provider: .claude, tokens: TokenBreakdown(input: 99), costUSD: 1.5)
    ]
)
checkEqual(merged.count, 2, "fusión por día")
checkEqual(merged.last?.tokens.input, 99, "el dato entrante reemplaza al anterior")
checkEqual(merged.last?.costUSD, 1.5, "el coste entrante reemplaza al anterior")

let oldMerge = HistoryMerger.merge(
    existing: [
        DailyUsage(date: DateUtils.daysAgo(400), provider: .claude),
        DailyUsage(date: DateUtils.daysAgo(2), provider: .claude)
    ],
    incoming: [],
    keepDays: 180
)
checkEqual(oldMerge.count, 1, "se descartan datos antiguos")

let sortedMerge = HistoryMerger.merge(
    existing: [
        DailyUsage(date: today, provider: .claude),
        DailyUsage(date: DateUtils.daysAgo(2, from: today), provider: .claude)
    ],
    incoming: [DailyUsage(date: DateUtils.daysAgo(1, from: today), provider: .claude)]
)
checkEqual(sortedMerge.map(\.date), sortedMerge.map(\.date).sorted(), "historial ordenado")

// MARK: - Ordenación del catálogo

section("Ordenación del catálogo")

// El orden natural debe coincidir con `localizedStandardCompare` para los
// nombres de modelo, que es lo que se usaba antes.
let sortSamples = [
    "Model 10", "Model 2", "Model 1",
    "GPT-4o", "gpt-4o mini", "Claude Opus",
    "Llama 3.1 70B", "Llama 3.10 70B"
]
let referenceOrder = sortSamples.sorted {
    $0.localizedStandardCompare($1) == .orderedAscending
}
let naturalOrder = sortSamples.sorted {
    ModelCatalogService.naturalLessThan(
        ModelCatalogService.normalizedName($0),
        ModelCatalogService.normalizedName($1)
    )
}
checkEqual(naturalOrder, referenceOrder, "el orden natural coincide con la colación del sistema")

// El catálogo se agrupa por proveedor y mantiene el orden dentro de cada uno.
let mixedCatalog = [
    CatalogModel(modelID: "b-2", name: "Model 2", provider: .claude),
    CatalogModel(modelID: "b-10", name: "Model 10", provider: .claude),
    CatalogModel(modelID: "a-1", name: "Alpha", provider: .copilot),
    CatalogModel(modelID: "c-1", name: "Zeta", provider: .opencodeGo)
]
let sortedCatalog = ModelCatalogService.sorted(mixedCatalog)
checkEqual(
    sortedCatalog.map(\.modelID),
    ["a-1", "b-2", "b-10", "c-1"],
    "el catálogo se ordena por proveedor y por nombre"
)

// MARK: - Precios

section("Precios")

checkEqual(PricingCatalog.price(for: "claude-opus-4-1").pattern, "claude-opus", "familia Opus")
checkEqual(PricingCatalog.price(for: "claude-sonnet-4-5").pattern, "claude-sonnet", "familia Sonnet")
checkEqual(PricingCatalog.price(for: "claude-haiku-4-5").pattern, "claude-haiku", "familia Haiku")
checkEqual(PricingCatalog.price(for: "desconocido").pattern, "default", "precio por defecto")

let sonnetTokens = TokenBreakdown(input: 1_000_000, output: 1_000_000, cacheRead: 1_000_000, cacheWrite: 1_000_000)
checkClose(PricingCatalog.cost(model: "claude-sonnet-4-5", tokens: sonnetTokens), 3.0 + 15.0 + 0.30 + 3.75, "coste Sonnet")
checkClose(PricingCatalog.cost(model: "claude-opus-4-1", tokens: TokenBreakdown(output: 1_000_000)), 25, "coste Opus de salida")
checkClose(PricingCatalog.cost(model: "claude-haiku-4-5", tokens: TokenBreakdown(unknown: 1_000_000)), 1, "tokens desconocidos a precio de entrada")
checkClose(
    PricingCatalog.blendedRate(model: "claude-sonnet-4-5", tokens: .zero),
    PricingCatalog.price(for: "claude-sonnet-4-5").input / 1_000_000,
    "tarifa mixta sin tokens"
)

// MARK: - Catálogo de modelos

section("Catálogo de modelos")

check(
    CatalogModel(
        modelID: "free-model",
        name: "Free",
        provider: .opencodeGo,
        inputPerMillion: 0,
        outputPerMillion: 0
    ).isFree,
    "un modelo a 0 USD es gratuito"
)
check(
    !CatalogModel(
        modelID: "partly-free",
        name: "Partly free",
        provider: .opencodeGo,
        inputPerMillion: 0,
        outputPerMillion: 1
    ).isFree,
    "un modelo con salida de pago no es gratuito"
)
check(
    !CatalogModel(
        modelID: "unknown-price",
        name: "Unknown",
        provider: .opencodeGo
    ).isFree,
    "un modelo sin tarifa publicada no se marca como gratuito"
)
check(
    !CatalogModel(
        modelID: "free-cache-paid",
        name: "Free cache paid",
        provider: .opencodeGo,
        inputPerMillion: 0,
        outputPerMillion: 0,
        cacheReadPerMillion: 0.1
    ).isFree,
    "un modelo con caché de pago no se marca como gratuito"
)

let modelsFixture = """
{
  "anthropic": {
    "name": "Anthropic",
    "models": {
      "claude-opus-5-5": {
        "id": "claude-opus-5-5",
        "name": "Claude Opus 5.5",
        "reasoning": true,
        "tool_call": true,
        "cost": {"input": 4, "output": 20, "cache_read": 0.2, "cache_write": 5},
        "limit": {"context": 1000000, "output": 128000},
        "release_date": "2026-09-22",
        "last_updated": "2026-09-22",
        "status": "active",
        "canonical_model_id": "anthropic/claude-opus-5-5"
      }
    }
  },
  "github-copilot": {
    "name": "GitHub Copilot",
    "models": {
      "gpt-5.4": {
        "id": "gpt-5.4",
        "name": "GPT-5.4",
        "cost": {"input": 2.5, "output": 15},
        "limit": {"context": 1050000, "output": 128000},
        "release_date": "2025-08-07",
        "status": "deprecated",
        "canonical_model_id": "openai/gpt-5.4"
      }
    }
  },
  "opencode-go": {
    "name": "OpenCode Go",
    "models": {
      "deepseek-v4.1-flash": {
        "id": "deepseek-v4.1-flash",
        "name": "DeepSeek V4.1 Flash",
        "cost": {"input": 0.15, "output": 0.6, "cache_read": 0.003},
        "limit": {"context": 1000000, "output": 384000}
      }
    }
  },
  "openai": {
    "name": "OpenAI",
    "models": {
      "gpt-5": {"id": "gpt-5", "name": "GPT-5", "cost": {"input": 1, "output": 2}}
    }
  }
}
"""

do {
    let parsed = try ModelsDevParser.parse(data: modelsFixture.data(using: .utf8)!)
    checkEqual(parsed.count, 3, "solo se leen los proveedores soportados")
    checkEqual(
        parsed.map(\.provider),
        [.copilot, .claude, .opencodeGo],
        "orden de proveedores en el catálogo"
    )

    let opus = parsed.first { $0.modelID == "claude-opus-5-5" }
    checkEqual(opus?.provider, .claude, "proveedor del modelo")
    checkClose(opus?.inputPerMillion ?? 0, 4, "precio de entrada Opus 5.5")
    checkClose(opus?.cacheReadPerMillion ?? 0, 0.2, "precio de caché Opus 5.5")
    checkEqual(opus?.contextWindow, 1_000_000, "contexto Opus 5.5")
    checkEqual(opus?.reasoning, true, "capacidad de razonamiento")
    checkEqual(opus?.hasPublishedPrice, true, "modelo con tarifa publicada")
    checkEqual(opus?.releaseDate, "2026-09-22", "fecha de publicación")
    check(opus?.referenceDate == DateUtils.parseDay("2026-09-22"), "fecha de referencia")
    checkEqual(opus?.canonicalModelID, "anthropic/claude-opus-5-5", "id canónico")
    checkEqual(
        parsed.first(where: { $0.modelID == "gpt-5.4" })?.isDeprecated,
        true,
        "estado deprecated detectado"
    )

    let mergedCatalog = ModelCatalogService.makeCatalog(
        devModels: parsed,
        openCodeLiveIDs: ["deepseek-v4.1-flash", "brand-new-model"]
    )
    let openCodeModels = mergedCatalog.models(for: .opencodeGo)
    checkEqual(openCodeModels.count, 2, "se combina el listado en vivo de OpenCode")
    checkEqual(openCodeModels.first(where: { $0.modelID == "deepseek-v4.1-flash" })?.isLive, true, "modelo en vivo marcado")
    checkEqual(openCodeModels.first(where: { $0.modelID == "brand-new-model" })?.hasPublishedPrice, false, "modelo en vivo sin precio")
    checkEqual(mergedCatalog.models(for: .claude).count, 1, "se conservan los modelos de Claude")

    let nonLiveFree = CatalogModel(
        modelID: "longcat-2.5-preview-free",
        name: "LongCat 2.5 Preview Free",
        provider: .opencodeGo,
        inputPerMillion: 0,
        outputPerMillion: 0,
        cacheReadPerMillion: 0
    )
    let catalogWithFree = ModelCatalogService.makeCatalog(
        devModels: [nonLiveFree],
        openCodeLiveIDs: ["paid-live-model"]
    )
    check(
        catalogWithFree.models.contains { $0.modelID == nonLiveFree.modelID },
        "un modelo gratuito aparece aunque no esté en el listado en vivo"
    )
    checkEqual(
        catalogWithFree.models.first(where: { $0.modelID == nonLiveFree.modelID })?.isLive,
        false,
        "el modelo gratuito no en vivo se marca como no live"
    )

    let liteLLMCostMap = Data("""
    {
      "deployment-sonnet-free": {
        "base_model": "claude-sonnet-5-5",
        "tier": "free",
        "input_cost_per_token": 0.000001,
        "output_cost_per_token": 0.000005,
        "cache_read_input_token_cost": 0.0000001,
        "max_input_tokens": 1000000
      },
      "deployment-sonnet-paid": {
        "base_model": "claude-sonnet-5-5",
        "tier": "paid",
        "input_cost_per_token": 0.000002,
        "output_cost_per_token": 0.00001,
        "max_input_tokens": 1000000
      },
      "deployment-haiku-free": {
        "base_model": "claude-haiku-5-5",
        "tier": "free",
        "input_cost_per_token": 0.0000000001,
        "output_cost_per_token": 0.0000000005
      },
      "deployment-haiku-paid": {
        "base_model": "claude-haiku-5-5",
        "tier": "paid",
        "input_cost_per_token": 0.0000001,
        "output_cost_per_token": 0.0000005
      },
      "deployment-gpt": {
        "base_model": "openai/gpt-5.4",
        "tier": "paid",
        "input_cost_per_token": 0.0000025,
        "output_cost_per_token": 0.000015
      },
      "claude-sonnet-5-5": {
        "input_cost_per_token": 0.000002,
        "output_cost_per_token": 0.00001
      },
      "claude-haiku-5-5": {
        "input_cost_per_token": 0.0000001,
        "output_cost_per_token": 0.0000005
      },
      "gpt-5.4": {
        "input_cost_per_token": 0.0000025,
        "output_cost_per_token": 0.000015
      },
      "ordinary-price-entry": {
        "input_cost_per_token": 0.000003,
        "output_cost_per_token": 0.000015
      }
    }
    """.utf8)

    let liteLLMModels = try LiteLLMModelsClient.parseCostMap(data: liteLLMCostMap)
    checkEqual(liteLLMModels.count, 5, "LiteLLM lista solo sus deployments de modelo")
    checkEqual(liteLLMModels.map(\.provider), Array(repeating: .liteLLM, count: 5), "modelos del proveedor LiteLLM")
    checkEqual(liteLLMModels.first(where: { $0.modelID == "claude-sonnet-5-5" })?.inputPerMillion, 1, "precio free de LiteLLM")
    checkEqual(liteLLMModels.first(where: { $0.modelID == "claude-sonnet-5-5" })?.listInputPerMillion, 2, "precio de lista de Sonnet")
    checkClose(liteLLMModels.first(where: { $0.modelID == "claude-sonnet-5-5" })?.discount ?? 0, 0.5, "descuento de Sonnet")
    checkEqual(liteLLMModels.first(where: { $0.modelID == "claude-sonnet-5-5-vertex" })?.inputPerMillion, 2, "precio paid de LiteLLM")
    let liteLLMFreeHaiku = liteLLMModels.first { $0.modelID == "claude-haiku-5-5" }
    check(liteLLMFreeHaiku?.isFree == true, "la ruta LiteLLM con tarifa casi cero se marca gratis")
    check((liteLLMFreeHaiku?.discount ?? 0) >= 0.995, "la ruta gratis supera el umbral de campaña")
    checkEqual(liteLLMModels.first(where: { $0.modelID == "openai/gpt-5.4" })?.outputPerMillion, 15, "precio de modelo OpenAI en LiteLLM")

    let liteLLMMetadata = Data("""
    {
      "anthropic":{"models":{
        "claude-sonnet-5-5":{"id":"claude-sonnet-5-5","name":"Claude Sonnet 5.5","reasoning":true,"tool_call":true,"limit":{"context":1000000,"output":128000},"release_date":"2026-09-22","last_updated":"2026-09-22","status":"active","canonical_model_id":"anthropic/claude-sonnet-5-5"},
        "claude-haiku-5-5":{"id":"claude-haiku-5-5","name":"Claude Haiku 5.5","reasoning":false,"tool_call":true,"limit":{"context":1000000,"output":128000},"release_date":"2026-09-15","status":"active","canonical_model_id":"anthropic/claude-haiku-5-5"}
      }},
      "openai":{"models":{
        "gpt-5.4":{"id":"gpt-5.4","name":"GPT-5.4","reasoning":true,"tool_call":true,"limit":{"context":1000000,"output":128000},"release_date":"2026-09-20","status":"active","canonical_model_id":"openai/gpt-5.4"}
      }}
    }
    """.utf8)
    let enrichedLiteLLMModels = ModelsDevParser.enrichLiteLLMModels(liteLLMModels, from: liteLLMMetadata)
    checkEqual(enrichedLiteLLMModels.first(where: { $0.modelID == "claude-sonnet-5-5-vertex" })?.name, "Claude Sonnet 5.5 (Vertex)", "nombre legible de la ruta Vertex")
    checkEqual(enrichedLiteLLMModels.first(where: { $0.modelID == "claude-sonnet-5-5" })?.releaseDate, "2026-09-22", "fecha de publicación asociada a LiteLLM")
    checkEqual(enrichedLiteLLMModels.first(where: { $0.modelID == "openai/gpt-5.4" })?.canonicalModelID, "openai/gpt-5.4", "metadatos del proveedor base asociados")
    let liteLLMRecommendations = ModelRecommender.recommendations(
        for: .liteLLM,
        from: enrichedLiteLLMModels,
        now: DateUtils.parseDay("2026-10-30")!
    )
    checkEqual(liteLLMRecommendations.count, 3, "recomendaciones LiteLLM con metadatos de modelos.dev")
    check(
        liteLLMRecommendations.contains { $0.model.modelID == "claude-haiku-5-5" },
        "una ruta gratuita LiteLLM puede entrar en recomendaciones"
    )

    let catalogWithLiteLLM = ModelCatalogService.makeCatalog(
        devModels: parsed,
        openCodeLiveIDs: [],
        liteLLMModels: enrichedLiteLLMModels
    )
    checkEqual(catalogWithLiteLLM.models(for: .liteLLM).count, 5, "los deployments LiteLLM se combinan en la pestaña Modelos")

    let openCodePrices = mergedCatalog.priceTable(for: .opencodeGo)
    let deepSeekPrice = PricingCatalog.price(for: "deepseek-v4.1-flash", catalog: openCodePrices)
    checkClose(deepSeekPrice.input, 0.15, "tarifa dinámica de entrada")
    checkClose(deepSeekPrice.cacheRead, 0.003, "tarifa dinámica de caché")
    checkClose(
        PricingCatalog.cost(
            model: "deepseek-v4.1-flash",
            tokens: TokenBreakdown(input: 1_000_000, output: 1_000_000),
            catalog: openCodePrices
        ),
        0.75,
        "coste con tarifa dinámica"
    )
    checkEqual(
        PricingCatalog.price(for: "brand-new-model", catalog: openCodePrices).pattern,
        "default",
        "modelo sin tarifa usa el respaldo"
    )

    // El resolutor con memoria debe dar el mismo precio que la búsqueda directa.
    let resolver = PricingCatalog.Resolver(catalog: openCodePrices)
    for sample in ["deepseek-v4.1-flash", "brand-new-model", "claude-opus-5-5", "GPT-4o"] {
        let direct = PricingCatalog.price(for: sample, catalog: openCodePrices)
        let cached = resolver.price(for: sample)
        checkClose(cached.input, direct.input, "el resolutor coincide en entrada para \(sample)")
        checkClose(cached.output, direct.output, "el resolutor coincide en salida para \(sample)")
        checkClose(cached.cacheRead, direct.cacheRead, "el resolutor coincide en caché para \(sample)")
        checkClose(cached.cacheWrite, direct.cacheWrite, "el resolutor coincide en escritura para \(sample)")
    }
    checkClose(
        resolver.cost(
            model: "deepseek-v4.1-flash",
            tokens: TokenBreakdown(input: 1_000_000, output: 1_000_000)
        ),
        PricingCatalog.cost(
            model: "deepseek-v4.1-flash",
            tokens: TokenBreakdown(input: 1_000_000, output: 1_000_000),
            catalog: openCodePrices
        ),
        "el coste del resolutor coincide con el cálculo directo"
    )

    let claudePrices = mergedCatalog.priceTable(for: .claude)
    checkClose(
        PricingCatalog.cost(
            model: "claude-opus-5-5",
            tokens: TokenBreakdown(output: 1_000_000),
            catalog: claudePrices
        ),
        20,
        "la tarifa dinámica gana a la de respaldo"
    )
} catch {
    check(false, "parseo del catálogo de modelos: \(error)")
}

// MARK: - Recomendaciones de modelos

section("Recomendaciones de modelos")

let recommendationNow = DateUtils.parseDay("2026-10-28")!

func recommendationModel(
    id: String,
    provider: ProviderID = .opencodeGo,
    input: Double?,
    output: Double?,
    context: Int?,
    releaseDate: String?,
    status: String? = nil,
    canonical: String? = nil
) -> CatalogModel {
    CatalogModel(
        modelID: id,
        name: id,
        provider: provider,
        inputPerMillion: input,
        outputPerMillion: output,
        contextWindow: context,
        releaseDate: releaseDate,
        status: status,
        canonicalModelID: canonical
    )
}

// Los precios de estos fixtures están en el rango real del catálogo de
// OpenCode Go, cuyos topes por banda son más bajos que los de Claude y
// Copilot.
let recommendationModels = [
    recommendationModel(
        id: "ultra",
        input: 2,
        output: 10,
        context: 1_000_000,
        releaseDate: "2026-10-20",
        canonical: "vendor/ultra"
    ),
    recommendationModel(
        id: "medium",
        input: 1,
        output: 5,
        context: 200_000,
        releaseDate: "2026-09-20",
        canonical: "vendor/medium"
    ),
    recommendationModel(
        id: "light",
        input: 0.15,
        output: 0.6,
        context: 32_000,
        releaseDate: "2026-08-20",
        canonical: "vendor/light"
    ),
    recommendationModel(
        id: "old",
        input: 0.01,
        output: 0.02,
        context: 16_000,
        releaseDate: "2025-01-01"
    ),
    recommendationModel(
        id: "free",
        input: 0,
        output: 0,
        context: 1_000_000,
        releaseDate: "2026-10-01"
    ),
    recommendationModel(
        id: "unknown-price",
        input: nil,
        output: nil,
        context: 1_000_000,
        releaseDate: "2026-10-01"
    ),
    recommendationModel(
        id: "deprecated",
        input: 1,
        output: 1,
        context: 1_000_000,
        releaseDate: "2026-10-01",
        status: "deprecated"
    ),
    recommendationModel(
        id: "too-expensive",
        input: 10,
        output: 50,
        context: 1_000_000,
        releaseDate: "2026-10-01"
    )
]

let recommendations = ModelRecommender.recommendations(
    for: .opencodeGo,
    from: recommendationModels,
    now: recommendationNow
)
checkEqual(recommendations.count, 3, "tres recomendaciones por proveedor")
checkEqual(Set(recommendations.map(\.badge)), Set(WorkloadBadge.allCases), "un badge de cada tipo")
checkEqual(Set(recommendations.map(\.model.modelID)).count, 3, "tres modelos distintos")
check(recommendations.contains { $0.badge == .ultra && $0.model.modelID == "ultra" }, "ultra usa el modelo de mayor contexto")
check(recommendations.contains { $0.badge == .medium && $0.model.modelID == "medium" }, "medium usa el modelo equilibrado")
check(recommendations.contains { $0.badge == .light && $0.model.modelID == "light" }, "light usa el modelo barato")
check(!recommendations.contains { $0.model.modelID == "old" }, "se descartan modelos de más de 6 meses")
check(!recommendations.contains { $0.model.modelID == "free" }, "OpenCode Go excluye gratuitos")
check(!recommendations.contains { $0.model.modelID == "unknown-price" }, "se descartan tarifas desconocidas")
check(!recommendations.contains { $0.model.modelID == "deprecated" }, "se descartan deprecated")
check(!recommendations.contains { $0.model.modelID == "too-expensive" }, "se descartan modelos por encima del tope de coste")

let freeLiteLLMModel = recommendationModel(
    id: "litellm-free",
    provider: .liteLLM,
    input: 0,
    output: 0,
    context: 1_000_000,
    releaseDate: "2026-10-01"
)
let liteLLMFreeRecommendations = ModelRecommender.recommendations(
    for: .liteLLM,
    from: [freeLiteLLMModel],
    now: recommendationNow
)
checkEqual(liteLLMFreeRecommendations.count, 1, "LiteLLM puede recomendar su modelo gratuito")
checkEqual(liteLLMFreeRecommendations.first?.model.modelID, "litellm-free", "la recomendación gratuita pertenece a LiteLLM")

// Los topes de precio dependen del proveedor: OpenCode Go tiene un catálogo
// mucho más barato que Claude o Copilot.
checkClose(
    WorkloadPriceCaps.cap(.ultra, for: .opencodeGo).maxInputPerMillion,
    2.00,
    "el tope ultra de OpenCode Go es $2 de entrada"
)
checkClose(
    WorkloadPriceCaps.cap(.ultra, for: .opencodeGo).maxOutputPerMillion,
    10.00,
    "el tope ultra de OpenCode Go es $10 de salida"
)
checkClose(
    WorkloadPriceCaps.cap(.medium, for: .opencodeGo).maxInputPerMillion,
    1.50,
    "el tope medium de OpenCode Go es $1.50 de entrada"
)
checkClose(
    WorkloadPriceCaps.cap(.medium, for: .opencodeGo).maxOutputPerMillion,
    6.00,
    "el tope medium de OpenCode Go es $6 de salida"
)
checkClose(
    WorkloadPriceCaps.cap(.light, for: .opencodeGo).maxInputPerMillion,
    0.40,
    "el tope light de OpenCode Go es $0.40 de entrada"
)
checkClose(
    WorkloadPriceCaps.cap(.light, for: .opencodeGo).maxOutputPerMillion,
    1.60,
    "el tope light de OpenCode Go es $1.60 de salida"
)

let deepSeekGoAllowance = OpenCodeGoUsageLimits.allowance(
    for: "deepseek-v4.1-flash",
    planName: "Go",
    limits: OpenCodeGoUsageLimits.fallback
)
checkClose(
    deepSeekGoAllowance?.monthlyLimitUSD ?? 0,
    100,
    "DeepSeek Flash tiene $100 de límite mensual en Go"
)
checkEqual(
    deepSeekGoAllowance?.estimatedRequestsPerMonth ?? 0,
    216_670,
    "DeepSeek Flash refleja la estimación mensual publicada para Go"
)
let deepSeekGoPlusAllowance = OpenCodeGoUsageLimits.allowance(
    for: "deepseek-v4.1-flash",
    planName: "Go Plus",
    limits: OpenCodeGoUsageLimits.fallback
)
checkClose(
    deepSeekGoPlusAllowance?.monthlyLimitUSD ?? 0,
    200,
    "DeepSeek Flash tiene $200 de límite mensual en Go Plus"
)

let goModelsFixture = """
{
  "object": "list",
  "data": [
    {
      "id": "glm-5.3",
      "cost": { "text": { "input": { "price": 1.4 }, "output": { "price": 4.4 } } },
      "go": { "monthly_usage": { "go": 200, "go-plus": 400, "go-teams": 205 } }
    },
    {
      "id": "deepseek-flash",
      "go": { "monthly_usage": { "go": 100, "go-plus": 200, "go-teams": 105 } }
    },
    {
      "id": "glm-5.3-flash",
      "go": { "monthly_usage": { "go": 60, "go-plus": 180, "go-teams": 65 } }
    },
    {
      "id": "beam-contributor",
      "cost": { "text": { "input": { "price": 0 }, "output": { "price": 0 } } },
      "go": { "monthly_usage": null }
    }
  ]
}
"""
let parsedGoCatalog: OpenCodeGoModelsCatalog?
do {
    parsedGoCatalog = try OpenCodeGoModelsParser.parse(data: Data(goModelsFixture.utf8))
} catch {
    parsedGoCatalog = nil
    check(false, "el parser reconoce la respuesta pública de modelos de OpenCode Go: \(error)")
}

if let parsedGoCatalog,
   let parsedGLMLimits = parsedGoCatalog.limits["glm-5.3"],
   let parsedDeepSeekLimits = parsedGoCatalog.limits["deepseek-v4.1-flash"] {
    check(parsedGoCatalog.modelIDs.contains("glm-5.3"), "el endpoint proporciona IDs y límites en la misma respuesta")
    checkClose(parsedGLMLimits.go.monthlyLimitUSD ?? 0, 200, "GLM-5.3 tiene $200 de límite mensual en Go")
    checkClose(parsedGLMLimits.goPlus.monthlyLimitUSD ?? 0, 400, "GLM-5.3 tiene $400 de límite mensual en Go Plus")
    checkClose(parsedGLMLimits.goTeams?.monthlyLimitUSD ?? 0, 205, "GLM-5.3 conserva el límite de Go Teams")
    checkEqual(parsedGLMLimits.go.estimatedRequestsPerMonth, nil, "la API de modelos no inventa estimaciones de solicitudes")
    checkClose(parsedDeepSeekLimits.go.monthlyLimitUSD ?? 0, 100, "el parser lee monthly_usage.go")
    checkClose(parsedDeepSeekLimits.goPlus.monthlyLimitUSD ?? 0, 200, "el parser lee monthly_usage.go-plus")
    checkClose(parsedDeepSeekLimits.goTeams?.monthlyLimitUSD ?? 0, 105, "el parser lee monthly_usage.go-teams")

    let noLimitAllowance = OpenCodeGoUsageLimits.allowance(
        for: "beam-contributor",
        planName: "Go",
        limits: parsedGoCatalog.limits
    )
    checkEqual(noLimitAllowance?.monthlyLimitUSD, nil, "monthly_usage nulo no inventa un límite mensual")
    checkEqual(noLimitAllowance?.estimatedRequestsPerMonth, nil, "monthly_usage nulo no inventa solicitudes estimadas")
    checkEqual(noLimitAllowance?.isUnlimited, false, "monthly_usage nulo no se presenta como ilimitado")
    checkEqual(
        OpenCodeGoUsageLimits.allowance(for: "unknown-model", planName: "Go", limits: parsedGoCatalog.limits),
        nil,
        "un modelo sin datos del endpoint no recibe el límite del respaldo por defecto"
    )
} else {
    check(false, "el parser conserva GLM-5.3 y los límites por plan")
}

check(
    (try? OpenCodeGoModelsParser.parse(data: Data("{\"object\":\"list\",\"data\":[]}".utf8))) == nil,
    "una respuesta vacía de límites se trata como fallo de la fuente"
)
check(
    (try? OpenCodeGoModelsParser.parse(
        data: Data("{\"object\":\"list\",\"data\":[{\"id\":\"only-null\",\"go\":{\"monthly_usage\":null}}]}".utf8)
    )) == nil,
    "un cambio que quite todos los límites mensuales se trata como fallo de la fuente"
)

let goLimitsTestNow = DateUtils.parseISO("2026-12-02T12:00:00Z")!
let fallbackMetadata = OpenCodeGoLimitsMetadata(
    source: .bundledFallback,
    asOf: OpenCodeGoUsageLimits.fallbackAsOf
)
check(
    !fallbackMetadata.isFresh(at: goLimitsTestNow),
    "el respaldo de noviembre se marca como antiguo en diciembre"
)

let glmModelForCatalog = recommendationModel(
    id: "glm-5.3",
    input: 1.4,
    output: 4.4,
    context: 1_000_000,
    releaseDate: "2026-10-25"
)
let oldGoCatalog = ModelCatalog(
    fetchedAt: OpenCodeGoUsageLimits.fallbackAsOf,
    models: [glmModelForCatalog],
    sourceVersion: 3,
    openCodeGoLimits: OpenCodeGoUsageLimits.fallback,
    openCodeGoLimitsMetadata: fallbackMetadata
)
checkClose(
    oldGoCatalog.openCodeGoLimits?["glm-5.3"]?.go.monthlyLimitUSD ?? 0,
    15,
    "el fixture persistido representa el antiguo límite de GLM-5.3"
)
do {
    let encoded = try JSONEncoder().encode(oldGoCatalog)
    if var legacyObject = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] {
        legacyObject.removeValue(forKey: "openCodeGoLimitsMetadata")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let decodedLegacyCatalog = try JSONDecoder().decode(ModelCatalog.self, from: legacyData)
        checkEqual(decodedLegacyCatalog.openCodeGoLimitsMetadata, nil, "catálogos persistidos antiguos se decodifican sin metadata nueva")
        checkClose(
            decodedLegacyCatalog.openCodeGoLimits?["glm-5.3"]?.go.monthlyLimitUSD ?? 0,
            15,
            "la carga antigua conserva los límites hasta resolver la actualización"
        )
    } else {
        check(false, "el catálogo persistido se codifica como un objeto JSON")
    }
} catch {
    check(false, "compatibilidad de catálogos OpenCode Go persistidos antiguos: \(error)")
}

if let parsedGoCatalog {
    let successfulRefresh = OpenCodeGoUsageLimits.resolve(
        remoteLimits: parsedGoCatalog.limits,
        refreshError: nil,
        previousLimits: oldGoCatalog.openCodeGoLimits,
        previousMetadata: oldGoCatalog.openCodeGoLimitsMetadata,
        now: goLimitsTestNow
    )
    let refreshedGoCatalog = ModelCatalogService.makeCatalog(
        devModels: [glmModelForCatalog],
        openCodeLiveIDs: parsedGoCatalog.modelIDs,
        openCodeGoLimits: successfulRefresh.limits,
        openCodeGoLimitsMetadata: successfulRefresh.metadata
    )

    do {
        let persistedData = try JSONEncoder().encode(refreshedGoCatalog)
        let persistedCatalog = try JSONDecoder().decode(ModelCatalog.self, from: persistedData)
        let persistedGLM = persistedCatalog.openCodeGoLimits?["glm-5.3"]
        checkClose(persistedGLM?.go.monthlyLimitUSD ?? 0, 200, "el catálogo persistido sustituye $15 por $200 en Go")
        checkClose(persistedGLM?.goPlus.monthlyLimitUSD ?? 0, 400, "el catálogo persistido guarda $400 en Go Plus")
        checkEqual(persistedGLM?.go.estimatedRequestsPerMonth, nil, "la actualización elimina la estimación antigua")
        checkEqual(persistedCatalog.openCodeGoLimits?["glm-5.2"], nil, "la actualización no conserva claves ausentes del API")
        checkEqual(persistedCatalog.openCodeGoLimitsMetadata?.source, .publicAPI, "el catálogo persistido marca la fuente oficial")
        check(persistedCatalog.openCodeGoLimitsMetadata?.isFresh(at: goLimitsTestNow) == true, "los límites recién descargados se marcan actuales")
        checkEqual(persistedCatalog.sourceVersion, ModelCatalog.currentSourceVersion, "la actualización migra la versión del catálogo")

        let persistedGLMModel = persistedCatalog.models.first { $0.modelID == "glm-5.3" }
        checkClose(persistedGLMModel?.inputPerMillion ?? 0, 1.4, "el precio de lista de entrada no recibe una promoción inventada")
        checkClose(persistedGLMModel?.outputPerMillion ?? 0, 4.4, "el precio de lista de salida no recibe una promoción inventada")
        checkEqual(persistedGLMModel?.discount, nil, "la respuesta de límites no aplica el descuento web del 60%")

        let updatedRecommendations = RecommendationIndex.build(
            from: persistedCatalog.models,
            now: recommendationNow,
            opencodeGoPlanName: "Go",
            opencodeGoLimits: persistedCatalog.openCodeGoLimits
        )
        let updatedGLMRecommendation = updatedRecommendations.recommendationByModelID["opencode-go/glm-5.3"]
        checkClose(updatedGLMRecommendation?.monthlyLimitUSD ?? 0, 200, "las recomendaciones se reconstruyen con el límite actual de $200")
        checkEqual(updatedGLMRecommendation?.estimatedRequestsPerMonth, nil, "la recomendación no mantiene solicitudes obsoletas")
    } catch {
        check(false, "persistencia del catálogo actualizado de OpenCode Go: \(error)")
    }
}

let failedGoRefresh = OpenCodeGoUsageLimits.resolve(
    remoteLimits: nil,
    refreshError: "HTTP 404",
    previousLimits: oldGoCatalog.openCodeGoLimits,
    previousMetadata: oldGoCatalog.openCodeGoLimitsMetadata,
    now: goLimitsTestNow
)
checkClose(
    failedGoRefresh.limits["glm-5.3"]?.go.monthlyLimitUSD ?? 0,
    15,
    "un fallo de la fuente conserva el respaldo anterior en vez de borrar el catálogo"
)
checkEqual(failedGoRefresh.metadata.source, .bundledFallback, "un fallo identifica el dato conservado como respaldo")
checkEqual(failedGoRefresh.metadata.asOf, OpenCodeGoUsageLimits.fallbackAsOf, "el fallo conserva la fecha real del respaldo")
checkEqual(failedGoRefresh.metadata.refreshError, "HTTP 404", "el fallo de la fuente queda registrado explícitamente")
check(
    !failedGoRefresh.metadata.isFresh(at: goLimitsTestNow),
    "un respaldo antiguo con fallo no se presenta como dato actualizado"
)
let failedLegacyRefresh = OpenCodeGoUsageLimits.resolve(
    remoteLimits: nil,
    refreshError: "sin conexión",
    previousLimits: oldGoCatalog.openCodeGoLimits,
    previousMetadata: nil,
    now: goLimitsTestNow
)
checkEqual(failedLegacyRefresh.metadata.source, .legacyStored, "un catálogo anterior a la metadata se marca como heredado")
checkEqual(failedLegacyRefresh.metadata.asOf, nil, "no se inventa fecha para datos heredados")

// Aunque DeepSeek Flash cuesta algo más por salida que GLM Flash, su mayor
// límite mensual USD-equivalente debe influir en el ranking aun cuando la API
// no publique una estimación de solicitudes.
let quotaAwareModels = [
    recommendationModel(
        id: "glm-5.3-flash",
        input: 0.15,
        output: 0.5,
        context: 1_000_000,
        releaseDate: "2026-10-25"
    ),
    recommendationModel(
        id: "deepseek-v4.1-flash",
        input: 0.15,
        output: 0.6,
        context: 1_000_000,
        releaseDate: "2026-10-25"
    )
]
let quotaAwareGoRecommendations = ModelRecommender.recommendations(
    for: .opencodeGo,
    from: quotaAwareModels,
    now: recommendationNow,
    planName: "Go",
    openCodeGoLimits: parsedGoCatalog?.limits
)
let quotaAwareLightRecommendation = quotaAwareGoRecommendations.first { $0.badge == .light }
checkEqual(
    quotaAwareLightRecommendation?.model.modelID,
    "deepseek-v4.1-flash",
    "el límite mensual publicado puede compensar un coste por request ligeramente mayor"
)
checkClose(
    quotaAwareLightRecommendation?.monthlyLimitUSD ?? 0,
    100,
    "la recomendación Go usa el límite mensual del API"
)
checkEqual(
    quotaAwareLightRecommendation?.estimatedRequestsPerMonth,
    nil,
    "el ranking no necesita inventar solicitudes mensuales"
)
let quotaAwareGoPlusRecommendations = ModelRecommender.recommendations(
    for: .opencodeGo,
    from: quotaAwareModels,
    now: recommendationNow,
    planName: "Go Plus",
    openCodeGoLimits: parsedGoCatalog?.limits
)
let quotaAwareGoPlusLight = quotaAwareGoPlusRecommendations.first { $0.badge == .light }
checkClose(
    quotaAwareGoPlusLight?.monthlyLimitUSD ?? 0,
    200,
    "la recomendación usa el límite del plan Go Plus seleccionado"
)
checkEqual(
    quotaAwareGoPlusLight?.estimatedRequestsPerMonth,
    nil,
    "la recomendación no inventa solicitudes estimadas para Go Plus"
)

checkClose(
    WorkloadPriceCaps.cap(.ultra, for: .claude).maxInputPerMillion,
    5.00,
    "Claude mantiene el tope ultra por defecto"
)
checkClose(
    WorkloadPriceCaps.cap(.ultra, for: .copilot).maxInputPerMillion,
    5.00,
    "Copilot mantiene el tope ultra por defecto"
)

// Los topes cambian el resultado según el proveedor. Un modelo de $1.20/$5.50
// entra en la banda media de OpenCode Go ($1.50/$6) pero en la ultra de
// Claude ($5/$25), porque allí la banda media solo llega a $2.50/$12.50 y el
// modelo de $2/$10 ya la ocupa.
let goMedium = recommendationModel(
    id: "go-medium",
    provider: .opencodeGo,
    input: 1.2,
    output: 5.5,
    context: 1_000_000,
    releaseDate: "2026-10-21",
    canonical: "vendor/go-medium"
)
let goMediumRecommendation = ModelRecommender.recommendations(
    for: .opencodeGo,
    from: recommendationModels + [goMedium],
    now: recommendationNow
)
check(
    goMediumRecommendation.contains { $0.model.modelID == "go-medium" },
    "un modelo de $1.20 entra en banda en OpenCode Go"
)
check(
    !goMediumRecommendation.contains { $0.badge == .ultra && $0.model.modelID == "go-medium" },
    "un modelo de $1.20 no es ultra en OpenCode Go, cuyo tope es $2"
)

let claudeMedium = recommendationModel(
    id: "claude-medium",
    provider: .claude,
    input: 1.2,
    output: 5.5,
    context: 1_000_000,
    releaseDate: "2026-10-21",
    canonical: "vendor/claude-medium"
)
let claudeMediumRecommendation = ModelRecommender.recommendations(
    for: .claude,
    from: recommendationModels + [claudeMedium],
    now: recommendationNow
)
check(
    claudeMediumRecommendation.contains { $0.model.modelID == "claude-medium" },
    "el mismo modelo también entra en banda en Claude"
)
check(
    !claudeMediumRecommendation.contains { $0.badge == .ultra && $0.model.modelID == "claude-medium" },
    "en Claude el modelo de $1.20 tampoco llega a ultra"
)

// Un modelo por encima del tope ultra del proveedor no se recomienda.
let overCap = recommendationModel(
    id: "over-cap",
    provider: .opencodeGo,
    input: 4.5,
    output: 20,
    context: 1_000_000,
    releaseDate: "2026-10-21",
    canonical: "vendor/over-cap"
)
let overCapRecommendation = ModelRecommender.recommendations(
    for: .opencodeGo,
    from: recommendationModels + [overCap],
    now: recommendationNow
)
check(
    !overCapRecommendation.contains { $0.model.modelID == "over-cap" },
    "un modelo por encima del tope ultra de OpenCode Go no se recomienda"
)

let overCapClaude = recommendationModel(
    id: "over-cap-claude",
    provider: .claude,
    input: 4.5,
    output: 20,
    context: 1_000_000,
    releaseDate: "2026-10-21",
    canonical: "vendor/over-cap-claude"
)
let overCapClaudeRecommendation = ModelRecommender.recommendations(
    for: .claude,
    from: recommendationModels + [overCapClaude],
    now: recommendationNow
)
check(
    overCapClaudeRecommendation.contains { $0.badge == .ultra && $0.model.modelID == "over-cap-claude" },
    "el mismo modelo sí es ultra en Claude, cuyo tope es $5"
)

let variant = recommendationModel(
    id: "ultra-v2",
    input: 1.8,
    output: 9,
    context: 1_000_000,
    releaseDate: "2026-10-21",
    canonical: "vendor/ultra"
)
let deduplicated = ModelRecommender.recommendations(
    for: .opencodeGo,
    from: recommendationModels + [variant],
    now: recommendationNow
)
checkEqual(
    deduplicated.filter { $0.model.canonicalModelID == "vendor/ultra" }.count,
    1,
    "las variantes canónicas se deduplican por proveedor"
)

let claudeCandidate = recommendationModel(
    id: "claude-candidate",
    provider: .claude,
    input: 5,
    output: 25,
    context: 500_000,
    releaseDate: "2026-10-01",
    canonical: "vendor/claude"
)
let claudeRecommendations = ModelRecommender.recommendations(
    for: .claude,
    from: recommendationModels + [claudeCandidate],
    now: recommendationNow
)
check(
    claudeRecommendations.contains { $0.model.provider == .claude },
    "cada proveedor calcula sus propias recomendaciones"
)

// El índice debe coincidir con el cálculo por proveedor original.
let index = RecommendationIndex.build(
    from: recommendationModels + [claudeCandidate],
    now: recommendationNow
)
checkEqual(
    index.byProvider[.opencodeGo]?.map(\.model.modelID),
    recommendations.map(\.model.modelID),
    "el índice reproduce el orden de las recomendaciones por proveedor"
)
checkEqual(
    index.byProvider[.claude]?.map(\.model.modelID),
    claudeRecommendations.map(\.model.modelID),
    "el índice reproduce las recomendaciones de Claude"
)
checkEqual(
    index.badgeByModelID["opencode-go/ultra"],
    WorkloadBadge.ultra,
    "el índice asocia el badge correcto a cada modelo"
)
checkEqual(index.orderByModelID["opencode-go/ultra"], 0, "el índice ordena por posición")
check(
    index.recommendedModelIDs.contains("claude/claude-candidate"),
    "el índice recoge los modelos recomendados de todos los proveedores"
)
check(
    index.providersBelowMinimum.contains(.copilot),
    "el índice detecta los proveedores sin suficientes modelos"
)
check(!index.providersBelowMinimum.contains(.opencodeGo), "un proveedor con 3 modelos no se marca")

// MARK: - AI credits de GitHub Copilot

section("AI credits de Copilot")

checkClose(PricingCatalog.copilotCreditUSD, 0.01, "un AI credit vale 0,01 USD")

func copilotTestDate(
    in calendar: Calendar,
    year: Int,
    month: Int,
    day: Int,
    hour: Int = 0
) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}

let utcTimeZone = TimeZone(secondsFromGMT: 0)!
var utcCalendar = Calendar(identifier: .gregorian)
utcCalendar.timeZone = utcTimeZone

let februaryReset = copilotTestDate(in: utcCalendar, year: 2025, month: 2, day: 1)
let januaryToFebruaryDuration = CopilotClient.monthlyWindowDuration(
    endingAt: februaryReset,
    timeZone: utcTimeZone
) ?? 0
checkClose(januaryToFebruaryDuration, 31 * 86_400, "el ciclo de enero a febrero dura 31 días")

let commonYearMarchReset = copilotTestDate(in: utcCalendar, year: 2025, month: 3, day: 1)
let leapYearMarchReset = copilotTestDate(in: utcCalendar, year: 2024, month: 3, day: 1)
checkClose(
    CopilotClient.monthlyWindowDuration(endingAt: commonYearMarchReset, timeZone: utcTimeZone) ?? 0,
    28 * 86_400,
    "el ciclo de febrero dura 28 días en un año común"
)
checkClose(
    CopilotClient.monthlyWindowDuration(endingAt: leapYearMarchReset, timeZone: utcTimeZone) ?? 0,
    29 * 86_400,
    "el ciclo de febrero dura 29 días en un año bisiesto"
)

let marchEndReset = copilotTestDate(in: utcCalendar, year: 2025, month: 3, day: 31)
checkClose(
    CopilotClient.monthlyWindowDuration(endingAt: marchEndReset, timeZone: utcTimeZone) ?? 0,
    31 * 86_400,
    "el ciclo mensual con reinicio el día 31 contempla febrero"
)

let copilotNow = copilotTestDate(in: utcCalendar, year: 2025, month: 1, day: 1, hour: 21)
checkClose(
    februaryReset.timeIntervalSince(copilotNow),
    30 * 86_400 + 3 * 3_600,
    "el reinicio controlado ocurre en 30 días y 3 horas"
)
let copilotCycleElapsed = januaryToFebruaryDuration - februaryReset.timeIntervalSince(copilotNow)
checkClose(copilotCycleElapsed, 21 * 3_600, "el ciclo Copilot ya lleva 21 horas transcurridas")
let copilotForecastWindow = QuotaWindow(
    id: "credits",
    label: "AI credits",
    usedPercent: 10,
    resetsAt: februaryReset,
    windowDuration: januaryToFebruaryDuration
)
if let forecast = ForecastCalculator.forecast(window: copilotForecastWindow, now: copilotNow) {
    checkClose(
        forecast.projectedPercent,
        10 / (copilotCycleElapsed / januaryToFebruaryDuration),
        "la previsión Copilot se calcula desde el inicio del ciclo mensual"
    )
    checkEqual(forecast.confidence, .low, "la previsión Copilot reciente tiene confianza baja")
    check(forecast.willExceed, "la previsión Copilot detecta el exceso proyectado")
} else {
    check(false, "se muestra previsión Copilot con reinicio en 30 días y 3 horas")
}

if let newYorkTimeZone = TimeZone(identifier: "America/New_York") {
    var newYorkCalendar = Calendar(identifier: .gregorian)
    newYorkCalendar.timeZone = newYorkTimeZone

    let springReset = copilotTestDate(in: newYorkCalendar, year: 2025, month: 4, day: 1)
    let springDuration = CopilotClient.monthlyWindowDuration(
        endingAt: springReset,
        timeZone: newYorkTimeZone
    ) ?? 0
    checkClose(
        springDuration,
        31 * 86_400 - 3_600,
        "el ciclo mensual contempla el adelanto de horario de primavera"
    )
    let springNow = copilotTestDate(in: newYorkCalendar, year: 2025, month: 3, day: 1, hour: 12)
    let springWindow = QuotaWindow(
        id: "credits",
        label: "AI credits",
        usedPercent: 10,
        resetsAt: springReset,
        windowDuration: springDuration
    )
    check(
        ForecastCalculator.forecast(window: springWindow, now: springNow) != nil,
        "la previsión no se pierde cuando el ciclo cruza el adelanto de horario"
    )

    let fallReset = copilotTestDate(in: newYorkCalendar, year: 2025, month: 12, day: 1)
    checkClose(
        CopilotClient.monthlyWindowDuration(endingAt: fallReset, timeZone: newYorkTimeZone) ?? 0,
        30 * 86_400 + 3_600,
        "el ciclo mensual contempla el retraso de horario de otoño"
    )
} else {
    check(false, "la zona horaria America/New_York está disponible para probar cambios de horario")
}

// El importe de los credits conserva los centimos, a diferencia de `money`
// que redondea a partir de 10 USD.
checkEqual(NumberFormat.usd(189.30), "$189.30", "el importe de credits mantiene los centimos")
checkEqual(NumberFormat.usd(3.89), "$3.89", "un importe pequeno de credits")

// La respuesta real de la API de Copilot tras el cambio a AI credits.
let copilotAPIResponse = """
{
  "copilot_plan": "business",
  "quota_reset_date": "2026-11-01",
  "token_based_billing": true,
  "quota_snapshots": {
    "premium_interactions": {
      "quota_id": "premium_interactions",
      "entitlement": 20000,
      "remaining": 1070,
      "quota_remaining": 1070.2,
      "percent_remaining": 5.3,
      "credits_used": 18930,
      "unlimited": false,
      "token_based_billing": true
    }
  }
}
"""

// Se comprueba el parsing del JSON con los nombres reales de la API.
let copilotQuota = try JSONDecoder().decode(
    CopilotUserResponse.self,
    from: Data(copilotAPIResponse.utf8)
)
checkEqual(copilotQuota.quota_snapshots?["premium_interactions"]?.credits_used, 18930, "credits_used se lee")
checkClose(
    copilotQuota.quota_snapshots?["premium_interactions"]?.quota_remaining ?? 0,
    1070.2,
    "quota_remaining conserva los decimales"
)
checkEqual(copilotQuota.token_based_billing, true, "la API indica facturacion por tokens")

// El consumo diario se obtiene restando el acumulado del dia anterior.
let copilotHistory = [
    DailyUsage(date: DateUtils.parseDay("2026-10-26")!, provider: .copilot,
               creditsUsed: 120, creditsCumulative: 120),
    DailyUsage(date: DateUtils.parseDay("2026-10-27")!, provider: .copilot,
               creditsUsed: 585, creditsCumulative: 705),
    DailyUsage(date: DateUtils.parseDay("2026-10-28")!, provider: .copilot,
               creditsUsed: 389, creditsCumulative: 1094)
]
let copilotDailyTotal = copilotHistory.reduce(0.0) { $0 + ($1.creditsUsed ?? 0) }
checkClose(copilotDailyTotal, 1094, "los credits diarios suman el acumulado del ciclo")
checkClose(
    copilotDailyTotal * PricingCatalog.copilotCreditUSD,
    10.94,
    "el valor de Copilot son los credits diarios por 0,01 USD"
)

// El valor por defecto de la tarifa antigua no debe quedar en el codigo.
check(
    !String(describing: PricingCatalog.copilotCreditUSD).contains("0.04"),
    "la tarifa de premium requests se ha retirado"
)

// Migracion: el estado antiguo guardaba los premium requests acumulados.
let legacyJSON = """
{
  "date": "2026-10-28T00:00:00Z",
  "provider": "copilot",
  "tokens": { "input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0, "unknown": 0 },
  "premiumRequests": 18930,
  "models": []
}
"""
do {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let legacy = try decoder.decode(DailyUsage.self, from: Data(legacyJSON.utf8))
    checkEqual(legacy.creditsCumulative, 18930, "el acumulado antiguo se migra a creditsCumulative")
    checkEqual(legacy.creditsUsed, nil, "el consumo diario no se inventa en la migracion")
} catch {
    check(false, "migracion del historial antiguo de Copilot: \(error)")
}

// Y el estado nuevo se guarda con los campos nuevos.
do {
    let point = DailyUsage(
        date: DateUtils.parseDay("2026-10-29")!,
        provider: .copilot,
        costUSD: 3.89,
        creditsUsed: 389,
        creditsCumulative: 19319
    )
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(point)
    let text = String(data: data, encoding: .utf8) ?? ""
    check(text.contains("creditsUsed"), "el estado nuevo guarda creditsUsed")
    check(text.contains("creditsCumulative"), "el estado nuevo guarda creditsCumulative")
    check(!text.contains("premiumRequests"), "el estado nuevo ya no guarda premiumRequests")
} catch {
    check(false, "serializacion del historial nuevo de Copilot: \(error)")
}

// El merger crea un punto por dia con consumo y omite los dias sin consumo.
let mergerDay1 = DateUtils.parseDay("2026-10-27")!
let mergerDay2 = DateUtils.parseDay("2026-10-28")!
let mergerDay3 = DateUtils.parseDay("2026-10-29")!

// Primer punto: sin referencia anterior, todo el acumulado es de ese dia.
var mergerPoints = CopilotHistoryMerger.merge(
    existing: [], cumulative: 100, now: mergerDay1
)
checkEqual(mergerPoints.count, 1, "el primer punto crea un registro")
checkEqual(mergerPoints.first?.creditsUsed, 100, "el primer punto cuenta todo el acumulado")

// Dia con consumo: se registra la diferencia.
mergerPoints = CopilotHistoryMerger.merge(
    existing: mergerPoints, cumulative: 250, now: mergerDay2
)
checkEqual(mergerPoints.count, 2, "un dia con consumo anade registro")
checkEqual(mergerPoints.last?.creditsUsed, 150, "el consumo es la diferencia de acumulados")

// Dia sin cambio en el acumulado: no se registra, igual que OpenCode con un
// dia sin sesiones.
mergerPoints = CopilotHistoryMerger.merge(
    existing: mergerPoints, cumulative: 250, now: mergerDay3
)
checkEqual(mergerPoints.count, 2, "un dia sin consumo no anade registro")

// Actualizar el mismo dia con un acumulado mayor recalcula su consumo.
mergerPoints = CopilotHistoryMerger.merge(
    existing: mergerPoints, cumulative: 400, now: mergerDay3
)
checkEqual(mergerPoints.count, 3, "actualizar el dia actual anade el registro")
checkEqual(mergerPoints.last?.creditsUsed, 150, "el consumo del dia se recalcula")
checkEqual(mergerPoints.last?.creditsCumulative, 400, "el acumulado se actualiza")

// Si el acumulado no cambia desde la ultima vez que se vio, no hubo consumo
// ese dia y el registro se quita, para no dejar ceros falsos en la serie.
let sinCambio = CopilotHistoryMerger.merge(
    existing: mergerPoints, cumulative: 400, now: mergerDay3
)
checkEqual(sinCambio.count, 2, "un dia guardado sin cambio en el acumulado se quita")
check(
    !sinCambio.contains { DateUtils.isSameDay($0.date, mergerDay3) },
    "el dia sin consumo desaparece del historial"
)

// Reinicio del ciclo: el acumulado baja y cuenta entero como consumo.
let reinicio = CopilotHistoryMerger.merge(
    existing: mergerPoints, cumulative: 20, now: mergerDay3.addingTimeInterval(86_400)
)
checkEqual(reinicio.last?.creditsUsed, 20, "un ciclo reiniciado cuenta el acumulado entero")

// Un dia migrado, sin consumo diario, no suma al valor de uso.
let soloMigrado = [
    DailyUsage(date: mergerDay1, provider: .copilot, creditsCumulative: 17956)
].compactMap(\.creditsUsed).reduce(0, +)
checkClose(soloMigrado, 0, "un dia migrado sin consumo diario no suma al valor")

// El valor de uso de Copilot sale del acumulado del ciclo, no del historial
// diario. La API no expone el detalle por dia, asi que sumar la serie dejaria
// fuera casi todo el consumo.
let cycleSnapshot = ProviderSnapshot(
    provider: .copilot,
    planName: "Business",
    status: .ok,
    windows: [QuotaWindow(
        id: "credits",
        label: "AI credits",
        usedPercent: 94.7,
        usedValue: 18930,
        limitValue: 20000
    )]
)
checkClose(
    CopilotHistoryMerger.usageValue(snapshot: cycleSnapshot),
    189.30,
    "el valor de uso de Copilot es el acumulado del ciclo por 0,01 USD"
)
checkClose(
    CopilotHistoryMerger.usageValue(snapshot: nil),
    0,
    "sin snapshot el valor de uso de Copilot es cero"
)
checkClose(
    CopilotHistoryMerger.usageValue(
        snapshot: ProviderSnapshot(
            provider: .copilot,
            planName: "Business",
            status: .ok,
            windows: [QuotaWindow(id: "credits", label: "AI credits", usedPercent: 0)]
        )
    ),
    0,
    "un snapshot sin credits consumidos vale cero"
)

section("Historial local de modelos Copilot")
let localCopilotSessionStart = DateUtils.parseISO("2026-10-30T10:00:00Z")!
let localCopilotSessionStartMS = Int64(localCopilotSessionStart.timeIntervalSince1970 * 1_000)
let localCopilotEvents = """
{"type":"user.message","timestamp":"2026-10-30T10:00:01Z","data":{"content":"no debe leerse"}}
{"type":"session.shutdown","timestamp":"2026-10-30T10:45:00Z","data":{"sessionStartTime":\(localCopilotSessionStartMS),"modelMetrics":{"gpt-6-luna":{"requests":4,"totalNanoAiu":5000000000,"usage":{"inputTokens":100,"outputTokens":50,"reasoningTokens":10,"cacheReadTokens":20,"cacheWriteTokens":5}}}}}
"""
let parsedCopilotSession = CopilotSessionHistoryLoader.parse(
    eventsData: Data(localCopilotEvents.utf8),
    cutoff: DateUtils.parseDay("2026-10-01")!
)
checkEqual(parsedCopilotSession?.provider, .copilot, "las sesiones Copilot locales se asignan al proveedor Copilot")
checkEqual(parsedCopilotSession?.models.first?.model, "Copilot app/CLI · gpt-6-luna", "se conserva el modelo de la sesión local")
checkEqual(parsedCopilotSession?.models.first?.tokens.total, 185, "se suman input, output, caché y reasoning")
checkClose(parsedCopilotSession?.models.first?.costUSD ?? 0, 0.05, "nano-AIU se convierte al valor equivalente en AI credits")
check(
    CopilotSessionHistoryLoader.parse(
        eventsData: Data("{\"type\":\"user.message\"}".utf8),
        cutoff: DateUtils.parseDay("2026-10-01")!
    ) == nil,
    "los eventos de conversación sin métricas no se guardan"
)

let localCopilotCredits = DailyUsage(
    date: DateUtils.parseDay("2026-10-30")!,
    provider: .copilot,
    costUSD: 2,
    creditsUsed: 200,
    creditsCumulative: 400
)
let copilotWithLocalModels = CopilotHistoryMerger.mergeModelHistory(
    existing: [localCopilotCredits],
    incoming: [parsedCopilotSession!]
)
checkEqual(copilotWithLocalModels.first?.creditsUsed, 200, "el desglose local conserva los AI credits oficiales del día")
checkEqual(copilotWithLocalModels.first?.creditsCumulative, 400, "el desglose local conserva el acumulado oficial")
checkEqual(copilotWithLocalModels.first?.models.count, 1, "el historial Copilot incorpora modelos locales")
checkClose(copilotWithLocalModels.first?.costUSD ?? 0, 2, "el coste diario oficial no se sustituye por el coste local por modelo")

// MARK: - Actualizaciones

section("Actualizaciones")

check(UpdateChecker.isNewer("v0.2.0", than: "0.1.0"), "detecta versión nueva")
check(UpdateChecker.isNewer("0.1.10", than: "0.1.9"), "compara componentes numéricos")
check(!UpdateChecker.isNewer("0.1.0", than: "0.1.0"), "no marca la misma versión")
check(!UpdateChecker.isNewer("v0.1.0", than: "0.2.0"), "no marca una versión anterior")

let releaseJSON = """
{
  "tag_name": "v0.2.0",
  "name": "Usage Tracker 0.2.0",
  "body": "Mejoras y correcciones",
  "html_url": "https://github.com/KemelMoh/usage-tracker/releases/tag/v0.2.0",
  "published_at": "2026-10-29T10:00:00Z",
  "assets": [
    {
      "name": "UsageTracker-0.2.0.dmg",
      "browser_download_url": "https://github.com/KemelMoh/usage-tracker/releases/download/v0.2.0/UsageTracker-0.2.0.dmg"
    }
  ]
}
"""

do {
    let update = try UpdateChecker.parse(data: releaseJSON.data(using: .utf8)!)
    checkEqual(update?.version, "0.2.0", "versión de la release")
    checkEqual(update?.dmgURL.lastPathComponent, "UsageTracker-0.2.0.dmg", "DMG de la release")
    checkEqual(update?.publishedAt != nil, true, "fecha de la release")
} catch {
    check(false, "parseo de release: \(error)")
}

// MARK: - Persistencia

section("Persistencia")

let exportDate = Date(timeIntervalSince1970: 1_700_000_000)
let payload = ExportPayload(
    settings: AppSettings(currency: .eur, appearance: .dark),
    history: [
        "claude": [
            DailyUsage(
                date: exportDate,
                provider: .claude,
                tokens: TokenBreakdown(input: 100, output: 50),
                costUSD: 0.25
            )
        ]
    ],
    alerts: [
        AppAlert(provider: .claude, title: "Aviso", message: "Mensaje", date: exportDate, severity: .warning)
    ]
)

do {
    let data = try StateStore.encodeExport(payload)
    let decoded = try StateStore.decodeExport(data)
    checkEqual(decoded.settings.currency, .eur, "moneda exportada")
    checkEqual(decoded.settings.appearance, .dark, "tema oscuro exportado")
    checkEqual(decoded.history["claude"]?.first?.tokens.total, 150, "tokens exportados")
    checkEqual(decoded.history["claude"]?.first?.costUSD, 0.25, "coste exportado")
    checkEqual(decoded.alerts.first?.severity, .warning, "alertas exportadas")

    let json = String(data: data, encoding: .utf8) ?? ""
    check(!json.contains("accessToken"), "el export no contiene accessToken")
    check(!json.contains("apiKey"), "el export no contiene apiKey")
    check(!json.contains("refreshToken"), "el export no contiene refreshToken")
} catch {
    check(false, "ida y vuelta del export: \(error)")
}

let state = PersistedState(
    settings: AppSettings(menuBarMode: .compact),
    snapshots: [
        "copilot": ProviderSnapshot(
            provider: .copilot,
            planName: "Business",
            status: .ok,
            windows: [QuotaWindow(id: "premium", label: "Premium", usedPercent: 10)]
        )
    ],
    lastRefresh: exportDate
)

do {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(state)

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let decoded = try decoder.decode(PersistedState.self, from: data)

    checkEqual(decoded.settings.menuBarMode, .compact, "modo de barra persistido")
    checkEqual(decoded.snapshots["copilot"]?.planName, "Business", "plan persistido")
    checkEqual(decoded.snapshots["copilot"]?.windows.first?.usedPercent, 10, "cuota persistida")
} catch {
    check(false, "ida y vuelta del estado: \(error)")
}

let catalogState = PersistedState(
    settings: AppSettings(),
    lastRefresh: exportDate,
    catalog: ModelCatalog(
        fetchedAt: exportDate,
        models: [
            CatalogModel(
                modelID: "claude-opus-5-5",
                name: "Claude Opus 5.5",
                provider: .claude,
                inputPerMillion: 4,
                outputPerMillion: 20,
                cacheReadPerMillion: 0.2,
                cacheWritePerMillion: 5,
                contextWindow: 1_000_000
            )
        ]
    )
)

do {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(catalogState)

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let decoded = try decoder.decode(PersistedState.self, from: data)

    checkEqual(decoded.catalog?.models.count, 1, "catálogo persistido")
    checkEqual(decoded.catalog?.sourceVersion, ModelCatalog.currentSourceVersion, "versión de enrichments del catálogo persistida")
    checkEqual(decoded.catalog?.models.first?.modelID, "claude-opus-5-5", "id de modelo persistido")
    checkClose(decoded.catalog?.models.first?.inputPerMillion ?? 0, 4, "precio del catálogo persistido")
} catch {
    check(false, "ida y vuelta del catálogo: \(error)")
}

// MARK: - LiteLLM

section("LiteLLM")

let litellmError = Data("""
{"error":{"message":"Budget has been exceeded! TeamMember=user@example.test:30086c18-9540-4ab2-99dd-6a4538d44dff Current cost: 105.2314001419999, Max budget: 105.0","type":"budget_exceeded","param":null,"code":"422"}}
""".utf8)

if let budget = LiteLLMBudget(exceededPayload: litellmError) {
    checkClose(budget.spend, 105.2314001419999, "gasto leído del error de presupuesto", tolerance: 0.0001)
    checkClose(budget.limit ?? 0, 105.0, "límite leído del error de presupuesto")
    checkEqual(budget.account, "user@example.test", "cuenta extraída del error de presupuesto")
    check(budget.resetsAt == nil, "el error de presupuesto no trae fecha de reinicio")
} else {
    check(false, "lectura del error de presupuesto")
}

check(LiteLLMBudget(exceededPayload: Data("{\"error\":{\"message\":\"otro error\"}}".utf8)) == nil, "un 422 que no es de presupuesto no se interpreta")
check(LiteLLMBudget(exceededPayload: Data("no json".utf8)) == nil, "un cuerpo no JSON no se interpreta")
check(ProviderID.liteLLM.supportsPlanDetection, "LiteLLM detecta el tier desde el portal de cuenta")
checkEqual(ProviderID.liteLLM.planOption(named: "Silver")?.name, "Silver", "tier Silver del catálogo LiteLLM")
checkEqual(ProviderID.liteLLM.planOption(named: "Gold")?.priceUSD, 0, "tiers corporativos sin coste personal")
checkEqual(CredentialStatus.notRequired.label, "No necesaria", "credencial del proxy no necesaria con SSO")

if let budgetReset = DateUtils.parseLocalDateTime("2026-11-01 02:30:15.123456") {
    let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: budgetReset)
    checkEqual(parts.year, 2026, "año de reinicio de LiteLLM")
    checkEqual(parts.month, 11, "mes de reinicio de LiteLLM")
    checkEqual(parts.day, 1, "día de reinicio de LiteLLM")
    checkEqual(parts.hour, 2, "hora local de reinicio de LiteLLM")
    checkEqual(parts.minute, 30, "minuto local de reinicio de LiteLLM")
} else {
    check(false, "parseo de fecha local de reinicio de LiteLLM")
}
check(
    DateUtils.parseLocalDateTime("2026-11-01T00:00:00Z") == DateUtils.parseISO("2026-11-01T00:00:00Z"),
    "parseo del reinicio ISO-8601 del portal de cuenta"
)

let liteLLMKeyInfo = Data("""
{"key":"sk-test","info":{"spend":12.5,"max_budget":105.0,"budget_duration":"30d","budget_reset_at":"2026-11-01T00:00:00Z","key_alias":"mi-clave","models":["claude-sonnet-5-5"]}}
""".utf8)

if let info = LiteLLMKeyInfo(payload: liteLLMKeyInfo) {
    checkClose(info.spend ?? 0, 12.5, "gasto de la clave")
    checkClose(info.maxBudget ?? 0, 105.0, "límite de la clave")
    checkEqual(info.keyAlias, "mi-clave", "alias de la clave")
    check(info.budgetResetAt != nil, "fecha de reinicio de la clave")
} else {
    check(false, "lectura de /key/info")
}

let litellmUserInfo = Data("""
{"user_id":"user@example.test","spend":42.0,"max_budget":105.0}
""".utf8)

if let info = LiteLLMKeyInfo(payload: litellmUserInfo) {
    checkClose(info.spend ?? 0, 42.0, "gasto del usuario")
    checkClose(info.maxBudget ?? 0, 105.0, "límite del usuario")
} else {
    check(false, "lectura de /user/info")
}

// La detección de la clave: configuración de Claude Code y perfil del shell.
let litellmHome = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("litellm-home-\(UUID().uuidString)")
let claudeDir = litellmHome.appendingPathComponent(".claude")
try? FileManager.default.createDirectory(at: claudeDir, withIntermediateDirectories: true)

let settingsURL = claudeDir.appendingPathComponent("settings.json")
let testProxyHost = "proxy.example.test"
try? Data("""
{"env":{"ANTHROPIC_BASE_URL":"https://proxy.example.test","ANTHROPIC_AUTH_TOKEN":"sk-proxy-123"}}
""".utf8).write(to: settingsURL)
checkEqual(LiteLLMKeyLocator.keyFromSettings(home: litellmHome, expectedProxyHost: testProxyHost), "sk-proxy-123", "clave desde la configuración de Claude Code")

try? Data("""
{"env":{"ANTHROPIC_BASE_URL":"https://api.anthropic.com","ANTHROPIC_AUTH_TOKEN":"sk-ant-api"}}
""".utf8).write(to: settingsURL)
check(LiteLLMKeyLocator.keyFromSettings(home: litellmHome, expectedProxyHost: testProxyHost) == nil, "la configuración de Anthropic directo no se usa")

try? Data("""
{"env":{"ANTHROPIC_BASE_URL":"https://proxy.example.test","ANTHROPIC_AUTH_TOKEN":"sk-ant-api"}}
""".utf8).write(to: settingsURL)
check(LiteLLMKeyLocator.keyFromSettings(home: litellmHome, expectedProxyHost: testProxyHost) == nil, "una clave de Anthropic nunca se envía al proxy")

let profileURL = litellmHome.appendingPathComponent(".zshrc")
try? Data("""
# proxy: proxy.example.test
export ANTHROPIC_AUTH_TOKEN="sk-shell-456"
""".utf8).write(to: profileURL)
checkEqual(LiteLLMKeyLocator.keyFromShellProfile(profileURL, expectedProxyHost: testProxyHost), "sk-shell-456", "clave desde el perfil del shell")

try? Data("""
export ANTHROPIC_AUTH_TOKEN="$LITELLM_TOKEN"
""".utf8).write(to: profileURL)
check(LiteLLMKeyLocator.keyFromShellProfile(profileURL, expectedProxyHost: testProxyHost) == nil, "un export con variable no se usa")

try? FileManager.default.removeItem(at: litellmHome)

if ProcessInfo.processInfo.environment["USAGE_TRACKER_LIVE"] == "1" {
    section("Catálogo LiteLLM en vivo")
    do {
        async let deployments = LiteLLMModelsClient.fetchModels()
        async let metadata = ModelsDevClient.fetchData()
        let models = try await deployments
        let modelsDevData = try await metadata
        let enriched = ModelsDevParser.enrichLiteLLMModels(models, from: modelsDevData)
        let recommendations = ModelRecommender.recommendations(for: .liteLLM, from: enriched)
        print("  deployments: \(models.count)")
        print("  descuentos: \(enriched.filter { $0.discount != nil }.count) · gratis: \(enriched.filter(\.isFree).count)")
        print("  modelos con fecha: \(enriched.filter { $0.referenceDate != nil }.count) · recomendaciones: \(recommendations.count)")
        print("  recomendados: \(recommendations.map { $0.model.modelID }.joined(separator: ", "))")
        print("  ejemplos: \(enriched.prefix(5).map { $0.name + ($0.discount.map { " (−\(Int($0 * 100))%)" } ?? "") }.joined(separator: ", "))")
    } catch {
        print("  error: \(error.localizedDescription)")
    }
}

// Comprobación en vivo contra el proxy. Solo con USAGE_TRACKER_LIVE=1 y una
// clave en USAGE_TRACKER_LITELLM_KEY, porque consume red y presupuesto.
if ProcessInfo.processInfo.environment["USAGE_TRACKER_LIVE"] == "1",
   let liveKey = ProcessInfo.processInfo.environment["USAGE_TRACKER_LITELLM_KEY"],
   !liveKey.isEmpty {
    section("LiteLLM en vivo")
    let live = await LiteLLMClient().fetch(apiKey: liveKey, fallbackPlan: "LiteLLM")
    print("  estado: \(live.status.rawValue) · plan: \(live.planName)")
    for window in live.windows {
        print("  \(window.label): \(window.usedPercent)% · \(window.detail ?? "—")")
    }
    if let account = live.accountLabel { print("  cuenta: \(account)") }
    if let error = live.errorMessage { print("  error: \(error)") }
}

// MARK: - Resultado

print("")
if failures == 0 {
    print("✓ \(totalChecks) comprobaciones correctas")
    exit(0)
} else {
    print("✗ \(failures) de \(totalChecks) comprobaciones fallaron")
    exit(1)
}
