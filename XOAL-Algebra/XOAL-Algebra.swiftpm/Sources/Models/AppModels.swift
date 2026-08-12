import Foundation
@preconcurrency import SwiftData

@Model
final class Workbook {
    @Attribute(.unique) var id: UUID
    var title: String
    var problemPDFPath: String
    var catalogID: String
    var createdAt: Date
    var lastOpenedAt: Date
    var currentQuestionKey: String?
    var currentPDFPageIndex: Int

    @Relationship(deleteRule: .cascade, inverse: \AnswerItem.workbook)
    var answers: [AnswerItem]

    @Relationship(deleteRule: .cascade, inverse: \PageDrawing.workbook)
    var drawings: [PageDrawing]

    init(
        id: UUID = UUID(),
        title: String,
        problemPDFPath: String,
        catalogID: String = BuiltInAlgebraAnswerCatalog.id,
        createdAt: Date = .now,
        lastOpenedAt: Date = .now,
        currentQuestionKey: String? = nil,
        currentPDFPageIndex: Int = 0,
        answers: [AnswerItem] = [],
        drawings: [PageDrawing] = []
    ) {
        self.id = id
        self.title = title
        self.problemPDFPath = problemPDFPath
        self.catalogID = catalogID
        self.createdAt = createdAt
        self.lastOpenedAt = lastOpenedAt
        self.currentQuestionKey = currentQuestionKey
        self.currentPDFPageIndex = currentPDFPageIndex
        self.answers = answers
        self.drawings = drawings
    }

    var sortedAnswers: [AnswerItem] {
        answers.sorted {
            if $0.sortIndex == $1.sortIndex {
                return $0.questionKey.localizedStandardCompare($1.questionKey) == .orderedAscending
            }
            return $0.sortIndex < $1.sortIndex
        }
    }
}

@Model
final class AnswerItem {
    @Attribute(.unique) var id: UUID
    var questionKey: String
    var answerText: String
    var sortIndex: Int
    var unitTitle: String
    var isMockExam: Bool
    var workbook: Workbook?

    init(
        id: UUID = UUID(),
        questionKey: String,
        answerText: String,
        sortIndex: Int,
        unitTitle: String,
        isMockExam: Bool,
        workbook: Workbook? = nil
    ) {
        self.id = id
        self.questionKey = questionKey
        self.answerText = answerText
        self.sortIndex = sortIndex
        self.unitTitle = unitTitle
        self.isMockExam = isMockExam
        self.workbook = workbook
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

enum XOALAlgebraSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Workbook.self, AnswerItem.self, PageDrawing.self]
    }
}

enum XOALAlgebraMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [XOALAlgebraSchemaV1.self]
    }

    static var stages: [MigrationStage] { [] }
}
