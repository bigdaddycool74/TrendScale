import Foundation
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - Transferable CSV Document for ShareLink

struct WeightCSVDocument: Transferable {
    let filename: String
    let csvString: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { doc in
            Data(doc.csvString.utf8)
        }
        .suggestedFileName { $0.filename }
    }
}

// MARK: - CSV Import Result

struct CSVImportRow {
    let date: Date
    let weightKg: Double
    let note: String
    let appleHealthId: String?
    let source: String
}

// MARK: - CSV Service

enum CSVService {

    // MARK: Export

    static func exportFilename(for profile: UserProfile) -> String {
        let safeProfileName = profile.name
            .replacingOccurrences(of: " ", with: "_")
            .filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return "TrendScale_\(safeProfileName.isEmpty ? "Export" : safeProfileName)_\(df.string(from: Date())).csv"
    }

    static func generateExportDocument(
        profile: UserProfile,
        trendLookup: [UUID: Double]
    ) -> WeightCSVDocument {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        var lines: [String] = [
            "date,weight_kg,trend_kg,weight_lbs,note,apple_health_id,source"
        ]
        let sorted = profile.sortedEntriesAscending
        lines.reserveCapacity(sorted.count + 1)

        for entry in sorted {
            let dateStr = iso.string(from: entry.date)
            let wKg = String(format: "%.3f", entry.weightKg)
            let tKg = String(format: "%.3f", trendLookup[entry.id] ?? entry.weightKg)
            let wLbs = String(format: "%.2f", entry.weightKg * WeightUnit.lbsPerKg)
            let escapedNote = escapeCSVField(entry.note)
            let ahId = escapeCSVField(entry.appleHealthId ?? "")
            let src = escapeCSVField(entry.source)
            lines.append("\(dateStr),\(wKg),\(tKg),\(wLbs),\(escapedNote),\(ahId),\(src)")
        }

        return WeightCSVDocument(filename: exportFilename(for: profile), csvString: lines.joined(separator: "\n"))
    }

    private static func escapeCSVField(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            let doubled = field.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(doubled)\""
        }
        return field
    }

    // MARK: Import (Fasty, Happy Scale, TrendScale)

    static func parseCSV(
        _ content: String,
        fallbackUnit: WeightUnit
    ) -> (formatName: String, rows: [CSVImportRow], invalidCount: Int) {
        let rawLines = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard let headerLine = rawLines.first else {
            return ("Empty", [], 0)
        }

        let headers = splitCSVLine(headerLine).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
                .lowercased()
        }

        // Detect schema
        let isFasty = headers.contains("weight_in_kg")
        let isTrendScale = headers.contains("weight_kg") && headers.contains("trend_kg")
        let isHappyScale = headers.contains("moving_average")
            || headers.contains("moving average")
            || headers.contains("moving_avg")
            || headers.contains("weight")

        let formatName: String
        let sourceTag: String
        if isFasty {
            formatName = "Fasty CSV"
            sourceTag = "csv_fasty"
        } else if isTrendScale {
            formatName = "TrendScale CSV"
            sourceTag = "csv_trendscale"
        } else if isHappyScale {
            formatName = "Happy Scale CSV"
            sourceTag = "csv_happyscale"
        } else {
            formatName = "Generic Weight CSV"
            sourceTag = "csv_import"
        }

        // Resolve column indices
        let weightColIdx = headers.firstIndex(where: {
            $0 == "weight_in_kg" || $0 == "weight_kg" || $0 == "weight" || $0.hasPrefix("weight")
        })
        let dateColIdx = headers.firstIndex(where: {
            $0 == "date" || $0 == "timestamp" || $0 == "datetime" || $0.contains("date")
        })
        let noteColIdx = headers.firstIndex(where: {
            $0 == "note" || $0 == "notes" || $0 == "comment" || $0 == "memo"
        })
        let healthIdColIdx = headers.firstIndex(where: {
            $0 == "apple_health_id" || $0 == "healthkit_id" || $0 == "uuid"
        })

        guard let wIdx = weightColIdx, let dIdx = dateColIdx else {
            return (formatName, [], max(0, rawLines.count - 1))
        }

        // Determine unit from column header
        let weightHeader = headers[wIdx]
        let fileUnit: WeightUnit
        if weightHeader.contains("kg") || isFasty || isTrendScale {
            fileUnit = .kg
        } else if weightHeader.contains("lb") || weightHeader.contains("pound") {
            fileUnit = .lbs
        } else if weightHeader.contains("st") {
            fileUnit = .st
        } else {
            // Happy Scale exports without explicit unit header typically match user's active unit
            fileUnit = fallbackUnit == .st ? .lbs : fallbackUnit
        }

        var rows: [CSVImportRow] = []
        var invalidCount = 0

        for line in rawLines.dropFirst() {
            let cols = splitCSVLine(line)
            guard wIdx < cols.count, dIdx < cols.count else {
                invalidCount += 1
                continue
            }

            let rawWeightStr = cols[wIdx]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")
            let rawDateStr = cols[dIdx].trimmingCharacters(in: .whitespacesAndNewlines)

            guard let numericWeight = Double(rawWeightStr), numericWeight > 10.0,
                  let parsedDate = parseFlexibleDate(rawDateStr) else {
                invalidCount += 1
                continue
            }

            let weightKg = fileUnit.toKg(numericWeight)
            guard weightKg >= 15.0 && weightKg <= 450.0 else {
                invalidCount += 1
                continue
            }

            let note = (noteColIdx != nil && noteColIdx! < cols.count)
                ? cols[noteColIdx!].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let rawHealthId = (healthIdColIdx != nil && healthIdColIdx! < cols.count)
                ? cols[healthIdColIdx!].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let healthId = rawHealthId.isEmpty ? nil : rawHealthId

            rows.append(CSVImportRow(
                date: parsedDate,
                weightKg: weightKg,
                note: note,
                appleHealthId: healthId,
                source: sourceTag
            ))
        }

        return (formatName, rows, invalidCount)
    }

    /// Deduplicates parsed rows against existing entries using Apple Health ID or ±60s timestamp matching in O(N log N).
    static func deduplicate(
        rows: [CSVImportRow],
        existingEntries: [WeightEntry]
    ) -> (uniqueRows: [CSVImportRow], skippedDuplicates: Int) {
        var existingHealthIds = Set(existingEntries.compactMap(\.appleHealthId).filter { !$0.isEmpty })
        var sortedTimestamps = existingEntries.map { $0.date.timeIntervalSince1970 }.sorted()

        func lowerBound(for target: TimeInterval) -> Int {
            var low = 0
            var high = sortedTimestamps.count
            while low < high {
                let mid = (low + high) / 2
                if sortedTimestamps[mid] < target {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            return low
        }

        var unique: [CSVImportRow] = []
        var skipped = 0

        for row in rows {
            if let hid = row.appleHealthId, existingHealthIds.contains(hid) {
                skipped += 1
                continue
            }

            let ts = row.date.timeIntervalSince1970
            let idx = lowerBound(for: ts - 60.0)
            let hasTimestampCollision = idx < sortedTimestamps.count && sortedTimestamps[idx] <= ts + 60.0
            if hasTimestampCollision {
                skipped += 1
                continue
            }

            unique.append(row)
            let insertAt = lowerBound(for: ts)
            sortedTimestamps.insert(ts, at: insertAt)
            if let hid = row.appleHealthId {
                existingHealthIds.insert(hid)
            }
        }

        return (unique, skipped)
    }

    // MARK: CSV Line & Flexible Date Parsing

    private static func splitCSVLine(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        var chars = line.makeIterator()

        while let ch = chars.next() {
            if ch == "\"" {
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                result.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        result.append(current)
        return result
    }

    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let fallbackFormatters: [DateFormatter] = {
        let formats = [
            "yyyy-MM-dd HH:mm:ss Z",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
            "MM/dd/yyyy HH:mm:ss",
            "MM/dd/yyyy HH:mm",
            "MM/dd/yyyy",
            "M/d/yyyy",
            "dd/MM/yyyy HH:mm",
            "dd/MM/yyyy",
            "MMM d, yyyy"
        ]
        return formats.map { fmt in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = fmt
            return df
        }
    }()

    private static func parseFlexibleDate(_ raw: String) -> Date? {
        if let d = isoWithFractional.date(from: raw) { return d }
        if let d = isoStandard.date(from: raw) { return d }
        for df in fallbackFormatters {
            if let d = df.date(from: raw) { return d }
        }
        if let unix = Double(raw), unix > 946684800 { // > year 2000
            let seconds = unix > 10_000_000_000 ? unix / 1000.0 : unix
            return Date(timeIntervalSince1970: seconds)
        }
        return nil
    }

    // MARK: Shared File Importer Handler

    static func importFromFileResult(
        _ result: Result<[URL], Error>,
        into profile: UserProfile,
        context: ModelContext
    ) -> (title: String, message: String)? {
        switch result {
        case .failure(let error):
            return ("Import Failed", error.localizedDescription)

        case .success(let urls):
            guard let url = urls.first else { return nil }
            let didStartAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccess { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let rawText = try String(contentsOf: url, encoding: .utf8)
                let parsed = parseCSV(rawText, fallbackUnit: profile.weightUnit)
                let dedup = deduplicate(rows: parsed.rows, existingEntries: profile.entries ?? [])

                var profileEntries = profile.entries ?? []
                for row in dedup.uniqueRows {
                    let entry = WeightEntry(
                        weightKg: row.weightKg,
                        date: row.date,
                        note: row.note,
                        appleHealthId: row.appleHealthId,
                        source: row.source,
                        profile: profile
                    )
                    context.insert(entry)
                    profileEntries.append(entry)
                }
                profile.entries = profileEntries
                try context.save()
                WidgetSnapshotSync.publish(for: profile)

                return (
                    "Import Complete (\(parsed.formatName))",
                    "Imported \(dedup.uniqueRows.count) weigh-in(s). Skipped \(dedup.skippedDuplicates) duplicate(s) and \(parsed.invalidCount) unrecognized row(s)."
                )
            } catch {
                return ("Could Not Read File", error.localizedDescription)
            }
        }
    }
}
