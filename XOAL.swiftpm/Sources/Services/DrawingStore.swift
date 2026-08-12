import Foundation
import PencilKit
import SwiftData

@MainActor
final class DrawingStore {
    private let modelContext: ModelContext
    private let workbook: Workbook

    init(modelContext: ModelContext, workbook: Workbook) {
        self.modelContext = modelContext
        self.workbook = workbook
    }

    func drawingData(for pageIndex: Int) -> Data? {
        workbook.drawings.first(where: { $0.pageIndex == pageIndex })?.drawingData
    }

    func save(_ data: Data, for pageIndex: Int) throws {
        if let existing = workbook.drawings.first(where: { $0.pageIndex == pageIndex }) {
            guard existing.drawingData != data else { return }
            existing.drawingData = data
            existing.updatedAt = .now
        } else {
            let drawing = PageDrawing(
                pageIndex: pageIndex,
                drawingData: data,
                workbook: workbook
            )
            workbook.drawings.append(drawing)
            modelContext.insert(drawing)
        }
        try modelContext.save()
    }

    func clear(pageIndex: Int) throws {
        guard let drawing = workbook.drawings.first(where: { $0.pageIndex == pageIndex }) else { return }
        modelContext.delete(drawing)
        try modelContext.save()
    }
}
