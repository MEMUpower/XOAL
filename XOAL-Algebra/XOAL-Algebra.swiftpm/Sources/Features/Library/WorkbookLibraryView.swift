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
                        Label("등록된 대수 문제집이 없습니다", systemImage: "function")
                    } description: {
                        Text("Xistory 대수 문제집 PDF만 선택하면 검증된 예시 정답이 자동으로 적용됩니다. 답지는 필요하지 않습니다.")
                    } actions: {
                        Button("대수 문제집 추가", systemImage: "plus") {
                            isImportPresented = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        Section {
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
                        } footer: {
                            Text("내장 정답: \(BuiltInAlgebraAnswerCatalog.coverageSummary)")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("XOAL-Algebra")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("대수 문제집 추가", systemImage: "plus") {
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
                Button("문제집과 필기 삭제", role: .destructive) {
                    guard let workbook = workbookPendingDeletion else { return }
                    delete(workbook)
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("앱에 복사된 문제집 PDF와 필기만 삭제합니다. 파일 앱의 원본 PDF는 유지됩니다.")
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
            Image(systemName: "function")
                .font(.title2)
                .foregroundStyle(Color.deepIndigo)
                .frame(width: 46, height: 56)
                .background(Color.deepIndigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 5) {
                Text(workbook.title)
                    .font(.headline)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Label("내장 정답", systemImage: "checkmark.shield")
                    Text("\(workbook.answers.count)문항")
                    if let current = workbook.currentQuestionKey {
                        Text("현재 \(current)")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }

            Spacer()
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
            StudyWorkspaceView(workbook: workbook)
        } else {
            ContentUnavailableView("문제집을 찾을 수 없습니다", systemImage: "exclamationmark.triangle")
        }
    }
}
