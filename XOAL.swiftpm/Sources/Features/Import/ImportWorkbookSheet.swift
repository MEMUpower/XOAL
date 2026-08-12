import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ImportWorkbookSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var model = ImportWorkbookModel()
    @State private var problemURL: URL?
    @State private var answerURL: URL?
    @State private var title = ""
    @State private var isFileImporterPresented = false
    @State private var fileImportRole: FileRole?
    @State private var importTask: Task<Void, Never>?

    private var canStart: Bool {
        problemURL != nil
            && answerURL != nil
            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && model.phase == .selecting
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("문제집") {
                    fileRow(
                        title: "문제집 PDF",
                        url: problemURL,
                        systemImage: "doc.text",
                        action: { presentFileImporter(for: .problem) }
                    )
                    fileRow(
                        title: "답지 PDF",
                        url: answerURL,
                        systemImage: "checkmark.circle",
                        action: { presentFileImporter(for: .answer) }
                    )
                }

                Section("문제집 이름") {
                    TextField("예: 수학 실전 모의고사", text: $title)
                        .textInputAutocapitalization(.never)
                }

                if model.phase == .copying || model.phase == .extracting {
                    Section("처리 중") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(model.phase == .copying ? "PDF를 안전하게 저장하는 중…" : "답지에서 정답을 찾는 중…")
                            ProgressView(value: model.progress)
                            if model.phase == .extracting {
                                Text("\(model.completedPages) / \(model.totalPages) 페이지 · 기기 내 처리")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                if let errorMessage = model.errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("문제집 추가")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(model.phase == .copying || model.phase == .extracting)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if let importTask {
                            importTask.cancel()
                        } else {
                            dismiss()
                        }
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(model.phase == .selecting ? "닫기" : "가져오기 취소")
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        startImport()
                    } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canStart)
                    .accessibilityLabel("PDF 등록 및 분석 시작")
                }
            }
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: false
            ) { result in
                guard let role = fileImportRole else { return }
                fileImportRole = nil
                apply(result, to: role)
            }
            .onChange(of: model.phase) { _, phase in
                if phase == .completed {
                    dismiss()
                }
            }
        }
    }

    private enum FileRole { case problem, answer }

    private func presentFileImporter(for role: FileRole) {
        fileImportRole = role
        isFileImporterPresented = true
    }

    private func fileRow(
        title: String,
        url: URL?,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            LabeledContent {
                Text(url?.lastPathComponent ?? "선택")
                    .foregroundStyle(url == nil ? Color.accentColor : Color.secondary)
                    .lineLimit(1)
            } label: {
                Label(title, systemImage: systemImage)
                    .foregroundStyle(.primary)
            }
        }
        .disabled(model.phase != .selecting)
    }

    private func apply(_ result: Result<[URL], Error>, to role: FileRole) {
        do {
            guard let url = try result.get().first else { return }
            switch role {
            case .problem:
                problemURL = url
                if title.isEmpty {
                    title = url.deletingPathExtension().lastPathComponent
                }
            case .answer:
                answerURL = url
            }
            model.errorMessage = nil
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }

    private func startImport() {
        guard let problemURL, let answerURL else { return }
        importTask = Task {
            await model.run(
                problemURL: problemURL,
                answerURL: answerURL,
                title: title,
                modelContext: modelContext
            )
            importTask = nil
        }
    }
}
