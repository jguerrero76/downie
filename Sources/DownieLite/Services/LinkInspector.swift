import Foundation

struct LinkInspectionResult {
    let normalizedURL: URL
    let suggestedFilename: String
    let engine: DownloadEngine
}

enum LinkInspectorError: LocalizedError, Equatable {
    case invalidURL
    case unsupportedScheme
    case unsupportedResource

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "La URL no es valida."
        case .unsupportedScheme:
            return "Solo se admiten URLs http y https."
        case .unsupportedResource:
            return "Este MVP solo acepta URLs directas a archivos multimedia."
        }
    }
}

struct LinkInspector {
    let supportedExtensions = Set([
        "mp4", "m4v", "mov", "mkv", "webm",
        "mp3", "m4a", "aac", "wav", "flac"
    ])

    private let mimeTypeToExtension: [String: String] = [
        "video/mp4": "mp4",
        "video/quicktime": "mov",
        "video/webm": "webm",
        "video/x-matroska": "mkv",
        "audio/mpeg": "mp3",
        "audio/mp4": "m4a",
        "audio/aac": "aac",
        "audio/wav": "wav",
        "audio/flac": "flac"
    ]

    func inspect(rawInput: String) throws -> LinkInspectionResult {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme else {
            throw LinkInspectorError.invalidURL
        }
        guard scheme == "http" || scheme == "https" else {
            throw LinkInspectorError.unsupportedScheme
        }

        if let host = url.host?.lowercased(), isMediaPlatformHost(host) {
            return LinkInspectionResult(normalizedURL: url, suggestedFilename: "video.mp4", engine: .ytdlp)
        }

        let ext = url.pathExtension.lowercased()
        guard ext.isEmpty || supportedExtensions.contains(ext) else {
            throw LinkInspectorError.unsupportedResource
        }

        let fallbackExtension = ext.isEmpty ? "bin" : ext
        let filename = url.lastPathComponent.isEmpty ? "download.\(fallbackExtension)" : url.lastPathComponent
        return LinkInspectionResult(normalizedURL: url, suggestedFilename: filename, engine: .urlSession)
    }

    private func isMediaPlatformHost(_ host: String) -> Bool {
        let youtubeHosts: Set<String> = ["youtube.com", "www.youtube.com", "youtu.be", "m.youtube.com", "music.youtube.com"]
        let instagramHosts: Set<String> = ["instagram.com", "www.instagram.com"]
        return youtubeHosts.contains(host) || instagramHosts.contains(host)
    }

    func looksLikeSupportedMedia(contentType: String?) -> Bool {
        guard let normalized = normalizeContentType(contentType) else {
            return false
        }

        if normalized.hasPrefix("video/") || normalized.hasPrefix("audio/") {
            return true
        }

        return mimeTypeToExtension[normalized] != nil
    }

    func suggestedFilename(from response: HTTPURLResponse, fallbackURL: URL) -> String {
        if let contentDisposition = response.value(forHTTPHeaderField: "Content-Disposition"),
           let filename = parseFilename(fromContentDisposition: contentDisposition) {
            return filename
        }

        let ext = fallbackURL.pathExtension.lowercased()
        if !ext.isEmpty {
            return fallbackURL.lastPathComponent
        }

        if let normalized = normalizeContentType(response.mimeType),
           let mappedExt = mimeTypeToExtension[normalized] {
            let basename = fallbackURL.lastPathComponent.isEmpty ? "download" : fallbackURL.lastPathComponent
            return "\(basename).\(mappedExt)"
        }

        return fallbackURL.lastPathComponent.isEmpty ? "download.bin" : fallbackURL.lastPathComponent
    }

    private func normalizeContentType(_ contentType: String?) -> String? {
        guard let contentType else { return nil }
        return contentType
            .split(separator: ";", maxSplits: 1)
            .first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    }

    private func parseFilename(fromContentDisposition header: String) -> String? {
        let segments = header.split(separator: ";").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        for segment in segments {
            let lowercased = segment.lowercased()
            if lowercased.hasPrefix("filename*=") {
                let rawValue = String(segment.dropFirst("filename*=".count))
                let parts = rawValue.split(separator: "'", maxSplits: 2, omittingEmptySubsequences: false)
                if let encodedName = parts.last {
                    return encodedName.removingPercentEncoding
                }
            }

            if lowercased.hasPrefix("filename=") {
                let rawValue = String(segment.dropFirst("filename=".count))
                return rawValue.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }

        return nil
    }
}
