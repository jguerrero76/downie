import Foundation

enum DownloadEngine: String, Codable {
    case urlSession
    case ytdlp
}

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
    var engine: DownloadEngine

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
        errorMessage: String? = nil,
        engine: DownloadEngine = .urlSession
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
        self.engine = engine
    }

    // Decode with fallback for legacy items that lack the engine field
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        sourceURL = try c.decode(String.self, forKey: .sourceURL)
        suggestedFilename = try c.decode(String.self, forKey: .suggestedFilename)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        status = try c.decode(DownloadStatus.self, forKey: .status)
        progress = try c.decode(Double.self, forKey: .progress)
        bytesWritten = try c.decode(Int64.self, forKey: .bytesWritten)
        totalBytes = try c.decodeIfPresent(Int64.self, forKey: .totalBytes)
        localPath = try c.decodeIfPresent(String.self, forKey: .localPath)
        errorMessage = try c.decodeIfPresent(String.self, forKey: .errorMessage)
        engine = try c.decodeIfPresent(DownloadEngine.self, forKey: .engine) ?? .urlSession
    }
}
