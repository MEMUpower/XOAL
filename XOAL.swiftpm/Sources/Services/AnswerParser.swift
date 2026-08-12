import Foundation

protocol AnswerParsing: Sendable {
    func parse(_ lines: [RecognizedAnswerLine]) -> [AnswerCandidate]
}

/// Xistory의 `빠른 정답` 지면에 맞춘 파서다.
///
/// 이 답지는 두 개의 세로 열을 사용하고 A~J 단원마다 번호가 01부터
/// 다시 시작한다. 마지막에는 같은 A~J 키를 쓰는 단원별 모의고사가
/// 이어지므로 `A-01`, `M-A-01` 형태로 키를 분리한다.
struct AnswerParser: AnswerParsing {
    private let reviewThreshold = 0.85
    private let maximumAnswerLength = 120

    func parse(_ lines: [RecognizedAnswerLine]) -> [AnswerCandidate] {
        let ordered = lines.sorted(by: sourceOrder)
        if looksLikeXistory(ordered) {
            return parseXistory(ordered)
        }
        return parseGeneric(ordered)
    }

    func normalizeQuestionKey(_ raw: String) -> String {
        var key = normalizeFullWidthDigits(raw)
            .replacingOccurrences(of: "－", with: "-")
            .replacingOccurrences(of: "번", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .()（）\t\n"))
            .uppercased()

        key = key
            .replacingOccurrences(of: "단원별모의고사", with: "M-")
            .replacingOccurrences(of: "모의고사", with: "M-")
            .replacingOccurrences(of: "모의", with: "M-")
            .replacingOccurrences(of: "MOCK", with: "M-")
            .replacingOccurrences(of: "_", with: "-")
            .replacingOccurrences(of: " ", with: "")

        while key.contains("--") {
            key = key.replacingOccurrences(of: "--", with: "-")
        }

        if let match = captures(in: key, pattern: #"^M-?([A-J])-?0*([0-9]{1,3})$"#),
           let section = match.first,
           let numberText = match.last,
           let number = Int(numberText) {
            return "M-\(section)-\(padded(number))"
        }

        if let match = captures(in: key, pattern: #"^([A-J])-?0*([0-9]{1,3})$"#),
           let section = match.first,
           let numberText = match.last,
           let number = Int(numberText) {
            return "\(section)-\(padded(number))"
        }

        if let match = captures(in: key, pattern: #"^0*([0-9]{1,4})(?:-0*([0-9]{1,3}))?$"#),
           let majorText = match.first,
           let major = Int(majorText) {
            if match.count > 1, let minor = Int(match[1]) {
                return "\(major)-\(minor)"
            }
            return String(major)
        }

        return key
    }

    private func parseXistory(_ lines: [RecognizedAnswerLine]) -> [AnswerCandidate] {
        var scope = XistoryScope.main
        var currentSection: String?
        var lastNumberByGroup: [String: Int] = [:]
        var candidates: [AnswerCandidate] = []

        for line in lines {
            var text = normalizeOCRText(line.text)
            guard !text.isEmpty else { continue }

            if isMockExamTitle(text) {
                scope = .mockExam
                currentSection = nil
                continue
            }

            if let header = sectionHeader(in: text) {
                currentSection = header.section
                text = header.remainder
            }

            guard let section = currentSection else { continue }
            let group = "\(scope.rawValue)-\(section)"
            let expectedStart = (lastNumberByGroup[group] ?? 0) + 1
            let pairs = sequentialPairs(in: text, expectedStart: expectedStart)

            for pair in pairs {
                let expected = (lastNumberByGroup[group] ?? 0) + 1
                if pair.number > expected, pair.number - expected <= 5 {
                    for missing in expected..<pair.number {
                        candidates.append(
                            placeholder(
                                scope: scope,
                                section: section,
                                number: missing,
                                line: line
                            )
                        )
                    }
                }

                let answer = cleanAnswer(pair.answer)
                let needsReview = line.confidence < reviewThreshold
                    || line.isAmbiguous
                    || answer.isEmpty
                    || answer.count > maximumAnswerLength

                candidates.append(
                    AnswerCandidate(
                        questionKey: xistoryKey(scope: scope, section: section, number: pair.number),
                        answerText: answer,
                        sortIndex: candidates.count,
                        sourcePageIndex: line.pageIndex,
                        sourceBounds: line.bounds,
                        confidence: line.confidence,
                        reviewState: needsReview ? .needsReview : .autoAccepted,
                        reviewReason: reviewReason(
                            confidence: line.confidence,
                            ambiguous: line.isAmbiguous,
                            answer: answer
                        )
                    )
                )
                lastNumberByGroup[group] = pair.number
            }
        }

        return finalize(candidates, preserveSourceOrder: true)
    }

    private func parseGeneric(_ lines: [RecognizedAnswerLine]) -> [AnswerCandidate] {
        var candidates = lines.flatMap(parseGenericLine)
        candidates.append(contentsOf: genericMissingNumberPlaceholders(in: candidates))
        return finalize(candidates, preserveSourceOrder: false)
    }

    private func parseGenericLine(_ line: RecognizedAnswerLine) -> [AnswerCandidate] {
        let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }

        let pattern = #"(?<!\S)([0-9０-９]{1,4}(?:[-－][0-9０-９]{1,3})?)(?:\s*번)?(?:[.)）])?\s+((?:[A-Za-z가-힣]+\s*=\s*)?\S+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)

        return regex.matches(in: text, range: range).compactMap { match -> AnswerCandidate? in
            guard let questionRange = Range(match.range(at: 1), in: text),
                  let answerRange = Range(match.range(at: 2), in: text) else {
                return nil
            }

            let questionKey = normalizeQuestionKey(String(text[questionRange]))
            let answer = String(text[answerRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !questionKey.isEmpty else { return nil }

            let needsReview = line.confidence < reviewThreshold
                || line.isAmbiguous
                || answer.isEmpty
                || answer.count > maximumAnswerLength

            return AnswerCandidate(
                questionKey: questionKey,
                answerText: answer,
                sortIndex: genericSortValue(questionKey),
                sourcePageIndex: line.pageIndex,
                sourceBounds: line.bounds,
                confidence: line.confidence,
                reviewState: needsReview ? .needsReview : .autoAccepted,
                reviewReason: reviewReason(
                    confidence: line.confidence,
                    ambiguous: line.isAmbiguous,
                    answer: answer
                )
            )
        }
    }

    private func sequentialPairs(in text: String, expectedStart: Int) -> [NumberedAnswer] {
        guard !text.isEmpty else { return [] }
        let pattern = #"(?<![0-9])(?:0[1-9]|[1-9][0-9]{1,2})(?![0-9])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)

        let markers: [NumberMarker] = regex.matches(in: text, range: fullRange).compactMap { match in
            guard let range = Range(match.range, in: text),
                  let number = Int(text[range]) else {
                return nil
            }
            let prefix = String(text[..<range.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return NumberMarker(
                number: number,
                range: range,
                isAtLineStart: prefix.isEmpty
            )
        }

        var selected: [NumberMarker] = []
        var expected = expectedStart
        for marker in markers {
            guard marker.number >= expected else { continue }
            guard marker.number == expected
                    || marker.number - expected <= 5
                    || (selected.isEmpty && marker.isAtLineStart) else {
                continue
            }
            selected.append(marker)
            expected = marker.number + 1
        }

        return selected.enumerated().map { index, marker in
            let answerStart = marker.range.upperBound
            let answerEnd = index + 1 < selected.count
                ? selected[index + 1].range.lowerBound
                : text.endIndex
            return NumberedAnswer(
                number: marker.number,
                answer: String(text[answerStart..<answerEnd])
            )
        }
    }

    private func looksLikeXistory(_ lines: [RecognizedAnswerLine]) -> Bool {
        lines.contains { line in
            let text = normalizeOCRText(line.text)
            return isMockExamTitle(text)
                || sectionHeader(in: text) != nil
                || text.contains("빠른 정답")
                || text.localizedCaseInsensitiveContains("Xi story")
        }
    }

    private func sectionHeader(in text: String) -> (section: String, remainder: String)? {
        if let regex = try? NSRegularExpression(pattern: #"^\s*([A-J])(?:\s+|(?=[가-힣]))"#),
           let match = regex.firstMatch(
               in: text,
               range: NSRange(text.startIndex..<text.endIndex, in: text)
           ),
           let sectionRange = Range(match.range(at: 1), in: text),
           let wholeRange = Range(match.range, in: text) {
            return (
                String(text[sectionRange]),
                String(text[wholeRange.upperBound...])
            )
        }

        guard text.rangeOfCharacter(from: .decimalDigits) == nil else { return nil }
        let inferredSections: [(title: String, section: String)] = [
            ("지수함수와 로그함수의 활용", "D"),
            ("지수함수와 로그함수", "C"),
            ("삼각함수의 그래프", "F"),
            ("삼각함수의 활용", "G"),
            ("등차수열과 등비수열", "H"),
            ("수학적 귀납법", "J"),
            ("삼각함수", "E"),
            ("수열의 합", "I"),
            ("지수", "A"),
            ("로그", "B")
        ]
        if let inferred = inferredSections.first(where: { text.contains($0.title) }) {
            return (inferred.section, "")
        }
        return nil
    }

    private func isMockExamTitle(_ text: String) -> Bool {
        let compacted = text.replacingOccurrences(of: " ", with: "")
        return compacted.contains("모의고사")
            || (compacted.contains("내신") && compacted.contains("수능"))
    }

    private func cleanAnswer(_ raw: String) -> String {
        raw.trimmingCharacters(
            in: CharacterSet.whitespacesAndNewlines.union(
                CharacterSet(charactersIn: "·•|¦")
            )
        )
    }

    private func normalizeOCRText(_ raw: String) -> String {
        var text = normalizeFullWidthDigits(raw)
            .replacingOccurrences(of: "Ｏ", with: "0")
            .replacingOccurrences(of: "－", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let regex = try? NSRegularExpression(pattern: #"(?<![A-Za-z0-9])O(?=[1-9](?![0-9]))"#) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "0")
        }
        return text
    }

    private func normalizeFullWidthDigits(_ raw: String) -> String {
        String(raw.map { character in
            guard let scalar = character.unicodeScalars.first,
                  scalar.value >= 0xFF10,
                  scalar.value <= 0xFF19 else {
                return character
            }
            return Character(String(scalar.value - 0xFF10))
        })
    }

    private func placeholder(
        scope: XistoryScope,
        section: String,
        number: Int,
        line: RecognizedAnswerLine
    ) -> AnswerCandidate {
        AnswerCandidate(
            questionKey: xistoryKey(scope: scope, section: section, number: number),
            answerText: "",
            sortIndex: 0,
            sourcePageIndex: line.pageIndex,
            sourceBounds: line.bounds,
            confidence: 0,
            reviewState: .needsReview,
            reviewReason: "Xistory 연속 번호에서 누락된 문제로 추정됩니다."
        )
    }

    private func genericMissingNumberPlaceholders(
        in candidates: [AnswerCandidate]
    ) -> [AnswerCandidate] {
        let uniqueNumeric = Dictionary(grouping: candidates, by: \.questionKey)
            .compactMap { key, values -> (Int, AnswerCandidate)? in
                guard values.count == 1, !key.contains("-"), let value = Int(key) else {
                    return nil
                }
                return (value, values[0])
            }
            .sorted { $0.0 < $1.0 }

        guard uniqueNumeric.count > 1 else { return [] }
        var placeholders: [AnswerCandidate] = []
        for index in 1..<uniqueNumeric.count {
            let previous = uniqueNumeric[index - 1]
            let current = uniqueNumeric[index]
            let gap = current.0 - previous.0
            guard gap > 1, gap <= 5 else { continue }
            for missing in (previous.0 + 1)..<current.0 {
                placeholders.append(
                    AnswerCandidate(
                        questionKey: String(missing),
                        answerText: "",
                        sortIndex: genericSortValue(String(missing)),
                        sourcePageIndex: current.1.sourcePageIndex,
                        sourceBounds: current.1.sourceBounds,
                        confidence: 0,
                        reviewState: .needsReview,
                        reviewReason: "인접 번호 사이에서 누락된 문제로 추정됩니다."
                    )
                )
            }
        }
        return placeholders
    }

    private func finalize(
        _ raw: [AnswerCandidate],
        preserveSourceOrder: Bool
    ) -> [AnswerCandidate] {
        let duplicateKeys = Set(
            Dictionary(grouping: raw, by: \.questionKey)
                .filter { $0.value.count > 1 }
                .keys
        )

        var candidates = raw.map { candidate in
            var candidate = candidate
            if duplicateKeys.contains(candidate.questionKey) {
                candidate.reviewState = .needsReview
                candidate.reviewReason = "같은 단원과 문제 번호가 중복으로 인식되었습니다."
            }
            return candidate
        }

        if !preserveSourceOrder {
            candidates.sort { lhs, rhs in
                if lhs.sortIndex == rhs.sortIndex {
                    if lhs.sourcePageIndex == rhs.sourcePageIndex {
                        return lhs.sourceBounds.x < rhs.sourceBounds.x
                    }
                    return lhs.sourcePageIndex < rhs.sourcePageIndex
                }
                return lhs.sortIndex < rhs.sortIndex
            }
        }

        for index in candidates.indices {
            candidates[index].sortIndex = index
        }
        return candidates
    }

    private func sourceOrder(_ lhs: RecognizedAnswerLine, _ rhs: RecognizedAnswerLine) -> Bool {
        if lhs.pageIndex != rhs.pageIndex {
            return lhs.pageIndex < rhs.pageIndex
        }

        let lhsColumn = columnIndex(lhs.bounds)
        let rhsColumn = columnIndex(rhs.bounds)
        if lhsColumn != rhsColumn {
            return lhsColumn < rhsColumn
        }

        let tolerance = max(lhs.bounds.height, rhs.bounds.height) * 0.55
        if abs(lhs.bounds.y - rhs.bounds.y) > max(tolerance, 0.008) {
            return lhs.bounds.y > rhs.bounds.y
        }
        return lhs.bounds.x < rhs.bounds.x
    }

    private func columnIndex(_ bounds: NormalizedBounds) -> Int {
        bounds.x + bounds.width / 2 < 0.5 ? 0 : 1
    }

    private func xistoryKey(scope: XistoryScope, section: String, number: Int) -> String {
        let prefix = scope == .mockExam ? "M-" : ""
        return "\(prefix)\(section)-\(padded(number))"
    }

    private func padded(_ number: Int) -> String {
        number < 100 ? String(format: "%02d", number) : String(number)
    }

    private func genericSortValue(_ key: String) -> Int {
        let components = key.split(separator: "-", maxSplits: 1).compactMap { Int($0) }
        guard let major = components.first else { return Int.max }
        let minor = components.count > 1 ? components[1] : 0
        return major * 1_000 + minor
    }

    private func captures(in text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: text,
                  range: NSRange(text.startIndex..<text.endIndex, in: text)
              ) else {
            return nil
        }

        return (1..<match.numberOfRanges).compactMap { index in
            let range = match.range(at: index)
            guard range.location != NSNotFound,
                  let swiftRange = Range(range, in: text) else {
                return nil
            }
            return String(text[swiftRange])
        }
    }

    private func reviewReason(confidence: Double, ambiguous: Bool, answer: String) -> String? {
        if answer.isEmpty { return "정답이 비어 있거나 그림형 정답입니다." }
        if answer.count > maximumAnswerLength { return "정답 문자열이 비정상적으로 깁니다." }
        if ambiguous { return "OCR 후보 간 신뢰도 차이가 작습니다." }
        if confidence < reviewThreshold { return "OCR 신뢰도가 낮습니다." }
        return nil
    }
}

private enum XistoryScope: String {
    case main
    case mockExam
}

private struct NumberMarker {
    let number: Int
    let range: Range<String.Index>
    let isAtLineStart: Bool
}

private struct NumberedAnswer {
    let number: Int
    let answer: String
}
