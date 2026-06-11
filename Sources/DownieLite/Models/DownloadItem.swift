import Foundation

enum DownloadStatus: String, Codable, CaseIterable {
    case queued
    case validating
    case downloading
    case completed
    case failed
    case cancelled

    var isTerminal: Bool {
        switch self {
        case .completed, .failed, .cancelled:
            return true
        case .queued, .validating, .downloading:
            return false
        }
    }
}

struct DownloadItem: Identifiable, Codable, Equatable {
    let id: UUID
    var sourceURL: String
    var suggestedFilename: String
    var createdAt: Date
    var status: DownloadStatus
    var progress: Double
    var bytesWritten: Int64
    var totalBytes: Int64?
    var localPath: String?
    var errorMessage: String?

    init(
        id: UUID = UUID(),
        sourceURL: String,
        suggestedFilename: String,
        createdAt: Date = .now,
        status: DownloadStatus = .queued,
        progress: Double = 0,
        bytesWritten: Int64 = 0,
        totalBytes: Int64? = nil,
        localPath: String? = nil,
        errorMessage: String? = nil
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.suggestedFilename = suggestedFilename
        self.createdAt = createdAt
        self.status = status
        self.progress = progress
        self.bytesWritten = bytesWritten
        self.totalBytes = totalBytes
        self.localPath = localPath
        self.errorMessage = errorMessage
    }
}
