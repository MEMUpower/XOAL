import Foundation

struct QuestionKeyNormalizer: Sendable {
    func normalize(_ input: String) -> String {
        let halfWidth = input.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? input
        var text = halfWidth.uppercased()

        text = text
            .replacingOccurrences(of: "단원별모의고사", with: "M-")
            .replacingOccurrences(of: "모의고사", with: "M-")
            .replacingOccurrences(of: "모의", with: "M-")
            .replacingOccurrences(of: "번", with: "")
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "_", with: "-")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .replacingOccurrences(of: " ", with: "")

        if let match = captures(in: text, pattern: #"^M-?([A-J])-?(\d{1,3})$"#), match.count == 2 {
            return "M-\(match[0])-\(padded(match[1]))"
        }
        if let match = captures(in: text, pattern: #"^([A-J])-?(\d{1,3})$"#), match.count == 2 {
            return "\(match[0])-\(padded(match[1]))"
        }
        return text
    }

    private func padded(_ number: String) -> String {
        guard let value = Int(number) else { return number }
        return String(format: "%02d", value)
    }

    private func captures(in text: String, pattern: String) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let result = expression.firstMatch(in: text, range: range),
              result.range == range else { return nil }

        return (1..<result.numberOfRanges).compactMap { index in
            guard let range = Range(result.range(at: index), in: text) else { return nil }
            return String(text[range])
        }
    }
}
