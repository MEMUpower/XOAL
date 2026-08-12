import Foundation
@preconcurrency import SwiftData

enum WorkbookExtractionState: String, Codable, CaseIterable, Sendable {
    case pending
    case extracting
    case needsReview
    case ready
    case failed

    var label: String {
        switch self {
        case .pending: "분석 대기"
        case .extracting: "답지 분석 중"
        case .needsReview: "검수 필요"
        case .ready: "학습 가능"
        case .failed: "분석 실패"
        }
    }
}

enum AnswerReviewState: String, Codable, CaseIterable, Sendable {
    case autoAccepted
    case needsReview
    case confirmed
    case edited
}

@Model
final class Workbook {
    @Attribute(.unique) var id: UUID
    var title: String
    var problemPDFPath: String
    var answerPDFPath: String
    var createdAt: Date
    var lastOpenedAt: Date
    var currentQuestionKey: String?
    var currentPDFPageIndex: Int
    var extractionStateRaw: String
    var lastErrorMessage: String?

    @Relationship(deleteRule: .cascade, inverse: \AnswerItem.workbook)
    var answers: [AnswerItem]

    @Relationship(deleteRule: .cascade, inverse: \PageDrawing.workbook)
    var drawings: [PageDrawing]

    init(
        id: UUID = UUID(),
        title: String,
        problemPDFPath: String,
        answerPDFPath: String,
        createdAt: Date = .now,
        lastOpenedAt: Date = .now,
        currentQuestionKey: String? = nil,
        currentPDFPageIndex: Int = 0,
        extractionState: WorkbookExtractionState = .pending,
        lastErrorMessage: String? = nil,
        answers: [AnswerItem] = [],
        drawings: [PageDrawing] = []
    ) {
        self.id = id
        self.title = title
        self.problemPDFPath = problemPDFPath
        self.answerPDFPath = answerPDFPath
        self.createdAt = createdAt
        self.lastOpenedAt = lastOpenedAt
        self.currentQuestionKey = currentQuestionKey
        self.currentPDFPageIndex = currentPDFPageIndex
        self.extractionStateRaw = extractionState.rawValue
        self.lastErrorMessage = lastErrorMessage
        self.answers = answers
        self.drawings = drawings
    }

    var extractionState: WorkbookExtractionState {
        get { WorkbookExtractionState(rawValue: extractionStateRaw) ?? .failed }
        set { extractionStateRaw = newValue.rawValue }
    }

    var sortedAnswers: [AnswerItem] {
        answers.sorted {
            if $0.sortIndex == $1.sortIndex {
                return $0.questionKey.localizedStandardCompare($1.questionKey) == .orderedAscending
            }
            return $0.sortIndex < $1.sortIndex
        }
    }

    var unresolvedReviewCount: Int {
        answers.lazy.filter { $0.reviewState == .needsReview }.count
    }
}

@Model
final class AnswerItem {
    @Attribute(.unique) var id: UUID
    var questionKey: String
    var answerText: String
    var sortIndex: Int
    var sourcePageIndex: Int
    var sourceX: Double
    var sourceY: Double
    var sourceWidth: Double
    var sourceHeight: Double
    var confidence: Double
    var reviewStateRaw: String
    var workbook: Workbook?

    init(
        id: UUID = UUID(),
        questionKey: String,
        answerText: String,
        sortIndex: Int,
        sourcePageIndex: Int,
        sourceBounds: NormalizedBounds = .zero,
        confidence: Double,
        reviewState: AnswerReviewState,
        workbook: Workbook? = nil
    ) {
        self.id = id
        self.questionKey = questionKey
        self.answerText = answerText
        self.sortIndex = sortIndex
        self.sourcePageIndex = sourcePageIndex
        self.sourceX = sourceBounds.x
        self.sourceY = sourceBounds.y
        self.sourceWidth = sourceBounds.width
        self.sourceHeight = sourceBounds.height
        self.confidence = confidence
        self.reviewStateRaw = reviewState.rawValue
        self.workbook = workbook
    }

    var sourceBounds: NormalizedBounds {
        get {
            NormalizedBounds(
                x: sourceX,
                y: sourceY,
                width: sourceWidth,
                height: sourceHeight
            )
        }
        set {
            sourceX = newValue.x
            sourceY = newValue.y
            sourceWidth = newValue.width
            sourceHeight = newValue.height
        }
    }

    var reviewState: AnswerReviewState {
        get { AnswerReviewState(rawValue: reviewStateRaw) ?? .needsReview }
        set { reviewStateRaw = newValue.rawValue }
    }
}

@Model
final class PageDrawing {
    @Attribute(.unique) var id: UUID
    var pageIndex: Int
    var updatedAt: Date
    @Attribute(.externalStorage) var drawingData: Data
    var workbook: Workbook?

    init(
        id: UUID = UUID(),
        pageIndex: Int,
        updatedAt: Date = .now,
        drawingData: Data,
        workbook: Workbook? = nil
    ) {
        self.id = id
        self.pageIndex = pageIndex
        self.updatedAt = updatedAt
        self.drawingData = drawingData
        self.workbook = workbook
    }
}

struct NormalizedBounds: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    static let zero = NormalizedBounds(x: 0, y: 0, width: 0, height: 0)
}

enum PDFAnswerCompanionSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Workbook.self, AnswerItem.self, PageDrawing.self]
    }
}

enum PDFAnswerCompanionMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [PDFAnswerCompanionSchemaV1.self]
    }

    static var stages: [MigrationStage] { [] }
}
