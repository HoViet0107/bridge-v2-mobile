import Foundation
import SwiftUI
import UIKit

// MARK: - Style 3B Structured Message Models & O(1) Frame Cache

struct Style3BVerdictBadge: Equatable {
    let rawLabel: String      // e.g. "PASS", "APPROVE", "REVISE", "BLOCKED", "FAIL"
    let displayText: String   // e.g. "PASS", "APPROVE", "REVISE"
    let iconName: String      // e.g. "checkmark", "arrow.clockwise", "exclamationmark.triangle"
    let tone: String          // "green" | "amber" | "red" | "blue"
    let trailingNote: String  // Optional note after "VERDICT: REVISE — <note>"
}

struct Style3BMetricChip: Identifiable, Equatable {
    let id: String
    let label: String
    let tone: String // "green" | "blue" | "amber" | "gray"
}

struct Style3BFileEntry: Identifiable, Equatable {
    let id: String
    let fileName: String
    let relativeFolder: String
    let fullDisplayPath: String
    let lineAnchor: String       // e.g. "L34–228" or ""
    let fullHash: String         // 64-char SHA-256 or full hash token if present
    let shortHash: String        // e.g. "358c3a..83fe6"
    let note: String             // e.g. "không đổi" or extra inline note
    let isVerifiedHash: Bool
}

enum Style3BContentBlock: Identifiable, Equatable {
    case sectionHeading(id: String, level: Int, text: String)
    case paragraph(id: String, text: String)
    case bulletItem(id: String, marker: String, indent: Int, text: String)
    case codeBlock(id: String, language: String, code: String)
    case fileTable(id: String, title: String?, entries: [Style3BFileEntry])
    case markdownTable(id: String, headers: [String], rows: [[String]])
    case conclusionCallout(id: String, label: String, body: String, tone: String)

    var id: String {
        switch self {
        case .sectionHeading(let id, _, _),
             .paragraph(let id, _),
             .bulletItem(let id, _, _, _),
             .codeBlock(let id, _, _),
             .fileTable(let id, _, _),
             .markdownTable(let id, _, _),
             .conclusionCallout(let id, _, _, _):
            return id
        }
    }
}

struct ParsedMessage3B: Equatable {
    let headlineTitle: String?
    let verdict: Style3BVerdictBadge?
    let metrics: [Style3BMetricChip]
    let blocks: [Style3BContentBlock]
}

private final class CachedParsedMessage3BBox: NSObject {
    let value: ParsedMessage3B
    init(_ value: ParsedMessage3B) {
        self.value = value
    }
}

enum Style3BMessageParser {
    private static let cache: NSCache<NSString, CachedParsedMessage3BBox> = {
        let c = NSCache<NSString, CachedParsedMessage3BBox>()
        c.countLimit = 320
        return c
    }()

    // Precompiled regular expressions (initialized once for 0ms regex compile overhead)
    private static let verdictRegex = try! NSRegularExpression(
        pattern: #"(?im)^\s*(?:[-*•]\s*)?(?:\*\*|`)?VERDICT(?:\*\*|`)?\s*:\s*\**`?([A-Z_]+)`?\**(?:\s*[—–\-:]\s*(.+))?\s*$"#
    )
    private static let markdownFileLinkRegex = try! NSRegularExpression(
        pattern: #"\[([^\]]+)\]\((file:///[^\)\s]+)\)"#
    )
    private static let sha256HexRegex = try! NSRegularExpression(
        pattern: #"\b([0-9a-fA-F]{40,64})\b"#
    )
    private static let shortHexDotsRegex = try! NSRegularExpression(
        pattern: #"\b([0-9a-fA-F]{6,16}\.\.[0-9a-fA-F]{4,16})\b"#
    )
    private static let plainPathWithHashRegex = try! NSRegularExpression(
        pattern: #"^\s*[-*•]?\s*`?([A-Za-z0-9_.\-/\\]+\.[A-Za-z0-9]{1,8})`?\s*:\s*`?([0-9a-fA-F]{40,64})`?(.*)$"#
    )
    private static let ratioMetricRegex = try! NSRegularExpression(
        pattern: #"`?(\d+)\s*/\s*(\d+)`?\s*(tệp(?:\s+CPU(?:\s+baseline)?)?|nhị\s+phân(?:\s+`?PE32\+`?)?|keyFiles|passed|bước)"#,
        options: [.caseInsensitive]
    )

    static func parse(
        messageUid: String,
        rawText: String,
        workspacePath: String,
        isStreaming: Bool
    ) -> ParsedMessage3B {
        let cacheKey = "\(messageUid)|\(rawText.count)|\(rawText.hashValue)|\(workspacePath)" as NSString
        if !isStreaming, let hit = cache.object(forKey: cacheKey) {
            return hit.value
        }

        let parsed = buildParsed(rawText: rawText, workspacePath: workspacePath)
        if !isStreaming {
            cache.setObject(CachedParsedMessage3BBox(parsed), forKey: cacheKey)
        }
        return parsed
    }

    // MARK: - Core Parser

    private static func buildParsed(rawText: String, workspacePath: String) -> ParsedMessage3B {
        let normalized = rawText.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var verdict: Style3BVerdictBadge? = nil
        var headlineTitle: String? = nil
        var blocks: [Style3BContentBlock] = []
        var pendingTableFiles: [Style3BFileEntry] = []
        var pendingMarkdownTableRows: [[String]] = []
        var inlineCitedFiles: [Style3BFileEntry] = []
        var seenTableFullPaths = Set<String>()
        var conclusionBlocks: [Style3BContentBlock] = []

        var inCodeFence = false
        var codeFenceLang = ""
        var codeFenceLines: [String] = []
        var blockIndex = 0
        var fileOrdinal = 0

        func nextId(_ prefix: String) -> String {
            blockIndex += 1
            return "\(prefix)_\(blockIndex)"
        }

        func nextFileOrdinal() -> Int {
            fileOrdinal += 1
            return fileOrdinal
        }

        func flushPendingFileTable() {
            guard !pendingTableFiles.isEmpty else { return }
            blocks.append(.fileTable(id: nextId("ft"), title: nil, entries: pendingTableFiles))
            pendingTableFiles.removeAll(keepingCapacity: true)
        }

        func isMarkdownSeparatorRow(_ cells: [String]) -> Bool {
            guard !cells.isEmpty else { return false }
            return cells.allSatisfy { cell in
                let c = cell.trimmingCharacters(in: .whitespaces)
                guard !c.isEmpty else { return false }
                let allowed = CharacterSet(charactersIn: "-:")
                return c.unicodeScalars.allSatisfy { allowed.contains($0) } && c.contains("-")
            }
        }

        func splitMarkdownPipeRow(_ trimmedLine: String) -> [String]? {
            guard trimmedLine.contains("|") else { return nil }
            var body = trimmedLine
            if body.hasPrefix("|") { body = String(body.dropFirst()) }
            if body.hasSuffix("|") { body = String(body.dropLast()) }
            let cells = body.split(separator: "|", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            guard cells.count >= 2 else { return nil }
            return cells
        }

        func flushPendingMarkdownTable() {
            guard !pendingMarkdownTableRows.isEmpty else { return }
            if pendingMarkdownTableRows.count >= 2 && isMarkdownSeparatorRow(pendingMarkdownTableRows[1]) {
                let rawHeaders = pendingMarkdownTableRows[0]
                let headers = rawHeaders.map {
                    cleanInlineFileLinksAndFormatting($0, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles)
                }
                let dataRows = pendingMarkdownTableRows.dropFirst(2).map { row in
                    row.map {
                        cleanInlineFileLinksAndFormatting($0, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles)
                    }
                }
                blocks.append(.markdownTable(id: nextId("mdt"), headers: headers, rows: Array(dataRows)))
            } else {
                for rawCells in pendingMarkdownTableRows {
                    let joined = rawCells.joined(separator: " | ")
                    let cleaned = cleanInlineFileLinksAndFormatting(joined, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles)
                    blocks.append(.paragraph(id: nextId("p"), text: cleaned))
                }
            }
            pendingMarkdownTableRows.removeAll(keepingCapacity: true)
        }

        // Pre-combine wrapped markdown links `[name](file:///...` split across soft linebreaks if any
        var mergedLines: [String] = []
        var idx = 0
        while idx < lines.count {
            var cur = lines[idx]
            while !cur.trimmingCharacters(in: .whitespaces).hasPrefix("```"),
                  hasUnclosedMarkdownFileLink(cur),
                  idx + 1 < lines.count {
                idx += 1
                cur += lines[idx].trimmingCharacters(in: .whitespaces)
            }
            mergedLines.append(cur)
            idx += 1
        }

        for rawLine in mergedLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            // 1. Fenced Code Blocks (```...```)
            if trimmed.hasPrefix("```") {
                flushPendingFileTable()
                flushPendingMarkdownTable()
                if inCodeFence {
                    blocks.append(.codeBlock(
                        id: nextId("code"),
                        language: codeFenceLang,
                        code: codeFenceLines.joined(separator: "\n")
                    ))
                    codeFenceLines.removeAll()
                    codeFenceLang = ""
                    inCodeFence = false
                } else {
                    inCodeFence = true
                    codeFenceLang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
                continue
            }

            if inCodeFence {
                codeFenceLines.append(rawLine)
                continue
            }

            if trimmed.isEmpty {
                flushPendingFileTable()
                flushPendingMarkdownTable()
                continue
            }

            // Pipe Markdown Table (`| col1 | col2 |`)
            if let tableCells = splitMarkdownPipeRow(trimmed) {
                flushPendingFileTable()
                pendingMarkdownTableRows.append(tableCells)
                continue
            }
            flushPendingMarkdownTable()

            // Horizontal rule (`---`)
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushPendingFileTable()
                continue
            }

            // 2. Verdict Line (`VERDICT: PASS / APPROVE / REVISE / BLOCKED / FAIL`)
            if let v = matchVerdictLine(trimmed) {
                flushPendingFileTable()
                verdict = v
                if !v.trailingNote.isEmpty {
                    conclusionBlocks.append(.conclusionCallout(
                        id: nextId("verdict_note"),
                        label: "Yêu cầu từ \(v.displayText):",
                        body: cleanInlineFileLinksAndFormatting(v.trailingNote, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles),
                        tone: v.tone
                    ))
                }
                continue
            }

            // 3. Dedicated File + Hash (or Standalone File Bullet) Row
            if let fileEntry = tryParseDedicatedFileRow(rawLine, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal) {
                pendingTableFiles.append(fileEntry)
                seenTableFullPaths.insert(fileEntry.fullDisplayPath.lowercased())
                continue
            }

            // 4. Headings (`#`, `##`, `###`, `####`)
            if let (level, headingBody) = matchHeading(trimmed) {
                flushPendingFileTable()
                let cleanHeading = cleanHeadingText(headingBody, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles)
                if headlineTitle == nil && blocks.isEmpty && pendingTableFiles.isEmpty && level <= 3 {
                    headlineTitle = cleanHeading
                } else {
                    blocks.append(.sectionHeading(id: nextId("h"), level: level, text: cleanHeading))
                }
                continue
            }

            // 5. Conclusion / Takeaway Callout (`- **Kết luận**: ...` or `Kết luận: ...`)
            if let (callLabel, callBody, callTone) = matchConclusionCallout(trimmed) {
                flushPendingFileTable()
                let cleanedBody = cleanInlineFileLinksAndFormatting(callBody, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles)
                conclusionBlocks.append(.conclusionCallout(
                    id: nextId("conc"),
                    label: callLabel,
                    body: cleanedBody,
                    tone: callTone
                ))
                continue
            }

            // 6. Bullet or Numbered List Item
            if let (marker, indent, itemBody) = matchListItem(rawLine) {
                flushPendingFileTable()
                let cleanedItem = cleanInlineFileLinksAndFormatting(itemBody, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles)
                blocks.append(.bulletItem(id: nextId("li"), marker: marker, indent: indent, text: cleanedItem))
                continue
            }

            // 7. Regular Paragraph
            flushPendingFileTable()
            let cleanedPara = cleanInlineFileLinksAndFormatting(trimmed, workspacePath: workspacePath, nextOrdinal: nextFileOrdinal, collectInto: &inlineCitedFiles)
            blocks.append(.paragraph(id: nextId("p"), text: cleanedPara))
        }

        if inCodeFence && !codeFenceLines.isEmpty {
            blocks.append(.codeBlock(
                id: nextId("code_tail"),
                language: codeFenceLang,
                code: codeFenceLines.joined(separator: "\n")
            ))
        }
        flushPendingFileTable()
        flushPendingMarkdownTable()

        // Any inline `file:///` links cited inside prose that weren't already in a dedicated file table
        // get grouped into a compact Style 3B 2-column reference table so the user can always see their folder & tap for full path!
        var uniqueInlineFiles: [Style3BFileEntry] = []
        for entry in inlineCitedFiles {
            let key = (entry.fullDisplayPath + "#" + entry.lineAnchor).lowercased()
            if !seenTableFullPaths.contains(entry.fullDisplayPath.lowercased()) && !seenTableFullPaths.contains(key) {
                seenTableFullPaths.insert(key)
                uniqueInlineFiles.append(entry)
            }
        }
        if !uniqueInlineFiles.isEmpty {
            blocks.append(.fileTable(
                id: nextId("ft_refs"),
                title: "Tệp dẫn chiếu trong nội dung (\(uniqueInlineFiles.count))",
                entries: uniqueInlineFiles
            ))
        }

        // Place conclusion callouts cleanly at the bottom of the dashboard card (matching Style 3B mockup!)
        blocks.append(contentsOf: conclusionBlocks)

        let metrics = extractMetrics(from: normalized, verdict: verdict)

        return ParsedMessage3B(
            headlineTitle: headlineTitle,
            verdict: verdict,
            metrics: metrics,
            blocks: blocks
        )
    }

    // MARK: - Line Matchers & Path Normalizers

    private static func hasUnclosedMarkdownFileLink(_ line: String) -> Bool {
        guard let openRange = line.range(of: "](file:///", options: .backwards) else {
            return false
        }
        let tail = line[openRange.upperBound...]
        return !tail.contains(")")
    }

    private static func matchVerdictLine(_ trimmed: String) -> Style3BVerdictBadge? {
        let ns = trimmed as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let m = verdictRegex.firstMatch(in: trimmed, options: [], range: range),
              m.range(at: 1).location != NSNotFound else {
            return nil
        }
        let code = ns.substring(with: m.range(at: 1)).uppercased()
        let note: String
        if m.range(at: 2).location != NSNotFound {
            note = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            note = ""
        }

        switch code {
        case "PASS", "PASSED":
            return Style3BVerdictBadge(rawLabel: code, displayText: "PASS", iconName: "checkmark", tone: "green", trailingNote: note)
        case "APPROVE", "APPROVED":
            return Style3BVerdictBadge(rawLabel: code, displayText: "APPROVE", iconName: "checkmark", tone: "green", trailingNote: note)
        case "REVISE", "CHANGES_REQUESTED":
            return Style3BVerdictBadge(rawLabel: code, displayText: "REVISE", iconName: "arrow.clockwise", tone: "amber", trailingNote: note)
        case "BLOCKED":
            return Style3BVerdictBadge(rawLabel: code, displayText: "BLOCKED", iconName: "hand.raised.fill", tone: "red", trailingNote: note)
        case "FAIL", "FAILED", "REJECT", "REJECTED":
            return Style3BVerdictBadge(rawLabel: code, displayText: code, iconName: "xmark", tone: "red", trailingNote: note)
        default:
            return Style3BVerdictBadge(rawLabel: code, displayText: code, iconName: "checkmark.circle", tone: "blue", trailingNote: note)
        }
    }

    private static func matchHeading(_ trimmed: String) -> (Int, String)? {
        var hashes = 0
        for ch in trimmed {
            if ch == "#" { hashes += 1 } else { break }
        }
        guard (1...4).contains(hashes) else { return nil }
        let rest = trimmed.dropFirst(hashes).trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return nil }
        return (hashes, rest)
    }

    private static func cleanHeadingText(
        _ raw: String,
        workspacePath: String,
        nextOrdinal: () -> Int,
        collectInto cited: inout [Style3BFileEntry]
    ) -> String {
        let s = cleanInlineFileLinksAndFormatting(raw, workspacePath: workspacePath, nextOrdinal: nextOrdinal, collectInto: &cited)
        return s
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func matchConclusionCallout(_ trimmed: String) -> (String, String, String)? {
        var working = trimmed
        if working.hasPrefix("- ") || working.hasPrefix("* ") || working.hasPrefix("• ") {
            working = String(working.dropFirst(2)).trimmingCharacters(in: .whitespaces)
        }
        let prefixes: [(match: String, label: String, tone: String)] = [
            ("**Kết luận**:", "Kết luận:", "green"),
            ("**Kết luận:**", "Kết luận:", "green"),
            ("Kết luận:", "Kết luận:", "green"),
            ("**Tóm tắt**:", "Tóm tắt:", "green"),
            ("**Tóm tắt:**", "Tóm tắt:", "green"),
            ("**Hành động cần quyết định**:", "Cần quyết định:", "amber"),
            ("**Hành động cần quyết định:**", "Cần quyết định:", "amber"),
            ("Hành động cần quyết định:", "Cần quyết định:", "amber")
        ]
        for p in prefixes {
            if working.lowercased().hasPrefix(p.match.lowercased()) {
                let body = String(working.dropFirst(p.match.count)).trimmingCharacters(in: .whitespaces)
                if !body.isEmpty {
                    return (p.label, body, p.tone)
                }
            }
        }
        return nil
    }

    private static func matchListItem(_ rawLine: String) -> (String, Int, String)? {
        let leadingSpaces = rawLine.prefix(while: { $0 == " " || $0 == "\t" }).count
        let indent = min(2, leadingSpaces / 2)
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
            let body = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            return ("•", indent, body)
        }

        // Numbered item (`1. ...`, `2) ...`)
        var digits = ""
        for ch in trimmed {
            if ch.isNumber {
                digits.append(ch)
            } else {
                break
            }
        }
        if !digits.isEmpty && digits.count <= 2 {
            let afterDigits = trimmed.dropFirst(digits.count)
            if afterDigits.hasPrefix(". ") || afterDigits.hasPrefix(") ") {
                let body = String(afterDigits.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                return ("\(digits).", indent, body)
            }
        }
        return nil
    }

    /// Detects bullet/lines dedicated primarily to a single file + SHA-256 hash (or standalone `[file](file:///...)` entry).
    private static func tryParseDedicatedFileRow(
        _ rawLine: String,
        workspacePath: String,
        nextOrdinal: () -> Int
    ) -> Style3BFileEntry? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        let ns = trimmed as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // Case A: Line contains exactly 1 `[label](file:///...)` link AND is primarily a file bullet (not a long prose paragraph)
        let linkMatches = markdownFileLinkRegex.matches(in: trimmed, options: [], range: fullRange)
        if linkMatches.count == 1 {
            let m = linkMatches[0]
            let beforeLink = ns.substring(to: m.range.location)
                .trimmingCharacters(in: CharacterSet(charactersIn: " \t-*•`"))
            let afterLink = ns.substring(from: m.range.location + m.range.length)
                .trimmingCharacters(in: .whitespaces)

            // Dedicated file row if `beforeLink` is empty (e.g. `- [file](file:///...): \`hash\``)
            if beforeLink.isEmpty {
                let linkUri = ns.substring(with: m.range(at: 2))
                let (fullHash, shortHash) = extractHashes(from: afterLink)
                let cleanedAfter = stripHashesAndPunctuation(from: afterLink)
                // Keep in table if it has a hash OR short metadata note (<= 68 chars)
                if !fullHash.isEmpty || !shortHash.isEmpty || cleanedAfter.count <= 68 {
                    return buildFileEntry(
                        ordinal: nextOrdinal(),
                        rawUriOrPath: linkUri,
                        workspacePath: workspacePath,
                        fullHash: fullHash,
                        shortHash: shortHash,
                        note: cleanedAfter
                    )
                }
            }
        }

        // Case B: Plain path + 40..64 hex SHA-256 (`- v2-mobile-ios\BridgeMobile\Core\Models.swift: D1F8BC...`)
        if let pm = plainPathWithHashRegex.firstMatch(in: trimmed, options: [], range: fullRange),
           pm.range(at: 1).location != NSNotFound,
           pm.range(at: 2).location != NSNotFound {
            let rawPath = ns.substring(with: pm.range(at: 1))
            let hash = ns.substring(with: pm.range(at: 2)).lowercased()
            let tail = pm.range(at: 3).location != NSNotFound ? ns.substring(with: pm.range(at: 3)) : ""
            let note = stripHashesAndPunctuation(from: tail)
            return buildFileEntry(
                ordinal: nextOrdinal(),
                rawUriOrPath: rawPath,
                workspacePath: workspacePath,
                fullHash: hash,
                shortHash: abbreviateHash(hash),
                note: note
            )
        }

        return nil
    }

    private static func extractHashes(from text: String) -> (full: String, short: String) {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        var full = ""
        var short = ""

        if let m = sha256HexRegex.firstMatch(in: text, options: [], range: range) {
            full = ns.substring(with: m.range(at: 1)).lowercased()
            short = abbreviateHash(full)
        }
        if short.isEmpty, let sm = shortHexDotsRegex.firstMatch(in: text, options: [], range: range) {
            let rawShort = ns.substring(with: sm.range(at: 1)).lowercased()
            short = abbreviateDotsToken(rawShort)
            if full.isEmpty {
                full = rawShort
            }
        }
        return (full, short)
    }

    private static func abbreviateHash(_ hex: String) -> String {
        guard hex.count > 13 else { return hex }
        let pre = hex.prefix(6)
        let suf = hex.suffix(5)
        return "\(pre)..\(suf)"
    }

    private static func abbreviateDotsToken(_ tok: String) -> String {
        let parts = tok.components(separatedBy: "..")
        guard parts.count == 2 else { return tok }
        let pre = parts[0].prefix(6)
        let suf = parts[1].suffix(5)
        return "\(pre)..\(suf)"
    }

    private static func stripHashesAndPunctuation(from tail: String) -> String {
        var s = tail
        let ns = s as NSString
        let fullMatches = sha256HexRegex.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length))
        for m in fullMatches.reversed() {
            if let r = Range(m.range, in: s) {
                s.removeSubrange(r)
            }
        }
        let ns2 = s as NSString
        let shortMatches = shortHexDotsRegex.matches(in: s, options: [], range: NSRange(location: 0, length: ns2.length))
        for m in shortMatches.reversed() {
            if let r = Range(m.range, in: s) {
                s.removeSubrange(r)
            }
        }
        s = s.replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "()", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \t:—–-(),;"))
        return s
    }

    private static func buildFileEntry(
        ordinal: Int,
        rawUriOrPath: String,
        workspacePath: String,
        fullHash: String,
        shortHash: String,
        note: String
    ) -> Style3BFileEntry {
        // 1. Separate `#L10-L20` or `:120` anchor if present
        var pathPart = rawUriOrPath.trimmingCharacters(in: .whitespacesAndNewlines)
        var lineAnchor = ""
        if let hashIdx = pathPart.firstIndex(of: "#") {
            let frag = String(pathPart[pathPart.index(after: hashIdx)...])
            pathPart = String(pathPart[..<hashIdx])
            lineAnchor = frag.replacingOccurrences(of: "-L", with: "–")
        }

        // 2. Decode `file:///C:/...` into clean OS path
        if pathPart.lowercased().hasPrefix("file:///") {
            pathPart = String(pathPart.dropFirst(8))
            pathPart = pathPart.removingPercentEncoding ?? pathPart
        } else if pathPart.lowercased().hasPrefix("file://") {
            pathPart = String(pathPart.dropFirst(7))
            pathPart = pathPart.removingPercentEncoding ?? pathPart
        }

        let forwardPath = pathPart.replacingOccurrences(of: "\\", with: "/")
        let wsForward = workspacePath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        // Determine full display path (Windows backslashes if drive-letter path)
        let isWindowsDrive = forwardPath.count >= 2 && forwardPath[forwardPath.index(forwardPath.startIndex, offsetBy: 1)] == ":"
        let fullDisplayPath: String
        if isWindowsDrive {
            fullDisplayPath = forwardPath.replacingOccurrences(of: "/", with: "\\")
        } else if !wsForward.isEmpty && !forwardPath.hasPrefix("/") {
            let joined = "\(wsForward)/\(forwardPath)"
            fullDisplayPath = joined.contains(":") ? joined.replacingOccurrences(of: "/", with: "\\") : joined
        } else {
            fullDisplayPath = forwardPath
        }

        // 3. Extract basename & workspace-relative directory (`scripts/`, `.future/.../pack/`, etc.)
        let comps = forwardPath.split(separator: "/").map(String.init)
        let fileName = comps.last ?? forwardPath

        var relPath = forwardPath
        if !wsForward.isEmpty && forwardPath.lowercased().hasPrefix(wsForward.lowercased() + "/") {
            relPath = String(forwardPath.dropFirst(wsForward.count + 1))
        } else if let markerRange = forwardPath.range(of: "/.future/", options: .caseInsensitive) {
            relPath = String(forwardPath[markerRange.lowerBound...].dropFirst())
        } else if let srcRange = forwardPath.range(of: "/src/", options: .caseInsensitive) {
            relPath = String(forwardPath[srcRange.lowerBound...].dropFirst())
        } else if let docsRange = forwardPath.range(of: "/docs/", options: .caseInsensitive) {
            relPath = String(forwardPath[docsRange.lowerBound...].dropFirst())
        } else if let scriptsRange = forwardPath.range(of: "/scripts/", options: .caseInsensitive) {
            relPath = String(forwardPath[scriptsRange.lowerBound...].dropFirst())
        }

        let relComps = relPath.split(separator: "/").map(String.init)
        let relativeFolder: String
        if relComps.count <= 1 {
            relativeFolder = "./"
        } else {
            relativeFolder = relComps.dropLast().joined(separator: "/") + "/"
        }

        let idSeed = "f_\(ordinal)_\(fullDisplayPath)_\(lineAnchor)"
        return Style3BFileEntry(
            id: idSeed,
            fileName: fileName,
            relativeFolder: relativeFolder,
            fullDisplayPath: fullDisplayPath,
            lineAnchor: lineAnchor,
            fullHash: fullHash,
            shortHash: shortHash,
            note: note,
            isVerifiedHash: !fullHash.isEmpty || !shortHash.isEmpty
        )
    }

    /// Replaces ugly `[name](file:///C:/Users/...)` links inside prose with clean inline `` `name` `` tokens
    /// while collecting the full path into `cited` so the user can inspect it in the 2-column reference table.
    private static func cleanInlineFileLinksAndFormatting(
        _ text: String,
        workspacePath: String,
        nextOrdinal: () -> Int,
        collectInto cited: inout [Style3BFileEntry]
    ) -> String {
        var result = text
        let ns = result as NSString
        let matches = markdownFileLinkRegex.matches(in: result, options: [], range: NSRange(location: 0, length: ns.length))
        if !matches.isEmpty {
            var batch: [Style3BFileEntry] = []
            for m in matches.reversed() {
                let label = ns.substring(with: m.range(at: 1))
                let uri = ns.substring(with: m.range(at: 2))
                let entry = buildFileEntry(
                    ordinal: nextOrdinal(),
                    rawUriOrPath: uri,
                    workspacePath: workspacePath,
                    fullHash: "",
                    shortHash: "",
                    note: ""
                )
                batch.insert(entry, at: 0)
                let cleanLabel = entry.lineAnchor.isEmpty ? "`\(entry.fileName)`" : "`\(entry.fileName) (\(entry.lineAnchor))`"
                let replacement = label.count <= 42 ? "`\(label)`" : cleanLabel
                if let swiftRange = Range(m.range, in: result) {
                    result.replaceSubrange(swiftRange, with: replacement)
                }
            }
            cited.append(contentsOf: batch)
        }

        // Also shorten any bare `64-char SHA-256` inside running prose paragraphs into `123456..abcdef` so lines never wrap 3 times
        let nsHex = result as NSString
        let hexMatches = sha256HexRegex.matches(in: result, options: [], range: NSRange(location: 0, length: nsHex.length))
        for m in hexMatches.reversed() {
            let fullHex = nsHex.substring(with: m.range(at: 1))
            if fullHex.count >= 48, let r = Range(m.range(at: 1), in: result) {
                result.replaceSubrange(r, with: abbreviateHash(fullHex.lowercased()))
            }
        }
        return result
    }

    // MARK: - Metric Chips Extractor (`55/55 tệp đạt`, `17/17 PE32+`, `0 tệp lệch`, etc.)

    private static func extractMetrics(from text: String, verdict: Style3BVerdictBadge?) -> [Style3BMetricChip] {
        var chips: [Style3BMetricChip] = []
        var seen = Set<String>()

        func addChip(_ label: String, tone: String) {
            let key = label.lowercased()
            guard !seen.contains(key), chips.count < 4 else { return }
            seen.insert(key)
            chips.append(Style3BMetricChip(id: key, label: label, tone: tone))
        }

        let ns = text as NSString
        let matches = ratioMetricRegex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        for m in matches {
            let lhs = ns.substring(with: m.range(at: 1))
            let rhs = ns.substring(with: m.range(at: 2))
            let rawUnit = ns.substring(with: m.range(at: 3))
                .replacingOccurrences(of: "`", with: "")
                .trimmingCharacters(in: .whitespaces)
            let isFullMatch = (lhs == rhs)
            if rawUnit.lowercased().contains("pe32+") {
                addChip("\(lhs)/\(rhs) PE32+", tone: isFullMatch ? "blue" : "amber")
            } else if rawUnit.lowercased().contains("cpu") {
                addChip("\(lhs)/\(rhs) CPU baseline", tone: isFullMatch ? "green" : "amber")
            } else if rawUnit.lowercased().contains("tệp") {
                addChip("\(lhs)/\(rhs) tệp đạt", tone: isFullMatch ? "green" : "amber")
            } else if rawUnit.lowercased().contains("keyfiles") {
                addChip("\(lhs)/\(rhs) keyFiles", tone: isFullMatch ? "blue" : "amber")
            } else {
                addChip("\(lhs)/\(rhs) \(rawUnit)", tone: isFullMatch ? "green" : "amber")
            }
        }

        if text.contains("changed_targets=0") || text.contains("changed_targets = 0") {
            addChip("0 tệp lệch", tone: "green")
        }
        if let passMatch = try? NSRegularExpression(pattern: #"\b(\d+)\s+passed;\s*0\s+failed\b"#, options: .caseInsensitive)
            .firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
           passMatch.range(at: 1).location != NSNotFound {
            let n = ns.substring(with: passMatch.range(at: 1))
            addChip("\(n)/\(n) tests pass", tone: "green")
        }

        // Only surface metric chips when the message is a structured report / technical message
        if chips.count == 1 && verdict == nil && !text.contains("###") && !text.contains("file:///") {
            return []
        }
        return chips
    }
}

// MARK: - Rich Inline Markdown Formatter (`**bold**` + `` `code` `` -> Native SwiftUI `AttributedString`)

enum Style3BInlineMarkdown {
    static func render(_ text: String, baseColor: UIColor) -> AttributedString {
        var out = AttributedString()
        let chars = Array(text)
        var i = 0
        var plainBuffer = ""

        func flushPlain() {
            guard !plainBuffer.isEmpty else { return }
            var chunk = AttributedString(plainBuffer)
            chunk.font = .system(size: 13.5)
            chunk.foregroundColor = Color(uiColor: baseColor)
            out.append(chunk)
            plainBuffer.removeAll(keepingCapacity: true)
        }

        while i < chars.count {
            // 1. Inline code `` `...` ``
            if chars[i] == "`" {
                if let closeIdx = chars[(i + 1)...].firstIndex(of: "`"), closeIdx > i + 1 {
                    flushPlain()
                    let codeStr = String(chars[(i + 1)..<closeIdx])
                    var codeAttr = AttributedString(codeStr)
                    codeAttr.font = .system(size: 12.5, weight: .medium, design: .monospaced)
                    codeAttr.foregroundColor = BridgeTheme.primaryBlue
                    codeAttr.backgroundColor = BridgeTheme.bgSubtle
                    out.append(codeAttr)
                    i = closeIdx + 1
                    continue
                }
            }

            // 2. Bold `**...**`
            if i + 1 < chars.count && chars[i] == "*" && chars[i + 1] == "*" {
                var closePos: Int? = nil
                var j = i + 2
                while j + 1 < chars.count {
                    if chars[j] == "*" && chars[j + 1] == "*" {
                        closePos = j
                        break
                    }
                    j += 1
                }
                if let closeIdx = closePos, closeIdx > i + 2 {
                    flushPlain()
                    let boldInner = String(chars[(i + 2)..<closeIdx]).replacingOccurrences(of: "`", with: "")
                    var boldAttr = AttributedString(boldInner)
                    boldAttr.font = .system(size: 13.5, weight: .bold)
                    boldAttr.foregroundColor = Color(uiColor: baseColor)
                    out.append(boldAttr)
                    i = closeIdx + 2
                    continue
                }
            }

            plainBuffer.append(chars[i])
            i += 1
        }
        flushPlain()
        return out
    }
}

// MARK: - Reusable Style 3B Document View (Shared across Chat, Step Evidence, Artifacts & .md File Preview)

struct Style3BFormattedDocumentView: View {
    @ObservedObject var store: MobileSyncStore
    let documentId: String
    let rawText: String
    var isError: Bool = false
    var isStreaming: Bool = false
    var allowFilePreviewSheet: Bool = true

    private var parsed: ParsedMessage3B {
        Style3BMessageParser.parse(
            messageUid: documentId,
            rawText: rawText,
            workspacePath: store.state.active_workspace_path,
            isStreaming: isStreaming
        )
    }

    var body: some View {
        MessageStyle3BBodyView(
            store: store,
            isError: isError,
            displayedText: rawText,
            parsed: parsed,
            allowFilePreviewSheet: allowFilePreviewSheet
        )
    }
}

// MARK: - Style 3B SwiftUI Message Body View

struct MessageStyle3BBodyView: View {
    @ObservedObject var store: MobileSyncStore
    var isError: Bool = false
    let displayedText: String
    let parsed: ParsedMessage3B
    var allowFilePreviewSheet: Bool = true
    var sourceMessage: MobileChatMessageDto? = nil

    init(
        store: MobileSyncStore,
        msg: MobileChatMessageDto,
        displayedText: String,
        parsed: ParsedMessage3B
    ) {
        self.store = store
        self.isError = (msg.sender_kind == "error")
        self.displayedText = displayedText
        self.parsed = parsed
        self.allowFilePreviewSheet = true
        self.sourceMessage = msg
    }

    init(
        store: MobileSyncStore,
        isError: Bool = false,
        displayedText: String,
        parsed: ParsedMessage3B,
        allowFilePreviewSheet: Bool = true
    ) {
        self.store = store
        self.isError = isError
        self.displayedText = displayedText
        self.parsed = parsed
        self.allowFilePreviewSheet = allowFilePreviewSheet
    }

    @State private var expandedFileId: String? = nil
    @State private var previewingFile: Style3BFileEntry? = nil
    @State private var previewFileContent: String = ""
    @State private var loadingPreviewFile: Bool = false
    @State private var expandedTableSheet: ExpandedTablePayload? = nil
    @State private var showFullExpandedBody: Bool = true

    private struct ExpandedTablePayload: Identifiable {
        let id = UUID()
        let headers: [String]
        let rows: [[String]]
    }

    private var baseUIColor: UIColor {
        isError
            ? UIColor(red: 220 / 255, green: 38 / 255, blue: 38 / 255, alpha: 1.0)
            : UIColor(red: 15 / 255, green: 23 / 255, blue: 42 / 255, alpha: 1.0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 1. Report Headline Title (if present)
            if let title = parsed.headlineTitle, !title.isEmpty {
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(BridgeTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // 2. Metric Chips Row (`55/55 tệp đạt`, `17/17 PE32+`, `0 tệp lệch`)
            if !parsed.metrics.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(parsed.metrics) { chip in
                            metricChipView(chip)
                        }
                    }
                }
            }

            // 3. Structured Content Blocks (Headings, Clean Bullets, 2-Column File/Hash Table, Emerald Conclusion Callout)
            let expandedFull = sourceMessage.flatMap { store.expandedFullMessages[$0.message_uid] }
            let effectiveParsed: ParsedMessage3B = {
                if showFullExpandedBody, let exp = expandedFull, !exp.body.isEmpty {
                    let uid = sourceMessage?.message_uid ?? "expanded"
                    return Style3BMessageParser.parse(
                        messageUid: "\(uid)_full",
                        rawText: exp.body,
                        workspacePath: store.state.active_workspace_path,
                        isStreaming: false
                    )
                }
                return parsed
            }()
            ForEach(effectiveParsed.blocks) { block in
                renderBlock(block)
            }

            // On-demand Full Content Expansion (never strand user with a truncated preview!)
            if let msg = sourceMessage,
               (msg.body_truncated || displayedText.contains("[… Đã rút gọn")) {
                let isLoading = store.loadingFullMessageUids.contains(msg.message_uid)
                if expandedFull != nil {
                    Button {
                        BridgeTheme.tapLight()
                        showFullExpandedBody.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: showFullExpandedBody ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                            Text(showFullExpandedBody ? "Thu gọn nội dung" : "Xem đầy đủ nội dung")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundStyle(BridgeTheme.primaryBlue)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(BridgeTheme.primaryBlueSoft))
                        .overlay(Capsule().stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        BridgeTheme.tapLight()
                        showFullExpandedBody = true
                        store.fetchFullMessage(
                            slotId: msg.slot_id,
                            messageUid: msg.message_uid,
                            messageId: msg.id
                        )
                    } label: {
                        HStack(spacing: 6) {
                            if isLoading {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 11.5, weight: .bold))
                            }
                            Text(isLoading ? "Đang tải toàn bộ nội dung..." : "Xem đầy đủ nội dung")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundStyle(BridgeTheme.primaryBlue)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(BridgeTheme.primaryBlueSoft))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(BridgeTheme.primaryBlueBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                }
            }
        }
        .sheet(item: $previewingFile) { file in
            filePreviewSheet(file)
        }
        .sheet(item: $expandedTableSheet) { payload in
            NavigationStack {
                ScrollView([.horizontal, .vertical]) {
                    tableGridContent(headers: payload.headers, rows: payload.rows, wideMode: true)
                        .padding(14)
                }
                .background(BridgeTheme.bgCanvas)
                .navigationTitle("Bảng đầy đủ (\(payload.headers.count) cột)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng") { expandedTableSheet = nil }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func metricChipView(_ chip: Style3BMetricChip) -> some View {
        let palette = BridgeTheme.toneColors(chip.tone)
        Text(chip.label)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(palette.fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(palette.bg)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(palette.border, lineWidth: 1))
    }

    @ViewBuilder
    private func renderBlock(_ block: Style3BContentBlock) -> some View {
        switch block {
        case .sectionHeading(_, let level, let text):
            Text(text)
                .font(.system(size: level <= 2 ? 14.5 : 13.5, weight: .bold))
                .foregroundStyle(BridgeTheme.textPrimary)
                .padding(.top, 2)

        case .paragraph(_, let text):
            Text(Style3BInlineMarkdown.render(text, baseColor: baseUIColor))
                .lineSpacing(2.5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

        case .bulletItem(_, let marker, let indent, let text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(marker)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(BridgeTheme.textSecondary)
                Text(Style3BInlineMarkdown.render(text, baseColor: baseUIColor))
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(indent) * 10)

        case .codeBlock(_, let language, let code):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(language.isEmpty ? "CODE" : language.uppercased())
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(BridgeTheme.textMuted)
                    Spacer()
                    Button {
                        store.copyToClipboard(code)
                    } label: {
                        Label("Chép mã", systemImage: "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(BridgeTheme.primaryBlue)
                    }
                    .buttonStyle(.plain)
                }
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(code)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(BridgeTheme.textPrimary)
                        .textSelection(.enabled)
                }
            }
            .padding(10)
            .background(BridgeTheme.bgSubtle)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
            )

        case .fileTable(_, let title, let entries):
            fileHashTableView(title: title, entries: entries)

        case .markdownTable(_, let headers, let rows):
            markdownPipeTableView(headers: headers, rows: rows)

        case .conclusionCallout(_, let label, let bodyText, let tone):
            let palette = BridgeTheme.toneColors(tone)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: tone == "amber" ? "exclamationmark.circle" : "info.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.fg)
                    .padding(.top, 1)

                Text(Style3BInlineMarkdown.render("**\(label)** \(bodyText)", baseColor: baseUIColor))
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.bg)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
        }
    }

    // MARK: - Responsive Markdown Pipe Table (2-Col Full Wrapping, 3+ Col Outer-Framed Scroll + Expand)

    @ViewBuilder
    private func markdownPipeTableView(headers: [String], rows: [[String]]) -> some View {
        let colCount = max(headers.count, rows.map(\.count).max() ?? 1)
        if colCount <= 2 {
            // 2-column table: fits 100% inside chat bubble width with clean word-wrapping (zero horizontal cut-off!)
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    Text(Style3BInlineMarkdown.render(headers.first ?? "", baseColor: UIColor(BridgeTheme.textPrimary)))
                        .font(.system(size: 11.5, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 7)
                        .frame(minWidth: 82, maxWidth: 118, alignment: .leading)
                    if colCount == 2 {
                        Divider().overlay(BridgeTheme.borderSubtle)
                        Text(Style3BInlineMarkdown.render(headers.count > 1 ? headers[1] : "", baseColor: UIColor(BridgeTheme.textPrimary)))
                            .font(.system(size: 11.5, weight: .bold))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .background(Color(red: 0.965, green: 0.973, blue: 0.985))

                ForEach(Array(rows.enumerated()), id: \.offset) { rowIdx, row in
                    Divider().overlay(BridgeTheme.borderSubtle)
                    HStack(alignment: .top, spacing: 0) {
                        Text(Style3BInlineMarkdown.render(row.first ?? "", baseColor: UIColor(BridgeTheme.textPrimary)))
                            .font(.system(size: 11.2, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .frame(minWidth: 82, maxWidth: 118, alignment: .leading)
                        if colCount == 2 {
                            Divider().overlay(BridgeTheme.borderSubtle)
                            Text(Style3BInlineMarkdown.render(row.count > 1 ? row[1] : "", baseColor: UIColor(BridgeTheme.textSecondary)))
                                .font(.system(size: 11.2))
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .background(rowIdx % 2 == 1 ? BridgeTheme.bgSubtle.opacity(0.6) : Color.white)
                }
            }
            .frame(maxWidth: .infinity)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
            )
        } else {
            // 3+ column table: outer border fixed around card + swipe hint + expand-full-screen button!
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Text("↔ Vuốt ngang xem đủ \(colCount) cột")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(BridgeTheme.textMuted)
                    Spacer()
                    Button {
                        BridgeTheme.tapLight()
                        expandedTableSheet = ExpandedTablePayload(headers: headers, rows: rows)
                    } label: {
                        Label("Mở rộng", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(BridgeTheme.primaryBlue)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color(red: 0.945, green: 0.96, blue: 0.985))

                Divider().overlay(BridgeTheme.borderSubtle)

                ScrollView(.horizontal, showsIndicators: true) {
                    tableGridContent(headers: headers, rows: rows, wideMode: false)
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(BridgeTheme.borderSubtle, lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private func tableGridContent(headers: [String], rows: [[String]], wideMode: Bool) -> some View {
        let colCount = max(headers.count, rows.map(\.count).max() ?? 1)
        let minColW: CGFloat = wideMode ? 150 : 120
        let maxColW: CGFloat = wideMode ? 320 : 220
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<colCount, id: \.self) { colIdx in
                    let title = colIdx < headers.count ? headers[colIdx] : ""
                    Text(Style3BInlineMarkdown.render(title, baseColor: UIColor(BridgeTheme.textPrimary)))
                        .font(.system(size: 11.5, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .frame(minWidth: minColW, maxWidth: maxColW, alignment: .leading)
                    if colIdx + 1 < colCount {
                        Divider().overlay(BridgeTheme.borderSubtle)
                    }
                }
            }
            .background(Color(red: 0.965, green: 0.973, blue: 0.985))

            ForEach(Array(rows.enumerated()), id: \.offset) { rowIdx, row in
                Divider().overlay(BridgeTheme.borderSubtle)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<colCount, id: \.self) { colIdx in
                        let val = colIdx < row.count ? row[colIdx] : ""
                        Text(Style3BInlineMarkdown.render(val, baseColor: UIColor(BridgeTheme.textSecondary)))
                            .font(.system(size: 11.2))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .frame(minWidth: minColW, maxWidth: maxColW, alignment: .leading)
                        if colIdx + 1 < colCount {
                            Divider().overlay(BridgeTheme.borderSubtle)
                        }
                    }
                }
                .background(rowIdx % 2 == 1 ? BridgeTheme.bgSubtle.opacity(0.6) : Color.white)
            }
        }
    }

    // MARK: - Style 3B 2-Column File + Relative Folder & Hash Table with Inline Tap-to-Expand Drawer

    @ViewBuilder
    private func fileHashTableView(title: String?, entries: [Style3BFileEntry]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(BridgeTheme.textMuted)
            }

            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, item in
                    let isExpanded = (expandedFileId == item.id)

                    VStack(spacing: 0) {
                        // 2-Column Row (Left: Filename + Relative Folder; Right: Short Hash / Line Badge + Chevron)
                        Button {
                            Haptics.tapLight()
                            withAnimation(.easeInOut(duration: 0.16)) {
                                expandedFileId = isExpanded ? nil : item.id
                            }
                        } label: {
                            HStack(alignment: .center, spacing: 8) {
                                // Left Column: File + Relative Folder Subtitle
                                VStack(alignment: .leading, spacing: 2.5) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(isExpanded ? BridgeTheme.primaryBlue : BridgeTheme.textSecondary)
                                        Text(item.fileName)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(BridgeTheme.textPrimary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }

                                    HStack(spacing: 4) {
                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(BridgeTheme.textMuted.opacity(0.85))
                                        Text(item.relativeFolder)
                                            .font(.system(size: 11))
                                            .foregroundStyle(BridgeTheme.textMuted)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                // Vertical Column Divider
                                Rectangle()
                                    .fill(BridgeTheme.borderSubtle)
                                    .frame(width: 1, height: 30)

                                // Right Column: Short Hash + Checkmark (or Line Anchor) + Chevron
                                HStack(spacing: 4) {
                                    if !item.shortHash.isEmpty {
                                        Text(item.shortHash)
                                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.textPrimary)
                                            .lineLimit(1)
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(BridgeTheme.emerald)
                                    } else if !item.lineAnchor.isEmpty {
                                        Text(item.lineAnchor)
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(BridgeTheme.primaryBlue)
                                            .lineLimit(1)
                                    } else {
                                        Text("Chi tiết")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(BridgeTheme.textMuted)
                                    }

                                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(isExpanded ? BridgeTheme.primaryBlue : BridgeTheme.textMuted)
                                }
                                .frame(minWidth: 108, alignment: .trailing)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8.5)
                            .background(isExpanded ? BridgeTheme.primaryBlueSoft.opacity(0.75) : BridgeTheme.bgSurface)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        // Inline Expanded Full-Path + SHA-256 Drawer (`Kiểu 3B`)
                        if isExpanded {
                            Divider().overlay(BridgeTheme.primaryBlueBorder)
                            inlineExpandedDrawer(item)
                        }
                    }

                    if index < entries.count - 1 {
                        Divider().overlay(BridgeTheme.borderSubtle)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(BridgeTheme.borderStrong.opacity(0.85), lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private func inlineExpandedDrawer(_ item: Style3BFileEntry) -> some View {
        let projectLabel = store.state.active_project_name.isEmpty ? "Workspace" : store.state.active_project_name
        VStack(alignment: .leading, spacing: 7) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Đường dẫn đầy đủ (\(projectLabel)):")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(BridgeTheme.textPrimary)
                Text(item.lineAnchor.isEmpty ? item.fullDisplayPath : "\(item.fullDisplayPath) (\(item.lineAnchor))")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(BridgeTheme.textSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !item.fullHash.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SHA-256:")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(BridgeTheme.textPrimary)
                    Text(item.fullHash)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(BridgeTheme.textSecondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !item.note.isEmpty {
                Text("Ghi chú: \(item.note)")
                    .font(.system(size: 11))
                    .foregroundStyle(BridgeTheme.textMuted)
            }

            // 3 Compact Quick-Action Pills: `[📋 Chép đường dẫn]` · `[# Chép Hash]` · `[👁 Xem tệp]`
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    drawerActionPill(title: "Chép đường dẫn", icon: "doc.on.doc") {
                        store.copyToClipboard(item.fullDisplayPath)
                    }

                    if !item.fullHash.isEmpty {
                        drawerActionPill(title: "Chép Hash", icon: "number") {
                            store.copyToClipboard(item.fullHash)
                        }
                    }

                    if allowFilePreviewSheet {
                        drawerActionPill(title: "Xem tệp", icon: "eye") {
                            openFilePreview(item)
                        }
                    }
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 244 / 255, green: 248 / 255, blue: 254 / 255))
    }

    @ViewBuilder
    private func drawerActionPill(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tapLight()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(BridgeTheme.textPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(BridgeTheme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(BridgeTheme.borderStrong, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Live File / Artifact Preview Sheet (`[👁 Xem tệp]`)

    private func openFilePreview(_ item: Style3BFileEntry) {
        previewingFile = item
        previewFileContent = ""
        loadingPreviewFile = true

        // Match existing artifact by path/filename first, otherwise pass workspace path directly to `read_artifact_detail`
        let normTarget = item.fullDisplayPath.replacingOccurrences(of: "\\", with: "/").lowercased()
        let matchedArtifact = store.state.artifacts.first(where: { art in
            let loc = art.location_ref.replacingOccurrences(of: "\\", with: "/").lowercased()
            return !loc.isEmpty && (normTarget.hasSuffix(loc) || loc.hasSuffix(item.fileName.lowercased()))
        })

        if let art = matchedArtifact, !art.summary_md.isEmpty {
            previewFileContent = art.summary_md
        }

        let lookupId = matchedArtifact?.artifact_id ?? item.fullDisplayPath
        store.dispatchCommand(
            busyKey: "preview_file_\(item.fileName)",
            action: "read_artifact_detail",
            payload: ["artifact_id": .string(lookupId)]
        ) { resp in
            loadingPreviewFile = false
            if let md = resp.resolvedArtifactContentMd, !md.isEmpty {
                previewFileContent = md
            } else if previewFileContent.isEmpty {
                previewFileContent = """
                Tệp: \(item.fileName)
                Thư mục: \(item.relativeFolder)
                Đường dẫn đầy đủ: \(item.fullDisplayPath)
                \(item.fullHash.isEmpty ? "" : "SHA-256: \(item.fullHash)")

                (Nội dung tệp chưa đăng ký trong kho thành phẩm `.bridge/` hoặc là tệp nhị phân/ngoài phạm vi xem trước trực tiếp trên phiên PC hiện tại.)
                """
            }
        }
    }

    @ViewBuilder
    private func filePreviewSheet(_ item: Style3BFileEntry) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.fullDisplayPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(BridgeTheme.textSecondary)
                        .textSelection(.enabled)
                    if !item.fullHash.isEmpty {
                        Text("SHA-256: \(item.fullHash)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(BridgeTheme.emerald)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(BridgeTheme.bgSurface)

                Divider()

                ScrollView {
                    if loadingPreviewFile && previewFileContent.isEmpty {
                        ProgressView("Đang tải nội dung tệp từ máy tính PC...")
                            .padding(24)
                    } else if item.fileName.lowercased().hasSuffix(".md") {
                        Style3BFormattedDocumentView(
                            store: store,
                            documentId: "file_preview_\(item.fullDisplayPath)",
                            rawText: previewFileContent,
                            allowFilePreviewSheet: false
                        )
                        .padding(14)
                    } else {
                        Text(previewFileContent)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(BridgeTheme.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .textSelection(.enabled)
                    }
                }
                .background(BridgeTheme.bgShell)
            }
            .navigationTitle(item.fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Chép") {
                        store.copyToClipboard(previewFileContent.isEmpty ? item.fullDisplayPath : previewFileContent)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Đóng") {
                        previewingFile = nil
                    }
                }
            }
        }
        .presentationDetents([.fraction(0.75), .large])
    }
}
