import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class ImportWorkbookModel {
    enum Phase: Equatable {
        case selecting
        case copying
        case extracting
        case completed
    }

    var phase: Phase = .selecting
    var progress: Double = 0
    var completedPages = 0
    var totalPages = 0
    var errorMessage: String?
    var createdWorkbook: Workbook?

    private let fileStore: WorkbookFileStore
    private let extractor: any AnswerExtracting

    init(
        fileStore: WorkbookFileStore = WorkbookFileStore(),
        extractor: any AnswerExtracting = AnswerExtractionService()
    ) {
        self.fileStore = fileStore
        self.extractor = extractor
    }

    func run(
        problemURL: URL,
        answerURL: URL,
        title: String,
        modelContext: ModelContext
    ) async {
        errorMessage = nil
        progress = 0
        completedPages = 0
        totalPages = 0
        phase = .copying

        let workbookID = UUID()
        var workbook: Workbook?

        do {
            let imported = try await fileStore.importFiles(
                workbookID: workbookID,
                problemSource: problemURL,
                answerSource: answerURL
            )
            try Task.checkCancellation()

            let newWorkbook = Workbook(
                id: workbookID,
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                problemPDFPath: imported.problemRelativePath,
                answerPDFPath: imported.answerRelativePath,
                extractionState: .extracting
            )
            workbook = newWorkbook
            modelContext.insert(newWorkbook)
            try modelContext.save()

            phase = .extracting
            let storedAnswerURL = try await fileStore.url(for: imported.answerRelativePath)
            let candidates = try await extractor.extract(from: storedAnswerURL) { [weak self] value in
                Task { @MainActor in
                    self?.progress = value.fractionCompleted
                    self?.completedPages = value.completedPages
                    self?.totalPages = value.totalPages
                }
            }
            try Task.checkCancellation()

            let items = candidates.map { candidate in
                AnswerItem(
                    id: candidate.id,
                    questionKey: candidate.questionKey,
                    answerText: candidate.answerText,
                    sortIndex: candidate.sortIndex,
                    sourcePageIndex: candidate.sourcePageIndex,
                    sourceBounds: candidate.sourceBounds,
                    confidence: candidate.confidence,
                    reviewState: candidate.reviewState,
                    workbook: newWorkbook
                )
            }
            items.forEach(modelContext.insert)
            newWorkbook.answers = items
            newWorkbook.currentQuestionKey = items.sorted(by: { $0.sortIndex < $1.sortIndex }).first?.questionKey
            newWorkbook.extractionState = items.isEmpty || items.contains(where: { $0.reviewState == .needsReview })
                ? .needsReview
                : .ready
            newWorkbook.lastErrorMessage = nil
            try modelContext.save()

            progress = 1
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
                workbook.extractionState = .failed
                workbook.lastErrorMessage = error.localizedDescription
                try? modelContext.save()
            } else {
                try? await fileStore.deleteFiles(for: workbookID)
            }
            errorMessage = error.localizedDescription
            phase = .selecting
        }
    }
}
