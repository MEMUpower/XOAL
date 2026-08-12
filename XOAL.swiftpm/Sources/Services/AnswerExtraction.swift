import Foundation
import PDFKit
import Vision

struct RecognizedAnswerLine: Hashable, Sendable {
    let text: String
    let confidence: Double
    let bounds: NormalizedBounds
    let pageIndex: Int
    let isAmbiguous: Bool
}

struct AnswerCandidate: Identifiable, Hashable, Sendable {
    let id: UUID
    var questionKey: String
    var answerText: String
    var sortIndex: Int
    var sourcePageIndex: Int
    var sourceBounds: NormalizedBounds
    var confidence: Double
    var reviewState: AnswerReviewState
    var reviewReason: String?

    init(
        id: UUID = UUID(),
        questionKey: String,
        answerText: String,
        sortIndex: Int,
        sourcePageIndex: Int,
        sourceBounds: NormalizedBounds,
        confidence: Double,
        reviewState: AnswerReviewState,
        reviewReason: String? = nil
    ) {
        self.id = id
        self.questionKey = questionKey
        self.answerText = answerText
        self.sortIndex = sortIndex
        self.sourcePageIndex = sourcePageIndex
        self.sourceBounds = sourceBounds
        self.confidence = confidence
        self.reviewState = reviewState
        self.reviewReason = reviewReason
    }
}

struct AnswerExtractionProgress: Sendable {
    let completedPages: Int
    let totalPages: Int

    var fractionCompleted: Double {
        guard totalPages > 0 else { return 0 }
        return Double(completedPages) / Double(totalPages)
    }
}

enum AnswerExtractionError: LocalizedError {
    case unreadablePDF
    case pageRenderFailed(Int)

    var errorDescription: String? {
        switch self {
        case .unreadablePDF:
            "답지 PDF를 열 수 없습니다."
        case .pageRenderFailed(let page):
            "답지 \(page + 1)페이지를 OCR 이미지로 변환하지 못했습니다."
        }
    }
}

protocol AnswerExtracting: Sendable {
    func extract(
        from url: URL,
        progress: @escaping @Sendable (AnswerExtractionProgress) -> Void
    ) async throws -> [AnswerCandidate]
}

actor AnswerExtractionService: AnswerExtracting {
    private let parser: any AnswerParsing

    init(parser: any AnswerParsing = AnswerParser()) {
        self.parser = parser
    }

    func extract(
        from url: URL,
        progress: @escaping @Sendable (AnswerExtractionProgress) -> Void
    ) async throws -> [AnswerCandidate] {
        guard let document = PDFDocument(url: url),
              !document.isLocked,
              document.pageCount > 0 else {
            throw AnswerExtractionError.unreadablePDF
        }

        var lines: [RecognizedAnswerLine] = []
        let totalPages = document.pageCount

        for pageIndex in 0..<totalPages {
            try Task.checkCancellation()
            guard let page = document.page(at: pageIndex) else { continue }

            let nativeText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !hasUsefulNativeText(nativeText) {
                lines.append(contentsOf: try await recognizeScannedPage(page, pageIndex: pageIndex))
            } else {
                lines.append(contentsOf: nativeLines(from: page, fallbackText: nativeText, pageIndex: pageIndex))
            }

            progress(AnswerExtractionProgress(completedPages: pageIndex + 1, totalPages: totalPages))
        }

        return parser.parse(lines)
    }

    private func hasUsefulNativeText(_ text: String) -> Bool {
        !text.isEmpty
            && text.range(of: #"[0-9０-９]"#, options: .regularExpression) != nil
    }

    private func nativeLines(
        from page: PDFPage,
        fallbackText: String,
        pageIndex: Int
    ) -> [RecognizedAnswerLine] {
        let pageBounds = page.bounds(for: .cropBox)
        if pageBounds.width > 0,
           pageBounds.height > 0,
           let selection = page.selection(for: pageBounds) {
            let selections = selection.selectionsByLine()
            var positionedLines: [RecognizedAnswerLine] = []
            for lineSelection in selections {
                let text = lineSelection.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !text.isEmpty else { continue }
                let bounds = lineSelection.bounds(for: page)

                positionedLines.append(
                    RecognizedAnswerLine(
                        text: text,
                        confidence: 1,
                        bounds: normalized(bounds, in: pageBounds),
                        pageIndex: pageIndex,
                        isAmbiguous: false
                    )
                )
            }

            if !positionedLines.isEmpty {
                return positionedLines.sorted(by: readingOrder)
            }
        }

        let rawLines = fallbackText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let denominator = max(rawLines.count, 1)
        return rawLines.enumerated().map { offset, line in
            RecognizedAnswerLine(
                text: line,
                confidence: 1,
                bounds: NormalizedBounds(
                    x: 0,
                    y: 1 - (Double(offset + 1) / Double(denominator)),
                    width: 1,
                    height: 1 / Double(denominator)
                ),
                pageIndex: pageIndex,
                isAmbiguous: false
            )
        }
    }

    private func recognizeScannedPage(
        _ page: PDFPage,
        pageIndex: Int
    ) async throws -> [RecognizedAnswerLine] {
        let pageBounds = page.bounds(for: .cropBox)
        // Xistory 빠른 정답은 한 페이지에 수백 개의 작은 숫자와 수식이
        // 배치되므로 일반 답지보다 높은 해상도로 렌더링한다.
        let maximumEdge: CGFloat = 3_600
        let scale = min(maximumEdge / max(pageBounds.width, pageBounds.height), 4)
        let size = CGSize(
            width: max(pageBounds.width * scale, 1),
            height: max(pageBounds.height * scale, 1)
        )
        let image = page.thumbnail(of: size, for: .cropBox)
        guard let cgImage = image.cgImage else {
            throw AnswerExtractionError.pageRenderFailed(pageIndex)
        }

        // 열을 따로 OCR해 같은 높이의 좌우 문항이 한 문장으로 합쳐지지 않게 한다.
        let splitX = cgImage.width / 2
        let cropDefinitions: [(rect: CGRect, xOffset: Double, xScale: Double)] = [
            (
                CGRect(
                    x: 0,
                    y: 0,
                    width: CGFloat(splitX),
                    height: CGFloat(cgImage.height)
                ),
                0,
                0.5
            ),
            (
                CGRect(
                    x: CGFloat(splitX),
                    y: 0,
                    width: CGFloat(cgImage.width - splitX),
                    height: CGFloat(cgImage.height)
                ),
                0.5,
                0.5
            )
        ]

        var lines: [RecognizedAnswerLine] = []
        for definition in cropDefinitions {
            guard let columnImage = cgImage.cropping(to: definition.rect) else { continue }
            lines.append(
                contentsOf: try await recognizeColumn(
                    columnImage,
                    pageIndex: pageIndex,
                    xOffset: definition.xOffset,
                    xScale: definition.xScale
                )
            )
        }

        return mergeObservationsOnSharedRows(lines).sorted(by: readingOrder)
    }

    private func recognizeColumn(
        _ image: CGImage,
        pageIndex: Int,
        xOffset: Double,
        xScale: Double
    ) async throws -> [RecognizedAnswerLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [
            Locale.Language(identifier: "ko-KR"),
            Locale.Language(identifier: "en-US")
        ]
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = false
        // Vision의 기본값(1/32)은 Xistory의 작은 본문을 건너뛸 수 있다.
        request.minimumTextHeightFraction = 0.004

        let observations: [RecognizedTextObservation] = try await request.perform(on: image)
        return observations.compactMap { observation -> RecognizedAnswerLine? in
            let candidates = observation.topCandidates(2)
            guard let best = candidates.first else { return nil }
            let second = candidates.dropFirst().first
            let ambiguous = second.map {
                $0.string != best.string && abs(Double(best.confidence - $0.confidence)) < 0.10
            } ?? false
            let box = observation.boundingBox

            return RecognizedAnswerLine(
                text: best.string,
                confidence: Double(best.confidence),
                bounds: NormalizedBounds(
                    x: xOffset + Double(box.origin.x) * xScale,
                    y: Double(box.origin.y),
                    width: Double(box.width) * xScale,
                    height: Double(box.height)
                ),
                pageIndex: pageIndex,
                isAmbiguous: ambiguous
            )
        }
    }

    private func normalized(_ bounds: CGRect, in pageBounds: CGRect) -> NormalizedBounds {
        NormalizedBounds(
            x: Double((bounds.minX - pageBounds.minX) / pageBounds.width).clamped(to: 0...1),
            y: Double((bounds.minY - pageBounds.minY) / pageBounds.height).clamped(to: 0...1),
            width: Double(bounds.width / pageBounds.width).clamped(to: 0...1),
            height: Double(bounds.height / pageBounds.height).clamped(to: 0...1)
        )
    }

    private func mergeObservationsOnSharedRows(
        _ observations: [RecognizedAnswerLine]
    ) -> [RecognizedAnswerLine] {
        let ordered = observations.sorted(by: readingOrder)
        var rows: [[RecognizedAnswerLine]] = []

        for observation in ordered {
            let observationCenter = observation.bounds.y + observation.bounds.height / 2
            if let rowIndex = rows.firstIndex(where: { row in
                guard let first = row.first else { return false }
                guard columnIndex(for: first.bounds) == columnIndex(for: observation.bounds) else {
                    return false
                }
                let rowCenter = first.bounds.y + first.bounds.height / 2
                let tolerance = max(first.bounds.height, observation.bounds.height) * 0.55
                return abs(rowCenter - observationCenter) <= max(tolerance, 0.008)
            }) {
                rows[rowIndex].append(observation)
            } else {
                rows.append([observation])
            }
        }

        return rows.map { row in
            let sorted = row.sorted { $0.bounds.x < $1.bounds.x }
            let minimumX = sorted.map(\.bounds.x).min() ?? 0
            let minimumY = sorted.map(\.bounds.y).min() ?? 0
            let maximumX = sorted.map { $0.bounds.x + $0.bounds.width }.max() ?? 0
            let maximumY = sorted.map { $0.bounds.y + $0.bounds.height }.max() ?? 0

            return RecognizedAnswerLine(
                text: sorted.map(\.text).joined(separator: " "),
                confidence: sorted.map(\.confidence).min() ?? 0,
                bounds: NormalizedBounds(
                    x: minimumX,
                    y: minimumY,
                    width: maximumX - minimumX,
                    height: maximumY - minimumY
                ),
                pageIndex: sorted.first?.pageIndex ?? 0,
                isAmbiguous: sorted.contains(where: \.isAmbiguous)
            )
        }
    }

    private func readingOrder(_ lhs: RecognizedAnswerLine, _ rhs: RecognizedAnswerLine) -> Bool {
        let lhsColumn = columnIndex(for: lhs.bounds)
        let rhsColumn = columnIndex(for: rhs.bounds)
        if lhsColumn != rhsColumn {
            return lhsColumn < rhsColumn
        }

        let verticalTolerance = max(lhs.bounds.height, rhs.bounds.height) * 0.55
        if abs(lhs.bounds.y - rhs.bounds.y) > max(verticalTolerance, 0.008) {
            return lhs.bounds.y > rhs.bounds.y
        }
        return lhs.bounds.x < rhs.bounds.x
    }

    private func columnIndex(for bounds: NormalizedBounds) -> Int {
        bounds.x + bounds.width / 2 < 0.5 ? 0 : 1
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
