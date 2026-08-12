import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class StudySessionModel {
    let workbook: Workbook

    var currentAnswerIndex: Int
    var isAnswerVisible = false
    var questionEntry: String
    var questionEntryError: String?
    var currentPDFPageIndex: Int
    var pdfPageCount = 0
    var selectedTool: DrawingTool = .pen
    var selectedColor: DrawingInkColor = .indigo
    var drawingCommands = DrawingCommandState()
    var errorMessage: String?

    private let modelContext: ModelContext
    private let drawingStore: DrawingStore

    init(workbook: Workbook, modelContext: ModelContext) {
        self.workbook = workbook
        self.modelContext = modelContext
        self.drawingStore = DrawingStore(modelContext: modelContext, workbook: workbook)

        let sorted = workbook.sortedAnswers
        let index = sorted.firstIndex(where: { $0.questionKey == workbook.currentQuestionKey }) ?? 0
        let safeIndex = min(index, max(sorted.count - 1, 0))
        currentAnswerIndex = safeIndex
        questionEntry = sorted.indices.contains(safeIndex)
            ? sorted[safeIndex].questionKey
            : ""
        currentPDFPageIndex = max(workbook.currentPDFPageIndex, 0)
        workbook.lastOpenedAt = .now
        try? modelContext.save()
    }

    var answers: [AnswerItem] { workbook.sortedAnswers }

    var currentAnswer: AnswerItem? {
        guard answers.indices.contains(currentAnswerIndex) else { return nil }
        return answers[currentAnswerIndex]
    }

    var canGoPrevious: Bool { currentAnswerIndex > 0 }
    var canGoNext: Bool { currentAnswerIndex + 1 < answers.count }

    func toggleAnswer() {
        guard currentAnswer != nil else { return }
        isAnswerVisible.toggle()
    }

    func goPrevious() {
        guard canGoPrevious else { return }
        selectAnswer(at: currentAnswerIndex - 1)
    }

    func goNext() {
        guard canGoNext else { return }
        selectAnswer(at: currentAnswerIndex + 1)
    }

    @discardableResult
    func jumpToQuestion() -> Bool {
        let normalized = QuestionKeyNormalizer().normalize(questionEntry)
        guard let index = answers.firstIndex(where: { $0.questionKey == normalized }) else {
            questionEntryError = "내장 예시 정답에 포함된 문제 번호가 아닙니다."
            return false
        }
        questionEntryError = nil
        selectAnswer(at: index)
        return true
    }

    func updatePDFPage(_ pageIndex: Int) {
        let safePage = max(pageIndex, 0)
        guard currentPDFPageIndex != safePage else { return }
        currentPDFPageIndex = safePage
        workbook.currentPDFPageIndex = safePage
        persistWorkbook()
    }

    func updatePageCount(_ count: Int) {
        pdfPageCount = max(count, 0)
        if pdfPageCount > 0, currentPDFPageIndex >= pdfPageCount {
            updatePDFPage(pdfPageCount - 1)
        }
    }

    func drawingData(for pageIndex: Int) -> Data? {
        drawingStore.drawingData(for: pageIndex)
    }

    func saveDrawing(_ data: Data, pageIndex: Int) {
        do {
            try drawingStore.save(data, for: pageIndex)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func undoDrawing() { drawingCommands.undoToken += 1 }
    func redoDrawing() { drawingCommands.redoToken += 1 }
    func clearDrawing() { drawingCommands.clearToken += 1 }
    func flushDrawings() { drawingCommands.flushToken += 1 }

    func synchronizeAnswers() {
        let sorted = answers
        guard !sorted.isEmpty else {
            currentAnswerIndex = 0
            questionEntry = ""
            isAnswerVisible = false
            workbook.currentQuestionKey = nil
            persistWorkbook()
            return
        }

        if let savedKey = workbook.currentQuestionKey,
           let savedIndex = sorted.firstIndex(where: { $0.questionKey == savedKey }) {
            currentAnswerIndex = savedIndex
        } else {
            currentAnswerIndex = min(currentAnswerIndex, sorted.count - 1)
            workbook.currentQuestionKey = sorted[currentAnswerIndex].questionKey
        }
        questionEntry = sorted[currentAnswerIndex].questionKey
        isAnswerVisible = false
        questionEntryError = nil
        persistWorkbook()
    }

    private func selectAnswer(at index: Int) {
        guard answers.indices.contains(index) else { return }
        currentAnswerIndex = index
        questionEntry = answers[index].questionKey
        isAnswerVisible = false
        questionEntryError = nil
        workbook.currentQuestionKey = answers[index].questionKey
        workbook.lastOpenedAt = .now
        persistWorkbook()
    }

    private func persistWorkbook() {
        do {
            try modelContext.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
