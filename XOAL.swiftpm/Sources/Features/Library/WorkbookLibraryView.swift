import SwiftData
import SwiftUI

struct WorkbookLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workbook.lastOpenedAt, order: .reverse) private var workbooks: [Workbook]

    @State private var isImportPresented = false
    @State private var workbookPendingDeletion: Workbook?
    @State private var deletionError: String?

    private let fileStore = WorkbookFileStore()

    var body: some View {
        NavigationStack {
            Group {
                if workbooks.isEmpty {
                    ContentUnavailableView {
                        Label("등록된 문제집이 없습니다", systemImage: "books.vertical")
                    } description: {
                        Text("문제집 PDF와 답지 PDF를 등록하면 바로 학습을 시작할 수 있습니다.")
                    } actions: {
                        Button("문제집 추가", systemImage: "plus") {
                            isImportPresented = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(workbooks) { workbook in
                            NavigationLink(value: workbook.id) {
                                WorkbookRow(workbook: workbook)
                            }
                            .swipeActions(edge: .trailing) {
                                Button("삭제", systemImage: "trash", role: .destructive) {
                                    workbookPendingDeletion = workbook
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("문제집")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("문제집 추가", systemImage: "plus") {
                        isImportPresented = true
                    }
                }
            }
            .sheet(isPresented: $isImportPresented) {
                ImportWorkbookSheet()
            }
            .navigationDestination(for: UUID.self) { workbookID in
                WorkbookDestinationView(workbookID: workbookID)
            }
            .confirmationDialog(
                "문제집을 삭제할까요?",
                isPresented: Binding(
                    get: { workbookPendingDeletion != nil },
                    set: { if !$0 { workbookPendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("문제집 및 필기 삭제", role: .destructive) {
                    guard let workbook = workbookPendingDeletion else { return }
                    delete(workbook)
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("앱에 복사된 PDF와 필기가 삭제됩니다. 파일 앱의 원본 PDF는 유지됩니다.")
            }
            .alert("삭제할 수 없습니다", isPresented: Binding(
                get: { deletionError != nil },
                set: { if !$0 { deletionError = nil } }
            )) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(deletionError ?? "알 수 없는 오류")
            }
        }
    }

    private func delete(_ workbook: Workbook) {
        workbookPendingDeletion = nil
        Task {
            do {
                try await fileStore.deleteFiles(for: workbook.id)
                modelContext.delete(workbook)
                try modelContext.save()
            } catch {
                deletionError = error.localizedDescription
            }
        }
    }
}

private struct WorkbookRow: View {
    let workbook: Workbook

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "doc.richtext.fill")
                .font(.title2)
                .foregroundStyle(Color.deepIndigo)
                .frame(width: 46, height: 56)
                .background(Color.deepIndigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 5) {
                Text(workbook.title)
                    .font(.headline)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text(workbook.extractionState.label)
                    if let current = workbook.currentQuestionKey {
                        Text("• \(current)번")
                    }
                    Text("• \(workbook.answers.count)개 정답")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }

            Spacer()

            if workbook.extractionState == .needsReview {
                Text("\(workbook.unresolvedReviewCount)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .foregroundStyle(.orange)
                    .background(.orange.opacity(0.12), in: Capsule())
                    .accessibilityLabel("검수 필요 \(workbook.unresolvedReviewCount)개")
            }
        }
        .padding(.vertical, 6)
    }
}

private struct WorkbookDestinationView: View {
    @Query private var workbooks: [Workbook]

    init(workbookID: UUID) {
        _workbooks = Query(filter: #Predicate<Workbook> { $0.id == workbookID })
    }

    var body: some View {
        if let workbook = workbooks.first {
            switch workbook.extractionState {
            case .ready:
                StudyWorkspaceView(workbook: workbook)
            case .needsReview:
                AnswerReviewView(workbook: workbook)
            case .pending, .extracting, .failed:
                WorkbookRecoveryView(workbook: workbook)
            }
        } else {
            ContentUnavailableView("문제집을 찾을 수 없습니다", systemImage: "exclamationmark.triangle")
        }
    }
}

private struct WorkbookRecoveryView: View {
    @Environment(\.modelContext) private var modelContext
    let workbook: Workbook

    @State private var isRetrying = false
    @State private var progress = 0.0
    @State private var completedPages = 0
    @State private var totalPages = 0
    @State private var errorMessage: String?
    @State private var retryTask: Task<Void, Never>?

    private let fileStore = WorkbookFileStore()
    private let extractor = AnswerExtractionService()

    var body: some View {
        ContentUnavailableView {
            Label(
                workbook.extractionState == .failed ? "답지 분석에 실패했습니다" : "답지 분석이 완료되지 않았습니다",
                systemImage: "doc.text.magnifyingglass"
            )
        } description: {
            if isRetrying {
                VStack(spacing: 8) {
                    ProgressView(value: progress)
                    Text("\(completedPages) / \(totalPages) 페이지")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: 260)
            } else {
                Text(errorMessage ?? workbook.lastErrorMessage ?? "분석을 다시 시작할 수 있습니다.")
            }
        } actions: {
            if isRetrying {
                Button("분석 취소", systemImage: "xmark") {
                    retryTask?.cancel()
                }
            } else {
                Button("다시 분석", systemImage: "arrow.clockwise") {
                    retry()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .navigationTitle(workbook.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func retry() {
        isRetrying = true
        progress = 0
        completedPages = 0
        totalPages = 0
        errorMessage = nil
        workbook.extractionState = .extracting
        try? modelContext.save()

        retryTask = Task {
            do {
                let answerURL = try await fileStore.url(for: workbook.answerPDFPath)
                let candidates = try await extractor.extract(from: answerURL) { value in
                    Task { @MainActor in
                        progress = value.fractionCompleted
                        completedPages = value.completedPages
                        totalPages = value.totalPages
                    }
                }

                workbook.answers.forEach(modelContext.delete)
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
                        workbook: workbook
                    )
                }
                items.forEach(modelContext.insert)
                workbook.answers = items
                workbook.currentQuestionKey = items.sorted(by: { $0.sortIndex < $1.sortIndex }).first?.questionKey
                workbook.extractionState = items.isEmpty || items.contains(where: { $0.reviewState == .needsReview })
                    ? .needsReview
                    : .ready
                workbook.lastErrorMessage = nil
                try modelContext.save()
            } catch is CancellationError {
                workbook.extractionState = .pending
                workbook.lastErrorMessage = "답지 분석이 취소되었습니다."
                errorMessage = workbook.lastErrorMessage
                try? modelContext.save()
            } catch {
                workbook.extractionState = .failed
                workbook.lastErrorMessage = error.localizedDescription
                errorMessage = error.localizedDescription
                try? modelContext.save()
            }
            isRetrying = false
            retryTask = nil
        }
    }
}
