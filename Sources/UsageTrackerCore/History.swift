import Foundation

// MARK: - Copilot

/// Registro diario de AI credits de GitHub Copilot.
///
/// La API de Copilot no expone historial por usuario, solo el acumulado de
/// AI credits del ciclo de cuota. Para tener una serie diaria se guarda el
/// acumulado de cada dia y el consumo de ese dia, que es la diferencia con
/// el anterior.
///
/// Si el acumulado no ha cambiado respecto al ultimo registro, no se crea
/// uno nuevo: ese dia no hubo consumo y la serie lo omite, igual que
/// OpenCode con un dia sin sesiones. Los dias migrados del formato antiguo
/// solo tienen el acumulado, sin el consumo diario, asi que tampoco se
/// pintan.
public enum CopilotHistoryMerger {
    /// Devuelve los puntos actualizados con el acumulado actual.
    ///
    /// - Parameters:
    ///   - existing: Puntos ya guardados.
    ///   - cumulative: AI credits acumulados del ciclo segun la API.
    ///   - now: Momento al que pertenece el punto.
    public static func merge(
        existing: [DailyUsage],
        cumulative: Double,
        now: Date = Date()
    ) -> [DailyUsage] {
        let today = DateUtils.startOfDay(now)
        var points = existing

        // Ultimo acumulado conocido de un dia anterior a hoy.
        let previous = points
            .filter { DateUtils.isSameDay($0.date, today) == false }
            .compactMap(\.creditsCumulative)
            .max()

        // El dia ya tiene registro: se actualiza con el consumo de hoy. Si el
        // acumulado no ha cambiado desde la ultima vez que se vio, el dia no
        // registro consumo y se quita, para que la serie no muestre ceros
        // falsos.
        if let index = points.firstIndex(where: { DateUtils.isSameDay($0.date, today) }) {
            let lastSeen = points[index].creditsCumulative ?? previous
            if let lastSeen, cumulative == lastSeen {
                points.remove(at: index)
                return HistoryMerger.merge(existing: points, incoming: [])
            }
            let daily = dailyConsumed(cumulative: cumulative, previous: previous)
            points[index] = point(
                day: today,
                daily: daily,
                cumulative: cumulative,
                tokens: points[index].tokens,
                models: points[index].models
            )
            return HistoryMerger.merge(existing: points, incoming: [])
        }

        // Dia nuevo. Sin un acumulado anterior no hay con que comparar, asi
        // que todo el acumulado se cuenta como consumo de hoy.
        guard let previous else {
            points.append(point(day: today, daily: cumulative, cumulative: cumulative))
            return HistoryMerger.merge(existing: points, incoming: [])
        }

        // Sin cambio en el acumulado no hubo consumo: no se registra el dia.
        guard cumulative != previous else { return points }

        let daily = dailyConsumed(cumulative: cumulative, previous: previous)
        points.append(point(day: today, daily: daily, cumulative: cumulative))
        return HistoryMerger.merge(existing: points, incoming: [])
    }

    /// Consumo de un dia a partir del acumulado actual y el anterior.
    ///
    /// Si el acumulado baja es porque la cuota se reinicio, asi que el
    /// acumulado entero se cuenta como consumo del dia.
    private static func dailyConsumed(cumulative: Double, previous: Double?) -> Double {
        guard let previous else { return cumulative }
        return cumulative >= previous ? cumulative - previous : cumulative
    }

    private static func point(
        day: Date,
        daily: Double,
        cumulative: Double,
        tokens: TokenBreakdown = .zero,
        models: [ModelUsage] = []
    ) -> DailyUsage {
        DailyUsage(
            date: day,
            provider: .copilot,
            tokens: tokens,
            costUSD: daily * PricingCatalog.copilotCreditUSD,
            creditsUsed: daily,
            creditsCumulative: cumulative,
            models: models
        )
    }

    /// Valor de uso de Copilot en USD.
    ///
    /// Se usa el acumulado de AI credits del ciclo de cuota, no el historial
    /// diario: la API no expone el detalle por dia, asi que la serie solo
    /// empieza a tener datos desde que la app esta abierta y summingarla
    /// dejaria fuera casi todo el consumo.
    public static func usageValue(snapshot: ProviderSnapshot?) -> Double {
        guard let credits = snapshot?.creditsUsed else { return 0 }
        return credits * PricingCatalog.copilotCreditUSD
    }

    /// Incorpora el desglose de modelos de fuentes locales sin tocar los
    /// acumulados oficiales de AI credits guardados en el mismo historial.
    public static func mergeModelHistory(
        existing: [DailyUsage],
        incoming: [DailyUsage],
        keepDays: Int = 180
    ) -> [DailyUsage] {
        var byDay: [String: DailyUsage] = [:]
        for item in existing {
            byDay[DateUtils.dayKey(item.date)] = item
        }

        for item in incoming where item.provider == .copilot {
            let key = DateUtils.dayKey(item.date)
            var current = byDay[key] ?? DailyUsage(date: item.date, provider: .copilot)
            current.tokens = item.tokens
            current.models = item.models
            byDay[key] = current
        }

        return HistoryMerger.merge(
            existing: Array(byDay.values),
            incoming: [],
            keepDays: keepDays
        )
    }
}

/// Lee solo los eventos de cierre de las sesiones locales de Copilot. Los
/// ficheros de eventos también contienen conversaciones, pero estas no se
/// conservan, exportan ni envían: únicamente se extraen modelMetrics.
public enum CopilotSessionHistoryLoader {
    public static func load(
        days: Int = 180,
        now: Date = Date(),
        sessionStateDirectory: URL = CopilotPaths.sessionStateDirectory
    ) -> [DailyUsage] {
        let cutoff = DateUtils.daysAgo(days, from: now)
        guard let enumerator = FileManager.default.enumerator(
            at: sessionStateDirectory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var byDay: [String: DailyUsage] = [:]
        for case let url as URL in enumerator where url.lastPathComponent == "events.jsonl" {
            guard let data = try? Data(contentsOf: url),
                  let incoming = parse(eventsData: data, cutoff: cutoff) else {
                continue
            }

            let key = DateUtils.dayKey(incoming.date)
            var daily = byDay[key] ?? DailyUsage(
                date: incoming.date,
                provider: .copilot
            )
            daily.tokens += incoming.tokens
            daily.models = Self.mergeModels(daily.models, incoming.models)
            byDay[key] = daily
        }

        return byDay.values.sorted { $0.date < $1.date }
    }

    /// Parser separado para poder probar el formato con datos sintéticos sin
    /// leer ficheros reales ni contenido de conversaciones.
    public static func parse(eventsData: Data, cutoff: Date) -> DailyUsage? {
        guard let text = String(data: eventsData, encoding: .utf8) else { return nil }

        var latest: (shutdownAt: Date, sessionDate: Date, modelMetrics: [String: Any])?
        for line in text.split(separator: "\n") {
            guard line.contains("session.shutdown") else { continue }
            let lineData = Data(line.utf8)
            guard let event = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  event["type"] as? String == "session.shutdown",
                  let payload = event["data"] as? [String: Any],
                  let modelMetrics = payload["modelMetrics"] as? [String: Any],
                  !modelMetrics.isEmpty else {
                continue
            }

            let eventTime = (event["timestamp"] as? String).flatMap(DateUtils.parseISO)
            let sessionDate = dateFromMilliseconds(payload["sessionStartTime"]) ?? eventTime
            guard let sessionDate, sessionDate >= cutoff else { continue }
            let shutdownAt = eventTime ?? sessionDate
            if latest == nil || shutdownAt >= latest!.shutdownAt {
                latest = (shutdownAt, sessionDate, modelMetrics)
            }
        }

        guard let latest else { return nil }
        var totalTokens = TokenBreakdown.zero
        var models: [ModelUsage] = []

        for (model, rawMetrics) in latest.modelMetrics {
            guard let metrics = rawMetrics as? [String: Any] else { continue }
            let usage = metrics["usage"] as? [String: Any] ?? [:]
            let tokens = TokenBreakdown(
                input: intValue(usage["inputTokens"]),
                output: intValue(usage["outputTokens"]),
                cacheRead: intValue(usage["cacheReadTokens"]),
                cacheWrite: intValue(usage["cacheWriteTokens"]),
                unknown: intValue(usage["reasoningTokens"])
            )
            let nanoAIU = doubleValue(metrics["totalNanoAiu"])
            guard tokens.total > 0 || nanoAIU > 0 else { continue }

            totalTokens += tokens
            models.append(ModelUsage(
                model: "Copilot app/CLI · \(model)",
                tokens: tokens,
                costUSD: nanoAIU / 1_000_000_000 * PricingCatalog.copilotCreditUSD
            ))
        }

        guard !models.isEmpty else { return nil }
        models.sort { ($0.costUSD ?? 0) > ($1.costUSD ?? 0) }
        return DailyUsage(
            date: DateUtils.startOfDay(latest.sessionDate),
            provider: .copilot,
            tokens: totalTokens,
            models: models
        )
    }

    private static func mergeModels(_ existing: [ModelUsage], _ incoming: [ModelUsage]) -> [ModelUsage] {
        var byModel = Dictionary(uniqueKeysWithValues: existing.map { ($0.model, $0) })
        for item in incoming {
            guard var current = byModel[item.model] else {
                byModel[item.model] = item
                continue
            }
            current.tokens += item.tokens
            if let currentCost = current.costUSD, let incomingCost = item.costUSD {
                current.costUSD = currentCost + incomingCost
            } else if current.costUSD == nil {
                current.costUSD = item.costUSD
            }
            byModel[item.model] = current
        }
        return byModel.values.sorted { ($0.costUSD ?? 0) > ($1.costUSD ?? 0) }
    }

    private static func dateFromMilliseconds(_ value: Any?) -> Date? {
        guard let milliseconds = optionalDouble(value), milliseconds > 0 else { return nil }
        return Date(timeIntervalSince1970: milliseconds / 1_000)
    }

    private static func intValue(_ value: Any?) -> Int {
        if let number = value as? NSNumber { return max(0, number.intValue) }
        if let int = value as? Int { return max(0, int) }
        if let double = value as? Double { return max(0, Int(double)) }
        if let string = value as? String { return max(0, Int(string) ?? 0) }
        return 0
    }

    private static func doubleValue(_ value: Any?) -> Double {
        optionalDouble(value) ?? 0
    }

    private static func optionalDouble(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        if let string = value as? String { return Double(string) }
        return nil
    }
}

// MARK: - Merge

public enum HistoryMerger {
    public static func merge(
        existing: [DailyUsage],
        incoming: [DailyUsage],
        keepDays: Int = 180
    ) -> [DailyUsage] {
        var byDay: [String: DailyUsage] = [:]
        for item in existing {
            byDay[DateUtils.dayKey(item.date)] = item
        }
        for item in incoming {
            byDay[DateUtils.dayKey(item.date)] = item
        }

        let cutoff = DateUtils.daysAgo(keepDays)
        return byDay.values
            .filter { $0.date >= cutoff }
            .sorted { $0.date < $1.date }
    }
}

// MARK: - Claude

public enum ClaudeHistoryLoader {
    public static func load(days: Int = 120, prices: [ModelPrice]? = nil) -> [DailyUsage] {
        let cutoff = DateUtils.daysAgo(days)
        var byDay: [String: DailyUsage] = [:]
        let resolver = PricingCatalog.Resolver(catalog: prices)

        let cache = loadStatsCache(prices: prices, resolver: resolver)
        for (day, models) in cache.daily {
            guard let date = DateUtils.parseDay(day), date >= cutoff else { continue }

            var totalTokens = 0
            var totalCost = 0.0
            var modelUsages: [ModelUsage] = []

            for (model, tokens) in models {
                let rate = cache.blended[model]
                    ?? resolver.price(for: model).input / 1_000_000
                let cost = Double(tokens) * rate
                totalTokens += tokens
                totalCost += cost
                modelUsages.append(ModelUsage(
                    model: model,
                    tokens: TokenBreakdown(unknown: tokens),
                    costUSD: cost
                ))
            }

            modelUsages.sort { ($0.costUSD ?? 0) > ($1.costUSD ?? 0) }
            byDay[day] = DailyUsage(
                date: date,
                provider: .claude,
                tokens: TokenBreakdown(unknown: totalTokens),
                costUSD: totalCost,
                models: modelUsages
            )
        }

        let transcripts = ClaudeTranscriptScanner.scan(days: days, resolver: resolver)
        for (day, usage) in transcripts {
            byDay[day] = usage
        }

        return byDay.values.sorted { $0.date < $1.date }
    }

    private struct StatsCache {
        var daily: [String: [String: Int]]
        var blended: [String: Double]
    }

    private static func loadStatsCache(
        prices: [ModelPrice]?,
        resolver: PricingCatalog.Resolver
    ) -> StatsCache {
        guard let data = try? Data(contentsOf: ClaudePaths.statsCacheFile),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return StatsCache(daily: [:], blended: [:])
        }

        var daily: [String: [String: Int]] = [:]
        if let dailyModelTokens = root["dailyModelTokens"] as? [[String: Any]] {
            for entry in dailyModelTokens {
                guard let day = entry["date"] as? String,
                      let tokensByModel = entry["tokensByModel"] as? [String: Any] else { continue }
                var models: [String: Int] = [:]
                for (model, value) in tokensByModel {
                    models[model] = intValue(value)
                }
                daily[day] = models
            }
        }

        var blended: [String: Double] = [:]
        if let modelUsage = root["modelUsage"] as? [String: Any] {
            for (model, raw) in modelUsage {
                guard let usage = raw as? [String: Any] else { continue }
                let tokens = TokenBreakdown(
                    input: intValue(usage["inputTokens"]),
                    output: intValue(usage["outputTokens"]),
                    cacheRead: intValue(usage["cacheReadInputTokens"]),
                    cacheWrite: intValue(usage["cacheCreationInputTokens"])
                )
                guard tokens.total > 0 else { continue }
                let cost = resolver.cost(model: model, tokens: tokens)
                blended[model] = cost / Double(tokens.total)
            }
        }

        return StatsCache(daily: daily, blended: blended)
    }

    private static func intValue(_ value: Any?) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let int = value as? Int { return int }
        if let double = value as? Double { return Int(double) }
        if let string = value as? String { return Int(string) ?? 0 }
        return 0
    }
}

public enum ClaudeTranscriptScanner {
    public static func scan(days: Int = 120, prices: [ModelPrice]? = nil) -> [String: DailyUsage] {
        scan(days: days, resolver: PricingCatalog.Resolver(catalog: prices))
    }

    public static func scan(
        days: Int = 120,
        resolver: PricingCatalog.Resolver
    ) -> [String: DailyUsage] {
        let fileManager = FileManager.default
        let cutoff = DateUtils.daysAgo(days)
        guard let enumerator = fileManager.enumerator(
            at: ClaudePaths.projectsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return [:]
        }

        var accumulator: [String: [String: (tokens: TokenBreakdown, cost: Double)]] = [:]
        var dayDates: [String: Date] = [:]

        for case let url as URL in enumerator {
            guard url.pathExtension == "jsonl" else { continue }
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  let modified = values.contentModificationDate,
                  modified >= cutoff else {
                continue
            }
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { continue }

            for line in content.split(separator: "\n") {
                guard line.contains("\"usage\""), line.contains("\"timestamp\"") else { continue }
                guard let data = line.data(using: .utf8),
                      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let timestamp = root["timestamp"] as? String,
                      let date = DateUtils.parseISO(timestamp),
                      date >= cutoff else {
                    continue
                }

                let message = root["message"] as? [String: Any]
                let usage = message?["usage"] as? [String: Any]
                    ?? root["usage"] as? [String: Any]
                guard let usage else { continue }

                let model = (message?["model"] as? String)
                    ?? (root["model"] as? String)
                    ?? "unknown"

                let tokens = TokenBreakdown(
                    input: intValue(usage["input_tokens"]),
                    output: intValue(usage["output_tokens"]),
                    cacheRead: intValue(usage["cache_read_input_tokens"]),
                    cacheWrite: intValue(usage["cache_creation_input_tokens"])
                )
                guard tokens.total > 0 else { continue }

                let cost = resolver.cost(model: model, tokens: tokens)
                let key = DateUtils.dayKey(date)
                dayDates[key] = DateUtils.startOfDay(date)

                var models = accumulator[key] ?? [:]
                var current = models[model] ?? (.zero, 0)
                current.tokens += tokens
                current.cost += cost
                models[model] = current
                accumulator[key] = models
            }
        }

        var result: [String: DailyUsage] = [:]
        for (day, models) in accumulator {
            var totalTokens = TokenBreakdown.zero
            var totalCost = 0.0
            var usages: [ModelUsage] = []

            for (model, value) in models {
                totalTokens += value.tokens
                totalCost += value.cost
                usages.append(ModelUsage(model: model, tokens: value.tokens, costUSD: value.cost))
            }

            usages.sort { ($0.costUSD ?? 0) > ($1.costUSD ?? 0) }
            result[day] = DailyUsage(
                date: dayDates[day] ?? DateUtils.parseDay(day) ?? Date(),
                provider: .claude,
                tokens: totalTokens,
                costUSD: totalCost,
                models: usages
            )
        }

        return result
    }

    private static func intValue(_ value: Any?) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let int = value as? Int { return int }
        if let double = value as? Double { return Int(double) }
        if let string = value as? String { return Int(string) ?? 0 }
        return 0
    }
}

// MARK: - OpenCode

public enum OpenCodeHistoryLoader {
    public static func load(days: Int = 120) -> [DailyUsage] {
        load(
            days: days,
            provider: .opencodeGo,
            providerFilter: "model LIKE '%opencode-go%'",
            modelPrefix: nil,
            includeDailyCost: true
        )
    }

    /// Uso de GitHub Copilot cuando se invoca como proveedor desde OpenCode.
    /// El coste de la tabla local es una estimación de OpenCode, no los AI
    /// credits facturados por GitHub.
    public static func loadCopilot(days: Int = 180) -> [DailyUsage] {
        load(
            days: days,
            provider: .copilot,
            providerFilter: "json_extract(model,'$.providerID') = 'github-copilot'",
            modelPrefix: "OpenCode · ",
            includeDailyCost: false
        )
    }

    private static func load(
        days: Int,
        provider: ProviderID,
        providerFilter: String,
        modelPrefix: String?,
        includeDailyCost: Bool
    ) -> [DailyUsage] {
        let database = OpenCodePaths.databaseFile
        guard FileManager.default.fileExists(atPath: database.path) else { return [] }

        let sql = """
        SELECT date(time_created/1000,'unixepoch','localtime') AS day,
               COALESCE(json_extract(model,'$.id'),'unknown') AS model_id,
               COALESCE(SUM(cost),0) AS cost,
               COALESCE(SUM(tokens_input),0) AS input,
               COALESCE(SUM(tokens_output),0) AS output,
               COALESCE(SUM(tokens_cache_read),0) AS cache_read,
               COALESCE(SUM(tokens_cache_write),0) AS cache_write
         FROM session
         WHERE time_created >= (strftime('%s','now','-\(days) days')*1000)
           AND \(providerFilter)
         GROUP BY day, model_id
         ORDER BY day ASC;
        """

        guard let sqlite = ProcessRunner.findExecutable("sqlite3"),
              let output = try? ProcessRunner.run(sqlite, ["-json", database.path, sql]),
              let data = output.data(using: .utf8),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        var byDay: [String: DailyUsage] = [:]
        for row in rows {
            guard let day = row["day"] as? String,
                  let date = DateUtils.parseDay(day) else { continue }

            let rawModel = row["model_id"] as? String ?? "unknown"
            let model = (modelPrefix ?? "") + rawModel
            let tokens = TokenBreakdown(
                input: intValue(row["input"]),
                output: intValue(row["output"]),
                cacheRead: intValue(row["cache_read"]),
                cacheWrite: intValue(row["cache_write"])
            )
            let cost = doubleValue(row["cost"])

            var usage = byDay[day] ?? DailyUsage(
                date: date,
                provider: provider,
                tokens: .zero,
                costUSD: includeDailyCost ? 0 : nil,
                models: []
            )
            usage.tokens += tokens
            if includeDailyCost {
                usage.costUSD = (usage.costUSD ?? 0) + cost
            }
            usage.models.append(ModelUsage(model: model, tokens: tokens, costUSD: cost))
            byDay[day] = usage
        }

        for key in byDay.keys {
            byDay[key]?.models.sort { ($0.costUSD ?? 0) > ($1.costUSD ?? 0) }
        }

        return byDay.values.sorted { $0.date < $1.date }
    }

    private static func intValue(_ value: Any?) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let int = value as? Int { return int }
        if let double = value as? Double { return Int(double) }
        if let string = value as? String { return Int(string) ?? 0 }
        return 0
    }

    private static func doubleValue(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let double = value as? Double { return double }
        if let string = value as? String { return Double(string) ?? 0 }
        return 0
    }
}

/// Combina el uso local de Copilot app/CLI con las sesiones de OpenCode que
/// llaman a GitHub Copilot como proveedor. El total de AI credits del ciclo
/// sigue viniendo de la API de Copilot; estos datos solo completan el historial
/// por modelo.
public enum CopilotModelHistoryLoader {
    public static func load(
        days: Int = 180,
        now: Date = Date(),
        sessionStateDirectory: URL = CopilotPaths.sessionStateDirectory
    ) -> [DailyUsage] {
        let sources = CopilotSessionHistoryLoader.load(
            days: days,
            now: now,
            sessionStateDirectory: sessionStateDirectory
        ) + OpenCodeHistoryLoader.loadCopilot(days: days)

        var byDay: [String: DailyUsage] = [:]
        for incoming in sources {
            let key = DateUtils.dayKey(incoming.date)
            var daily = byDay[key] ?? DailyUsage(
                date: incoming.date,
                provider: .copilot
            )
            daily.tokens += incoming.tokens
            daily.models = mergeModels(daily.models, incoming.models)
            byDay[key] = daily
        }

        return byDay.values.sorted { $0.date < $1.date }
    }

    private static func mergeModels(_ existing: [ModelUsage], _ incoming: [ModelUsage]) -> [ModelUsage] {
        var byModel = Dictionary(uniqueKeysWithValues: existing.map { ($0.model, $0) })
        for item in incoming {
            guard var current = byModel[item.model] else {
                byModel[item.model] = item
                continue
            }
            current.tokens += item.tokens
            if let currentCost = current.costUSD, let incomingCost = item.costUSD {
                current.costUSD = currentCost + incomingCost
            } else if current.costUSD == nil {
                current.costUSD = item.costUSD
            }
            byModel[item.model] = current
        }
        return byModel.values.sorted {
            if ($0.costUSD ?? 0) != ($1.costUSD ?? 0) {
                return ($0.costUSD ?? 0) > ($1.costUSD ?? 0)
            }
            return $0.tokens.total > $1.tokens.total
        }
    }
}
