import SwiftData
import SwiftUI

struct StudyWorkspaceView: View {
    @Environment(\.modelContext) private var modelContext
    let workbook: Workbook

    var body: some View {
        StudyWorkspaceContent(workbook: workbook, modelContext: modelContext)
    }
}

private struct StudyWorkspaceContent: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    @State private var session: StudySessionModel
    @State private var problemPDFURL: URL?
    @State private var isQuestionPopoverPresented = false
    @State private var isClearConfirmationPresented = false
    @State private var isCatalogInfoPresented = false
    @State private var isWideLayout = false

    private let fileStore = WorkbookFileStore()

    init(workbook: Workbook, modelContext: ModelContext) {
        _session = State(initialValue: StudySessionModel(workbook: workbook, modelContext: modelContext))
    }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let problemPDFURL {
                    PDFStudyView(
                        url: problemPDFURL,
                        currentPageIndex: Binding(
                            get: { session.currentPDFPageIndex },
                            set: { session.updatePDFPage($0) }
                        ),
                        selectedTool: session.selectedTool,
                        selectedColor: session.selectedColor,
                        commands: session.drawingCommands,
                        drawingDataForPage: { session.drawingData(for: $0) },
                        onDrawingChange: { pageIndex, data in
                            session.saveDrawing(data, pageIndex: pageIndex)
                        },
                        onPageCountChange: { session.updatePageCount($0) }
                    )
                } else {
                    ProgressView("문제집을 여는 중…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(AppTheme.workspace)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                QuickRevealBar(
                    session: session,
                    isWide: proxy.size.width >= 900,
                    isQuestionPopoverPresented: $isQuestionPopoverPresented
                )
                .padding(.horizontal, proxy.size.width >= 900 ? 28 : 12)
                .padding(.vertical, 10)
            }
            .onAppear {
                isWideLayout = proxy.size.width >= 900
            }
            .onChange(of: proxy.size.width) { _, width in
                isWideLayout = width >= 900
            }
        }
        .navigationTitle(session.workbook.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(session.workbook.title)
                        .font(.headline)
                        .lineLimit(1)
                    if !pageSubtitle.isEmpty {
                        Text(pageSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .accessibilityElement(children: .combine)
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                ForEach(DrawingTool.allCases) { tool in
                    Button {
                        session.selectedTool = tool
                    } label: {
                        Image(systemName: tool.symbol)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .tint(session.selectedTool == tool ? Color.deepIndigo : Color.secondary)
                    .accessibilityLabel(tool.label)
                    .accessibilityAddTraits(session.selectedTool == tool ? .isSelected : [])
                }

                if isWideLayout {
                    ForEach(DrawingInkColor.allCases) { color in
                        Button {
                            session.selectedColor = color
                        } label: {
                            Image(systemName: session.selectedColor == color ? "circle.inset.filled" : "circle.fill")
                                .foregroundStyle(color.swiftUIColor)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .accessibilityLabel("\(color.label) 필기 색상")
                        .accessibilityAddTraits(session.selectedColor == color ? .isSelected : [])
                    }
                } else {
                    Menu {
                        ForEach(DrawingInkColor.allCases) { color in
                            Button {
                                session.selectedColor = color
                            } label: {
                                Label(color.label, systemImage: session.selectedColor == color ? "checkmark.circle.fill" : "circle.fill")
                            }
                        }
                    } label: {
                        Image(systemName: "circle.fill")
                            .foregroundStyle(session.selectedColor.swiftUIColor)
                    }
                    .accessibilityLabel("필기 색상")
                }

                Button("실행 취소", systemImage: "arrow.uturn.backward") {
                    session.undoDrawing()
                }
                Button("다시 실행", systemImage: "arrow.uturn.forward") {
                    session.redoDrawing()
                }

                Menu {
                    Button("현재 페이지 필기 지우기", systemImage: "trash", role: .destructive) {
                        isClearConfirmationPresented = true
                    }
                    Button("내장 정답 범위", systemImage: "checkmark.shield") {
                        isCatalogInfoPresented = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("더 보기")
            }
        }
        .task {
            do {
                problemPDFURL = try await fileStore.url(for: session.workbook.problemPDFPath)
            } catch {
                session.errorMessage = error.localizedDescription
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                session.flushDrawings()
            }
        }
        .confirmationDialog("현재 페이지의 필기를 모두 지울까요?", isPresented: $isClearConfirmationPresented) {
            Button("모두 지우기", role: .destructive) {
                session.clearDrawing()
            }
            Button("취소", role: .cancel) {}
        }
        .sheet(isPresented: $isCatalogInfoPresented) {
            CatalogInfoView()
                .presentationDetents([.medium])
        }
        .alert("문제집을 사용할 수 없습니다", isPresented: Binding(
            get: { session.errorMessage != nil },
            set: { if !$0 { session.errorMessage = nil } }
        )) {
            Button("닫기") { dismiss() }
        } message: {
            Text(session.errorMessage ?? "알 수 없는 오류")
        }
    }

    private var pageSubtitle: String {
        guard session.pdfPageCount > 0 else { return "" }
        return "\(session.currentPDFPageIndex + 1) / \(session.pdfPageCount)"
    }
}

private struct QuickRevealBar: View {
    @Bindable var session: StudySessionModel
    let isWide: Bool
    @Binding var isQuestionPopoverPresented: Bool

    var body: some View {
        Group {
            if isWide {
                ViewThatFits(in: .horizontal) {
                    fullBar
                    compactBar
                }
            } else {
                compactBar
            }
        }
    }

    private var fullBar: some View {
        HStack(spacing: 20) {
            navigationButton(
                title: "이전 문제",
                systemImage: "chevron.left",
                disabled: !session.canGoPrevious,
                action: session.goPrevious
            )

            Spacer(minLength: 20)

            questionButton
            answerButton.frame(minWidth: 220)
            answerValue.frame(minWidth: 180, maxWidth: 320)

            Spacer(minLength: 20)

            navigationButton(
                title: "다음 문제",
                systemImage: "chevron.right",
                iconOnRight: true,
                disabled: !session.canGoNext,
                action: session.goNext
            )
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .materialPanel()
    }

    private var compactBar: some View {
        HStack(spacing: 10) {
            Button(action: session.goPrevious) {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
            }
            .disabled(!session.canGoPrevious)
            .accessibilityLabel("이전 문제")

            questionButton
            answerButton.frame(maxWidth: .infinity)
            answerValue

            Button(action: session.goNext) {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 44)
            }
            .disabled(!session.canGoNext)
            .accessibilityLabel("다음 문제")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .materialPanel()
    }

    private var questionButton: some View {
        Button {
            isQuestionPopoverPresented = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(session.currentAnswer?.questionKey ?? "—")
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                Text("번")
                    .font(.body)
            }
            .foregroundStyle(.primary)
            .frame(minWidth: 112, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("현재 문제 \(session.currentAnswer?.questionKey ?? "없음")번, 번호 변경")
        .popover(isPresented: $isQuestionPopoverPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                Text("문제 번호로 이동")
                    .font(.headline)
                TextField("예: A-01 또는 M-A-01", text: $session.questionEntry)
                    .textFieldStyle(.roundedBorder)
                    .font(.title3.monospacedDigit())
                    .onSubmit {
                        if session.jumpToQuestion() {
                            isQuestionPopoverPresented = false
                        }
                    }
                if let error = session.questionEntryError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Button("이동", systemImage: "arrow.right") {
                    if session.jumpToQuestion() {
                        isQuestionPopoverPresented = false
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .frame(width: 280)
            .presentationCompactAdaptation(.popover)
        }
    }

    private var answerButton: some View {
        Button {
            withAnimation(.snappy) {
                session.toggleAnswer()
            }
        } label: {
            Label(session.isAnswerVisible ? "정답 숨기기" : "답 확인", systemImage: session.isAnswerVisible ? "eye.slash" : "eye")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(.deepIndigo)
        .disabled(session.currentAnswer == nil)
    }

    private var answerValue: some View {
        VStack(spacing: 2) {
            Text("정답")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(session.isAnswerVisible ? (session.currentAnswer?.answerText ?? "—") : "—")
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.65)
                .multilineTextAlignment(.center)
                .contentTransition(.numericText())
        }
        .frame(minWidth: 70, minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            session.isAnswerVisible
                ? "정답 \(session.currentAnswer?.answerText ?? "없음")"
                : "정답 숨김"
        )
    }

    private func navigationButton(
        title: String,
        systemImage: String,
        iconOnRight: Bool = false,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if !iconOnRight { Image(systemName: systemImage) }
                Text(title)
                if iconOnRight { Image(systemName: systemImage) }
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

private struct CatalogInfoView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("내장 정답") {
                    LabeledContent("교재", value: BuiltInAlgebraAnswerCatalog.title)
                    LabeledContent("버전", value: BuiltInAlgebraAnswerCatalog.edition)
                    LabeledContent("문항 수", value: "\(BuiltInAlgebraAnswerCatalog.expectedEntryCount)")
                }
                Section("수록 범위") {
                    Text(BuiltInAlgebraAnswerCatalog.coverageSummary)
                    Text("답지 PDF와 OCR 결과는 앱에 포함하지 않았습니다. 제공된 빠른 정답 원본을 확대해 직접 대조한 예시 데이터입니다.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("필기 입력") {
                    Label("Apple Pencil·인식 가능한 스타일러스·포인터", systemImage: "pencil.tip")
                    Label("손가락은 스크롤과 확대/축소 전용", systemImage: "hand.draw")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("정답 카탈로그")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
        }
    }
}
