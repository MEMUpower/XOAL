import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ImportWorkbookSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var model = ImportWorkbookModel()
    @State private var problemURL: URL?
    @State private var title = BuiltInAlgebraAnswerCatalog.title
    @State private var didConfirmEdition = false
    @State private var isFileImporterPresented = false
    @State private var importTask: Task<Void, Never>?

    private var isWorking: Bool {
        model.phase == .copying || model.phase == .seedingAnswers
    }

    private var canStart: Bool {
        problemURL != nil
            && didConfirmEdition
            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && model.phase == .selecting
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("문제집") {
                    Button {
                        isFileImporterPresented = true
                    } label: {
                        LabeledContent {
                            Text(problemURL?.lastPathComponent ?? "선택")
                                .foregroundStyle(problemURL == nil ? Color.accentColor : Color.secondary)
                                .lineLimit(1)
                        } label: {
                            Label("Xistory 대수 문제집 PDF", systemImage: "doc.text")
                                .foregroundStyle(.primary)
                        }
                    }
                    .disabled(isWorking)
                }

                Section("내장 정답") {
                    LabeledContent("교재") {
                        Text(BuiltInAlgebraAnswerCatalog.title)
                    }
                    LabeledContent("버전") {
                        Text(BuiltInAlgebraAnswerCatalog.edition)
                    }
                    LabeledContent("검증된 예시") {
                        Text("\(BuiltInAlgebraAnswerCatalog.expectedEntryCount)문항")
                            .monospacedDigit()
                    }
                    Label("답지 PDF 업로드와 OCR 분석이 필요하지 않습니다.", systemImage: "checkmark.shield.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                    Text(BuiltInAlgebraAnswerCatalog.coverageSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("문제집 이름") {
                    TextField("Xistory 고2 대수", text: $title)
                        .textInputAutocapitalization(.never)
                }

                Section("교재 확인") {
                    Toggle("선택한 PDF가 Xistory 고2 대수 문제집입니다", isOn: $didConfirmEdition)
                    Text("다른 교재나 다른 연도의 PDF를 선택하면 내장 문제 번호와 정답이 맞지 않을 수 있습니다.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if isWorking {
                    Section("등록 중") {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(model.phase == .copying
                                 ? "문제집 PDF를 안전하게 저장하는 중…"
                                 : "검증된 내장 정답을 적용하는 중…")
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
            .navigationTitle("대수 문제집 등록")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isWorking)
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
                    .accessibilityLabel(isWorking ? "가져오기 취소" : "닫기")
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        startImport()
                    } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canStart)
                    .accessibilityLabel("문제집 등록")
                }
            }
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: false
            ) { result in
                do {
                    guard let url = try result.get().first else { return }
                    problemURL = url
                    didConfirmEdition = false
                    if title == BuiltInAlgebraAnswerCatalog.title {
                        let filename = url.deletingPathExtension().lastPathComponent
                        if !filename.isEmpty {
                            title = filename
                        }
                    }
                    model.errorMessage = nil
                } catch {
                    model.errorMessage = error.localizedDescription
                }
            }
            .onChange(of: model.phase) { _, phase in
                if phase == .completed {
                    dismiss()
                }
            }
        }
    }

    private func startImport() {
        guard let problemURL else { return }
        importTask = Task {
            await model.run(
                problemURL: problemURL,
                title: title,
                modelContext: modelContext
            )
            importTask = nil
        }
    }
}
