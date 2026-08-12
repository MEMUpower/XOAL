import PDFKit
import SwiftData
import SwiftUI

struct AnswerReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var workbook: Workbook

    @State private var showAll = false
    @State private var answerPDFURL: URL?
    @State private var previewPageIndex: Int?
    @State private var errorMessage: String?

    private let fileStore = WorkbookFileStore()

    private var visibleAnswers: [AnswerItem] {
        workbook.sortedAnswers.filter { showAll || $0.reviewState == .needsReview }
    }

    private var canFinish: Bool {
        let normalizedKeys = workbook.answers.map {
            AnswerParser().normalizeQuestionKey($0.questionKey)
        }
        return !workbook.answers.isEmpty
            && workbook.unresolvedReviewCount == 0
            && normalizedKeys.allSatisfy { !$0.isEmpty }
            && Set(normalizedKeys).count == normalizedKeys.count
            && workbook.answers.allSatisfy {
                !$0.answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
    }

    var body: some View {
        List {
            Section {
                Toggle("자동 승인 항목도 보기", isOn: $showAll)
            } footer: {
                Text("OCR 신뢰도가 낮거나 번호가 중복·누락된 항목만 먼저 표시합니다.")
            }

            if visibleAnswers.isEmpty {
                ContentUnavailableView {
                    Label("검수할 항목이 없습니다", systemImage: "checkmark.circle")
                } description: {
                    Text(workbook.answers.isEmpty ? "정답을 직접 추가해 주세요." : "모든 정답이 확인되었습니다.")
                }
                .listRowBackground(Color.clear)
            } else {
                Section("정답") {
                    ForEach(visibleAnswers) { answer in
                        AnswerReviewRow(
                            answer: answer,
                            onPreview: { previewPageIndex = answer.sourcePageIndex },
                            onConfirm: { confirm(answer) }
                        )
                    }
                    .onDelete(perform: delete)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("정답 검수")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text("정답 검수")
                        .font(.headline)
                    Text("확인 필요 \(workbook.unresolvedReviewCount)개")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }

            ToolbarItem(placement: .topBarLeading) {
                Button("정답 추가", systemImage: "plus") {
                    addAnswer()
                }
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("학습 시작", systemImage: "checkmark") {
                    finishReview()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canFinish)
            }
        }
        .task {
            do {
                answerPDFURL = try await fileStore.url(for: workbook.answerPDFPath)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: Binding(
            get: { previewPageIndex != nil },
            set: { if !$0 { previewPageIndex = nil } }
        )) {
            NavigationStack {
                if let answerPDFURL, let previewPageIndex {
                    PDFPagePreview(url: answerPDFURL, pageIndex: previewPageIndex)
                        .navigationTitle("답지 \(previewPageIndex + 1)페이지")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("닫기", systemImage: "xmark") {
                                    self.previewPageIndex = nil
                                }
                            }
                        }
                } else {
                    ContentUnavailableView("미리보기를 열 수 없습니다", systemImage: "doc.badge.ellipsis")
                }
            }
        }
        .alert("저장할 수 없습니다", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "알 수 없는 오류")
        }
        .onDisappear {
            if !canFinish {
                workbook.extractionState = .needsReview
                try? modelContext.save()
            }
        }
    }

    private func addAnswer() {
        let nextSortIndex = (workbook.answers.map(\.sortIndex).max() ?? -1) + 1
        let item = AnswerItem(
            questionKey: "",
            answerText: "",
            sortIndex: nextSortIndex,
            sourcePageIndex: 0,
            confidence: 0,
            reviewState: .needsReview,
            workbook: workbook
        )
        modelContext.insert(item)
        workbook.answers.append(item)
        showAll = true
    }

    private func confirm(_ answer: AnswerItem) {
        let normalizedQuestionKey = AnswerParser().normalizeQuestionKey(answer.questionKey)
        guard !normalizedQuestionKey.isEmpty,
              !answer.answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "문제 번호와 정답을 모두 입력해 주세요."
            return
        }
        guard !workbook.answers.contains(where: {
            $0.id != answer.id
                && AnswerParser().normalizeQuestionKey($0.questionKey) == normalizedQuestionKey
        }) else {
            answer.reviewState = .needsReview
            errorMessage = "같은 문제 번호가 이미 등록되어 있습니다."
            return
        }

        answer.questionKey = normalizedQuestionKey
        answer.answerText = answer.answerText.trimmingCharacters(in: .whitespacesAndNewlines)
        answer.reviewState = answer.confidence > 0 ? .confirmed : .edited
        do {
            try modelContext.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(at offsets: IndexSet) {
        let answersToDelete = offsets.compactMap { index in
            visibleAnswers.indices.contains(index) ? visibleAnswers[index] : nil
        }
        for answer in answersToDelete {
            workbook.answers.removeAll { $0.id == answer.id }
            modelContext.delete(answer)
        }
        do {
            try modelContext.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func finishReview() {
        guard canFinish else {
            errorMessage = "중복되지 않은 문제 번호와 정답을 모두 확인해 주세요."
            return
        }
        workbook.extractionState = .ready
        workbook.currentQuestionKey = workbook.sortedAnswers.first?.questionKey
        workbook.lastOpenedAt = .now
        do {
            try modelContext.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct AnswerReviewRow: View {
    @Bindable var answer: AnswerItem
    let onPreview: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                TextField("번호", text: questionKeyBinding)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 110)
                    .accessibilityLabel("문제 번호")

                TextField("정답", text: answerTextBinding)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("정답")

                Button(action: onConfirm) {
                    Image(systemName: "checkmark")
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .accessibilityLabel("이 정답 확인")
            }

            HStack {
                if let reason = reviewReason {
                    Label(reason, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                } else {
                    Label("확인됨", systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                }

                Spacer()

                Text("신뢰도 \(Int(answer.confidence * 100))%")
                    .foregroundStyle(.secondary)

                Text("답지 \(answer.sourcePageIndex + 1)쪽")
                    .foregroundStyle(.secondary)

                Button("원본 보기", systemImage: "doc.text.image", action: onPreview)
                    .labelStyle(.titleAndIcon)
            }
            .font(.caption)
        }
        .padding(.vertical, 4)
    }

    private var questionKeyBinding: Binding<String> {
        Binding(
            get: { answer.questionKey },
            set: {
                answer.questionKey = $0
                answer.reviewState = .needsReview
            }
        )
    }

    private var answerTextBinding: Binding<String> {
        Binding(
            get: { answer.answerText },
            set: {
                answer.answerText = $0
                answer.reviewState = .needsReview
            }
        )
    }

    private var reviewReason: String? {
        answer.reviewState == .needsReview ? "확인이 필요합니다" : nil
    }
}

private struct PDFPagePreview: UIViewRepresentable {
    let url: URL
    let pageIndex: Int

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePage
        view.displayDirection = .vertical
        view.backgroundColor = .secondarySystemBackground
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
        if let page = view.document?.page(at: pageIndex), view.currentPage !== page {
            view.go(to: page)
        }
    }
}
