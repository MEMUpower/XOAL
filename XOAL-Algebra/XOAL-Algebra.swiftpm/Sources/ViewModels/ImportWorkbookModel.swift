import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class ImportWorkbookModel {
    enum Phase: Equatable {
        case selecting
        case copying
        case seedingAnswers
        case completed
    }

    var phase: Phase = .selecting
    var errorMessage: String?
    var createdWorkbook: Workbook?

    private let fileStore: WorkbookFileStore

    init(fileStore: WorkbookFileStore = WorkbookFileStore()) {
        self.fileStore = fileStore
    }

    func run(problemURL: URL, title: String, modelContext: ModelContext) async {
        errorMessage = nil
        phase = .copying

        let workbookID = UUID()
        var workbook: Workbook?

        do {
            let imported = try await fileStore.importProblem(
                workbookID: workbookID,
                problemSource: problemURL
            )
            try Task.checkCancellation()

            phase = .seedingAnswers
            let seeds = try BuiltInAlgebraAnswerCatalog.validatedEntries()
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let newWorkbook = Workbook(
                id: workbookID,
                title: cleanTitle.isEmpty ? BuiltInAlgebraAnswerCatalog.title : cleanTitle,
                problemPDFPath: imported.problemRelativePath
            )
            workbook = newWorkbook
            modelContext.insert(newWorkbook)

            let items = seeds.map { seed in
                AnswerItem(
                    questionKey: seed.questionKey,
                    answerText: seed.answerText,
                    sortIndex: seed.sortIndex,
                    unitTitle: seed.unitTitle,
                    isMockExam: seed.isMockExam,
                    workbook: newWorkbook
                )
            }
            items.forEach(modelContext.insert)
            newWorkbook.answers = items
            newWorkbook.currentQuestionKey = items.sorted(by: { $0.sortIndex < $1.sortIndex }).first?.questionKey
            try modelContext.save()

            createdWorkbook = newWorkbook
            phase = .completed
        } catch is CancellationError {
            if let workbook {
                modelContext.delete(workbook)
                try? modelContext.save()
            }
            try? await fileStore.deleteFiles(for: workbookID)
            phase = .selecting
        } catch {
            if let workbook {
                modelContext.delete(workbook)
                try? modelContext.save()
            }
            try? await fileStore.deleteFiles(for: workbookID)
            errorMessage = error.localizedDescription
            phase = .selecting
        }
    }
}
