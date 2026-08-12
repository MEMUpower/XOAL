import Foundation
import PDFKit

struct ImportedWorkbookFiles: Sendable {
    let problemRelativePath: String
    let answerRelativePath: String
}

enum WorkbookFileError: LocalizedError {
    case sameFile
    case accessDenied(String)
    case invalidPDF(String)
    case lockedPDF(String)
    case destinationAlreadyExists
    case missingStoredFile

    var errorDescription: String? {
        switch self {
        case .sameFile:
            "문제집과 답지는 서로 다른 PDF를 선택해야 합니다."
        case .accessDenied(let name):
            "‘\(name)’ 파일에 접근할 수 없습니다."
        case .invalidPDF(let name):
            "‘\(name)’ 파일은 열 수 있는 PDF가 아닙니다."
        case .lockedPDF(let name):
            "‘\(name)’ 파일은 암호로 잠겨 있습니다."
        case .destinationAlreadyExists:
            "같은 문제집 저장 공간이 이미 존재합니다."
        case .missingStoredFile:
            "앱에 저장된 PDF 파일을 찾을 수 없습니다."
        }
    }
}

actor WorkbookFileStore {
    private let fileManager = FileManager.default
    private let rootFolderName = "Workbooks"

    func importFiles(
        workbookID: UUID,
        problemSource: URL,
        answerSource: URL
    ) throws -> ImportedWorkbookFiles {
        guard problemSource.standardizedFileURL != answerSource.standardizedFileURL else {
            throw WorkbookFileError.sameFile
        }

        let root = try workbooksRootURL()
        let finalDirectory = root.appendingPathComponent(workbookID.uuidString, isDirectory: true)
        let stagingDirectory = root.appendingPathComponent("\(workbookID.uuidString).importing", isDirectory: true)

        guard !fileManager.fileExists(atPath: finalDirectory.path) else {
            throw WorkbookFileError.destinationAlreadyExists
        }

        try? fileManager.removeItem(at: stagingDirectory)
        try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)

        do {
            let problemDestination = stagingDirectory.appendingPathComponent("problem.pdf")
            let answerDestination = stagingDirectory.appendingPathComponent("answer.pdf")

            try copySecurityScopedPDF(from: problemSource, to: problemDestination)
            try copySecurityScopedPDF(from: answerSource, to: answerDestination)
            try fileManager.moveItem(at: stagingDirectory, to: finalDirectory)
        } catch {
            try? fileManager.removeItem(at: stagingDirectory)
            throw error
        }

        return ImportedWorkbookFiles(
            problemRelativePath: "\(workbookID.uuidString)/problem.pdf",
            answerRelativePath: "\(workbookID.uuidString)/answer.pdf"
        )
    }

    func url(for relativePath: String) throws -> URL {
        let candidate = try workbooksRootURL().appendingPathComponent(relativePath)
        guard fileManager.fileExists(atPath: candidate.path) else {
            throw WorkbookFileError.missingStoredFile
        }
        return candidate
    }

    func deleteFiles(for workbookID: UUID) throws {
        let directory = try workbooksRootURL().appendingPathComponent(workbookID.uuidString, isDirectory: true)
        guard fileManager.fileExists(atPath: directory.path) else { return }
        try fileManager.removeItem(at: directory)
    }

    private func workbooksRootURL() throws -> URL {
        let applicationSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let root = applicationSupport.appendingPathComponent(rootFolderName, isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func copySecurityScopedPDF(from source: URL, to destination: URL) throws {
        let didAccess = source.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                source.stopAccessingSecurityScopedResource()
            }
        }

        guard didAccess || source.isFileURL else {
            throw WorkbookFileError.accessDenied(source.lastPathComponent)
        }

        guard let document = PDFDocument(url: source), document.pageCount > 0 else {
            throw WorkbookFileError.invalidPDF(source.lastPathComponent)
        }
        guard !document.isLocked else {
            throw WorkbookFileError.lockedPDF(source.lastPathComponent)
        }

        try fileManager.copyItem(at: source, to: destination)
    }
}
