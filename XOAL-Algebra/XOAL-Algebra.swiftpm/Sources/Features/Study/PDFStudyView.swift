import PDFKit
import PencilKit
import SwiftUI

enum DrawingTool: String, CaseIterable, Identifiable, Sendable {
    case pen
    case highlighter
    case eraser
    case lasso

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .pen: "pencil.tip"
        case .highlighter: "highlighter"
        case .eraser: "eraser"
        case .lasso: "lasso"
        }
    }

    var label: String {
        switch self {
        case .pen: "펜"
        case .highlighter: "형광펜"
        case .eraser: "지우개"
        case .lasso: "올가미"
        }
    }
}
enum DrawingInkColor: String, CaseIterable, Identifiable, Sendable {
    case indigo
    case black
    case red
    case gray

    var id: String { rawValue }

    var label: String {
        switch self {
        case .indigo: "인디고"
        case .black: "검정"
        case .red: "빨강"
        case .gray: "회색"
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .indigo: .deepIndigo
        case .black: .black
        case .red: .red
        case .gray: .gray
        }
    }

    var uiColor: UIColor {
        switch self {
        case .indigo: UIColor(red: 45 / 255, green: 50 / 255, blue: 80 / 255, alpha: 1)
        case .black: .black
        case .red: .systemRed
        case .gray: .systemGray
        }
    }
}

struct DrawingCommandState: Equatable, Sendable {
    var undoToken = 0
    var redoToken = 0
    var clearToken = 0
    var flushToken = 0
}

struct PDFStudyView: UIViewRepresentable {
    let url: URL
    @Binding var currentPageIndex: Int
    let selectedTool: DrawingTool
    let selectedColor: DrawingInkColor
    let commands: DrawingCommandState
    let drawingDataForPage: @MainActor (Int) -> Data?
    let onDrawingChange: @MainActor (Int, Data) -> Void
    let onPageCountChange: @MainActor (Int) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.displaysPageBreaks = true
        view.pageBreakMargins = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        view.backgroundColor = UIColor.systemGroupedBackground
        view.pageOverlayViewProvider = context.coordinator
        context.coordinator.pdfView = view
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageDidChange(_:)),
            name: .PDFViewPageChanged,
            object: view
        )
        configureDocument(in: view, coordinator: context.coordinator)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        context.coordinator.parent = self

        if view.document?.documentURL != url {
            configureDocument(in: view, coordinator: context.coordinator)
        }

        context.coordinator.applyCurrentTool()
        context.coordinator.apply(commands: commands)

        if context.coordinator.lastReportedPageIndex != currentPageIndex,
           let page = view.document?.page(at: currentPageIndex) {
            context.coordinator.isProgrammaticPageChange = true
            view.go(to: page)
            context.coordinator.lastReportedPageIndex = currentPageIndex
            context.coordinator.isProgrammaticPageChange = false
        }
    }

    static func dismantleUIView(_ view: PDFView, coordinator: Coordinator) {
        coordinator.flushAllDrawings()
        NotificationCenter.default.removeObserver(coordinator)
        view.pageOverlayViewProvider = nil
    }

    private func configureDocument(in view: PDFView, coordinator: Coordinator) {
        guard let document = PDFDocument(url: url) else { return }
        view.document = document
        coordinator.reset(for: document)
        onPageCountChange(document.pageCount)

        let safeIndex = min(max(currentPageIndex, 0), max(document.pageCount - 1, 0))
        if let page = document.page(at: safeIndex) {
            view.go(to: page)
            coordinator.lastReportedPageIndex = safeIndex
        }
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency PDFPageOverlayViewProvider, PKCanvasViewDelegate {
        var parent: PDFStudyView
        weak var pdfView: PDFView?
        var lastReportedPageIndex = 0
        var isProgrammaticPageChange = false

        private var canvases: [Int: PKCanvasView] = [:]
        private var pageIndexByCanvas: [ObjectIdentifier: Int] = [:]
        private var saveTasks: [Int: Task<Void, Never>] = [:]
        private var lastCommands = DrawingCommandState()
        private var isRestoringDrawing = false

        init(parent: PDFStudyView) {
            self.parent = parent
        }

        func reset(for document: PDFDocument) {
            flushAllDrawings()
            canvases.removeAll()
            pageIndexByCanvas.removeAll()
            lastReportedPageIndex = min(parent.currentPageIndex, max(document.pageCount - 1, 0))
        }

        func pdfView(_ pdfView: PDFView, overlayViewFor page: PDFPage) -> UIView? {
            guard let document = pdfView.document else { return nil }
            let pageIndex = document.index(for: page)

            if let existing = canvases[pageIndex] {
                return existing
            }

            let canvas = PKCanvasView()
            canvas.backgroundColor = .clear
            canvas.isOpaque = false
            configureNonFingerDrawing(on: canvas)
            canvas.isScrollEnabled = false
            canvas.delegate = self

            if let data = parent.drawingDataForPage(pageIndex),
               let drawing = try? PKDrawing(data: data) {
                isRestoringDrawing = true
                canvas.drawing = drawing
                isRestoringDrawing = false
            }

            canvases[pageIndex] = canvas
            pageIndexByCanvas[ObjectIdentifier(canvas)] = pageIndex
            applyTool(to: canvas)
            return canvas
        }

        /// PencilKit에는 "손가락을 제외한 모든 입력" 정책이 따로 없다.
        /// 따라서 모든 입력을 활성화한 뒤 그리기 제스처에서 직접 화면 접촉
        /// (`.direct`, 즉 손가락과 수동식 정전식 펜)만 제외한다.
        /// Apple Pencil/인식 가능한 스타일러스(`.pencil`)와 포인터 계열 입력은
        /// 필기에 사용할 수 있고, 손가락 제스처는 바깥 PDFView가 스크롤과
        /// 확대/축소에 계속 사용한다.
        private func configureNonFingerDrawing(on canvas: PKCanvasView) {
            canvas.drawingPolicy = .anyInput
            canvas.drawingGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.pencil.rawValue),
                NSNumber(value: UITouch.TouchType.indirect.rawValue),
                NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)
            ]
            canvas.drawingGestureRecognizer.requiresExclusiveTouchType = true
        }

        func pdfView(_ pdfView: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
            guard let canvas = overlayView as? PKCanvasView,
                  let pageIndex = pageIndexByCanvas[ObjectIdentifier(canvas)] else { return }
            saveImmediately(canvas, pageIndex: pageIndex)
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isRestoringDrawing,
                  let pageIndex = pageIndexByCanvas[ObjectIdentifier(canvasView)] else { return }

            saveTasks[pageIndex]?.cancel()
            saveTasks[pageIndex] = Task { @MainActor [weak self, weak canvasView] in
                do {
                    try await Task.sleep(for: .milliseconds(400))
                    guard !Task.isCancelled, let self, let canvasView else { return }
                    self.saveImmediately(canvasView, pageIndex: pageIndex)
                } catch {
                    return
                }
            }
        }

        @objc func pageDidChange(_ notification: Notification) {
            guard !isProgrammaticPageChange,
                  let pdfView,
                  let page = pdfView.currentPage,
                  let document = pdfView.document else { return }
            let index = document.index(for: page)
            lastReportedPageIndex = index
            parent.currentPageIndex = index
        }

        func applyCurrentTool() {
            canvases.values.forEach(applyTool)
        }

        func apply(commands: DrawingCommandState) {
            defer { lastCommands = commands }
            guard let canvas = canvases[parent.currentPageIndex] else {
                if commands.flushToken != lastCommands.flushToken {
                    flushAllDrawings()
                }
                return
            }

            if commands.undoToken != lastCommands.undoToken {
                canvas.undoManager?.undo()
            }
            if commands.redoToken != lastCommands.redoToken {
                canvas.undoManager?.redo()
            }
            if commands.clearToken != lastCommands.clearToken {
                canvas.drawing = PKDrawing()
                saveImmediately(canvas, pageIndex: parent.currentPageIndex)
            }
            if commands.flushToken != lastCommands.flushToken {
                flushAllDrawings()
            }
        }

        func flushAllDrawings() {
            saveTasks.values.forEach { $0.cancel() }
            saveTasks.removeAll()
            for (pageIndex, canvas) in canvases {
                saveImmediately(canvas, pageIndex: pageIndex)
            }
        }

        private func applyTool(to canvas: PKCanvasView) {
            switch parent.selectedTool {
            case .pen:
                canvas.tool = PKInkingTool(.pen, color: parent.selectedColor.uiColor, width: 3)
            case .highlighter:
                canvas.tool = PKInkingTool(
                    .marker,
                    color: parent.selectedColor.uiColor.withAlphaComponent(0.45),
                    width: 18
                )
            case .eraser:
                canvas.tool = PKEraserTool(.vector)
            case .lasso:
                canvas.tool = PKLassoTool()
            }
        }

        private func saveImmediately(_ canvas: PKCanvasView, pageIndex: Int) {
            saveTasks[pageIndex]?.cancel()
            saveTasks[pageIndex] = nil
            parent.onDrawingChange(pageIndex, canvas.drawing.dataRepresentation())
        }
    }
}
