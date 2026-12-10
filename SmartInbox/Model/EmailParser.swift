import Foundation

/// Minimal RFC 822 / MIME reader: enough to pull subject, sender, date, ids and a
/// plain-text body out of the message Shortcuts hands to the Capture Email intent.
struct ParsedEmail {
    var subject: String?
    var from: String?
    var date: Date?
    var messageID: String?
    var inReplyTo: String?
    var references: [String] = []
    var body: String = ""

    func draft(source: String) -> ItemDraft {
        ItemDraft(
            sourceID: source,
            title: subject?.nilIfBlank ?? EmailParser.firstLine(body) ?? "(no subject)",
            body: body,
            sender: from,
            receivedAt: date,
            externalID: messageID,
            threadID: references.first ?? inReplyTo ?? messageID
        )
    }
}

enum EmailParser {
    /// Returns nil unless the data looks like an RFC 822 message (has header lines).
    static func parse(_ data: Data) -> ParsedEmail? {
        let raw = String(decoding: data, as: UTF8.self)
        let (headerBlock, bodyBlock) = splitHeaders(raw)
        let headers = parseHeaders(headerBlock)
        guard headers["subject"] != nil || headers["from"] != nil else { return nil }

        var email = ParsedEmail()
        email.subject = headers["subject"].map(decodeEncodedWords)
        email.from = headers["from"].map(decodeEncodedWords)
        email.date = headers["date"].flatMap(parseDate)
        email.messageID = headers["message-id"].flatMap(firstAngleID)
        email.inReplyTo = headers["in-reply-to"].flatMap(firstAngleID)
        email.references = (headers["references"] ?? "").components(separatedBy: .whitespacesAndNewlines)
            .compactMap(firstAngleID)
        email.body = extractBody(headers: headers, body: bodyBlock).trimmingCharacters(in: .whitespacesAndNewlines)
        return email
    }

    /// Fallback when Shortcuts only gives us text: first line is the title.
    static func draft(fromText text: String, source: String) -> ItemDraft {
        ItemDraft(sourceID: source, title: firstLine(text) ?? "(no subject)", body: text)
    }

    static func firstLine(_ s: String) -> String? {
        s.split(whereSeparator: \.isNewline).lazy.map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }.map { String($0.prefix(140)) }
    }

    // MARK: Headers

    static func splitHeaders(_ raw: String) -> (String, String) {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        if let r = normalized.range(of: "\n\n") {
            return (String(normalized[..<r.lowerBound]), String(normalized[r.upperBound...]))
        }
        return (normalized, "")
    }

    /// Lower-cased header names → unfolded values (first occurrence wins).
    static func parseHeaders(_ block: String) -> [String: String] {
        var result: [String: String] = [:]
        var current: (String, String)?
        func flush() {
            if let (k, v) = current, result[k] == nil { result[k] = v.trimmingCharacters(in: .whitespaces) }
        }
        for line in block.split(separator: "\n", omittingEmptySubsequences: false) {
            if let first = line.first, first == " " || first == "\t" {
                current?.1 += " " + line.trimmingCharacters(in: .whitespaces)
            } else if let colon = line.firstIndex(of: ":") {
                flush()
                let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                guard !name.isEmpty, !name.contains(" ") else { current = nil; continue }
                current = (name, String(line[line.index(after: colon)...]))
            }
        }
        flush()
        return result
    }

    static func firstAngleID(_ s: String) -> String? {
        guard let lt = s.firstIndex(of: "<"), let gt = s[lt...].firstIndex(of: ">") else {
            return s.trimmingCharacters(in: .whitespaces).nilIfBlank
        }
        return String(s[s.index(after: lt)..<gt]).nilIfBlank
    }

    static func parseDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        let cleaned = s.replacingOccurrences(of: #"\s*\([^)]*\)\s*$"#, with: "", options: .regularExpression)
        for format in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z"] {
            f.dateFormat = format
            if let d = f.date(from: cleaned) { return d }
        }
        return nil
    }

    /// Decodes RFC 2047 words like =?UTF-8?B?...?= and =?utf-8?Q?...?=.
    static func decodeEncodedWords(_ s: String) -> String {
        let pattern = #"=\?([^?]+)\?([BbQq])\?([^?]*)\?="#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return s }
        // Whitespace between adjacent encoded words is dropped.
        let joined = s.replacingOccurrences(of: #"\?=\s+=\?"#, with: "?==?", options: .regularExpression)
        var out = ""
        var last = joined.startIndex
        for m in regex.matches(in: joined, range: NSRange(joined.startIndex..., in: joined)) {
            guard let r = Range(m.range, in: joined),
                  let cs = Range(m.range(at: 1), in: joined),
                  let enc = Range(m.range(at: 2), in: joined),
                  let txt = Range(m.range(at: 3), in: joined) else { continue }
            out += joined[last..<r.lowerBound]
            let encoding = charset(String(joined[cs]))
            let payload = String(joined[txt])
            let data: Data? = joined[enc].uppercased() == "B"
                ? Data(base64Encoded: padBase64(payload))
                : quotedPrintable(payload.replacingOccurrences(of: "_", with: " "))
            out += data.flatMap { String(data: $0, encoding: encoding) } ?? payload
            last = r.upperBound
        }
        out += joined[last...]
        return out
    }

    // MARK: Body

    static func extractBody(headers: [String: String], body: String) -> String {
        let contentType = headers["content-type"]?.lowercased() ?? "text/plain"
        if contentType.hasPrefix("multipart/"), let boundary = param("boundary", in: headers["content-type"] ?? "") {
            let parts = body.components(separatedBy: "--" + boundary)
                .dropFirst()
                .filter { !$0.hasPrefix("--") }
            var htmlFallback: String?
            for part in parts {
                let (h, b) = splitHeaders(part.trimmingPrefixNewlines())
                let ph = parseHeaders(h)
                let type = ph["content-type"]?.lowercased() ?? "text/plain"
                if type.hasPrefix("multipart/") {
                    let nested = extractBody(headers: ph, body: b)
                    if !nested.isEmpty { return nested }
                } else if type.hasPrefix("text/plain") {
                    return decodePart(headers: ph, body: b)
                } else if type.hasPrefix("text/html"), htmlFallback == nil {
                    htmlFallback = stripHTML(decodePart(headers: ph, body: b))
                }
            }
            return htmlFallback ?? ""
        }
        let decoded = decodePart(headers: headers, body: body)
        return contentType.hasPrefix("text/html") ? stripHTML(decoded) : decoded
    }

    static func decodePart(headers: [String: String], body: String) -> String {
        let encoding = charset(param("charset", in: headers["content-type"] ?? "") ?? "utf-8")
        switch headers["content-transfer-encoding"]?.lowercased().trimmingCharacters(in: .whitespaces) {
        case "base64":
            let compact = body.components(separatedBy: .whitespacesAndNewlines).joined()
            return Data(base64Encoded: padBase64(compact)).flatMap { String(data: $0, encoding: encoding) } ?? body
        case "quoted-printable":
            let unfolded = body.replacingOccurrences(of: "=\n", with: "")
            return quotedPrintable(unfolded).flatMap { String(data: $0, encoding: encoding) } ?? body
        default:
            return body
        }
    }

    static func param(_ name: String, in header: String) -> String? {
        for piece in header.split(separator: ";").dropFirst() {
            let kv = piece.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if kv.count == 2, kv[0].lowercased() == name {
                return kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }

    static func charset(_ name: String) -> String.Encoding {
        let cf = CFStringConvertIANACharSetNameToEncoding(name.trimmingCharacters(in: .whitespaces) as CFString)
        guard cf != kCFStringEncodingInvalidId else { return .utf8 }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }

    static func quotedPrintable(_ s: String) -> Data? {
        let u = Array(s.utf8)
        var bytes = [UInt8]()
        var i = 0
        while i < u.count {
            if u[i] == UInt8(ascii: "="), i + 2 < u.count,
               let hex = String(bytes: u[(i + 1)...(i + 2)], encoding: .ascii),
               let byte = UInt8(hex, radix: 16) {
                bytes.append(byte)
                i += 3
            } else {
                bytes.append(u[i])
                i += 1
            }
        }
        return Data(bytes)
    }

    static func padBase64(_ s: String) -> String {
        let r = s.count % 4
        return r == 0 ? s : s + String(repeating: "=", count: 4 - r)
    }

    static func stripHTML(_ html: String) -> String {
        var s = html.replacingOccurrences(of: #"(?is)<(script|style)[^>]*>.*?</\1>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?i)<br\s*/?>|</p>|</div>"#, with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, char) in ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'"] {
            s = s.replacingOccurrences(of: entity, with: char)
        }
        return s.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
    }
}

private extension String {
    func trimmingPrefixNewlines() -> String {
        String(drop(while: { $0 == "\n" || $0 == "\r" }))
    }
}
