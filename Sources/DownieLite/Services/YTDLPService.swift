import Foundation

enum YTDLPError: LocalizedError {
    case notInstalled
    case downloadFailed(String)

    var errorDescription: String? {
        switch self {
        case .notInstalled:
            return "yt-dlp no está instalado. Instálalo con: brew install yt-dlp"
        case .downloadFailed(let msg):
            return msg.isEmpty ? "Error desconocido al descargar con yt-dlp." : msg
        }
    }
}

struct YTDLPProgress {
    let percent: Double
    let bytesWritten: Int64
    let totalBytes: Int64?
}

// Mutable state shared between the pipe handlers; protected by a lock.
private final class DownloadState: @unchecked Sendable {
    private let lock = NSLock()
    private var _outputBuffer = ""
    private var _errorBuffer = ""
    private var _destinationPath: String?

    var destinationPath: String? { lock.withLock { _destinationPath } }
    var errorOutput: String { lock.withLock { _errorBuffer } }

    func appendOutput(_ text: String) -> [String] {
        lock.withLock {
            _outputBuffer += text
            var lines = _outputBuffer.components(separatedBy: "\n")
            _outputBuffer = lines.removeLast()
            return lines
        }
    }

    func appendError(_ text: String) {
        lock.withLock { _errorBuffer += text }
    }

    func setDestination(_ path: String, preferMerger: Bool) {
        lock.withLock {
            if preferMerger || _destinationPath == nil {
                _destinationPath = path
            }
        }
    }
}

final class YTDLPService: @unchecked Sendable {
    private static let executablePaths = [
        "/opt/homebrew/bin/yt-dlp",
        "/usr/local/bin/yt-dlp",
        "/usr/bin/yt-dlp"
    ]

    static func findExecutable() -> String? {
        executablePaths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var isAvailable: Bool { findExecutable() != nil }

    private(set) var process: Process?

    func download(
        url: URL,
        outputDirectory: String,
        onProgress: @escaping @Sendable (YTDLPProgress) -> Void
    ) async throws -> String {
        guard let execPath = YTDLPService.findExecutable() else {
            throw YTDLPError.notInstalled
        }

        return try await withCheckedThrowingContinuation { continuation in
            let proc = Process()
            self.process = proc
            proc.executableURL = URL(fileURLWithPath: execPath)
            proc.arguments = [
                url.absoluteString,
                "-o", "\(outputDirectory)/%(title)s.%(ext)s",
                "--newline",
                "--no-playlist",
                "-f", "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best",
                "--merge-output-format", "mp4"
            ]

            let outputPipe = Pipe()
            let errorPipe = Pipe()
            proc.standardOutput = outputPipe
            proc.standardError = errorPipe

            let state = DownloadState()

            outputPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
                let lines = state.appendOutput(text)
                for line in lines {
                    if line.contains("[Merger] Merging formats into"),
                       let range = line.range(of: "\""),
                       let endRange = line.range(of: "\"", range: range.upperBound..<line.endIndex) {
                        state.setDestination(String(line[range.upperBound..<endRange.lowerBound]), preferMerger: true)
                    } else if line.hasPrefix("[download] Destination:") {
                        let path = line.replacingOccurrences(of: "[download] Destination:", with: "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        state.setDestination(path, preferMerger: false)
                    }
                    if let progress = Self.parseProgress(from: line) {
                        onProgress(progress)
                    }
                }
            }

            errorPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if let text = String(data: data, encoding: .utf8) {
                    state.appendError(text)
                }
            }

            proc.terminationHandler = { p in
                outputPipe.fileHandleForReading.readabilityHandler = nil
                errorPipe.fileHandleForReading.readabilityHandler = nil

                if p.terminationReason == .uncaughtSignal || p.terminationStatus == 15 {
                    continuation.resume(throwing: NSError(
                        domain: NSURLErrorDomain,
                        code: NSURLErrorCancelled,
                        userInfo: nil
                    ))
                } else if p.terminationStatus == 0, let path = state.destinationPath {
                    continuation.resume(returning: path)
                } else {
                    let msg = state.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: YTDLPError.downloadFailed(msg))
                }
            }

            do {
                try proc.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    private static func parseProgress(from line: String) -> YTDLPProgress? {
        guard line.contains("[download]"), line.contains("%") else { return nil }
        let parts = line.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        guard let percentStr = parts.first(where: { $0.hasSuffix("%") }),
              let percent = Double(percentStr.dropLast()) else { return nil }

        var totalBytes: Int64? = nil
        if let ofIdx = parts.firstIndex(of: "of"), ofIdx + 1 < parts.count {
            totalBytes = parseSizeString(parts[ofIdx + 1])
        }
        let bytesWritten = totalBytes.map { Int64(Double($0) * percent / 100.0) } ?? 0
        return YTDLPProgress(percent: percent / 100.0, bytesWritten: bytesWritten, totalBytes: totalBytes)
    }

    private static func parseSizeString(_ s: String) -> Int64? {
        let units: [(String, Double)] = [
            ("GiB", 1_073_741_824), ("MiB", 1_048_576), ("KiB", 1_024), ("B", 1)
        ]
        for (unit, multiplier) in units {
            if s.hasSuffix(unit), let value = Double(s.dropLast(unit.count)) {
                return Int64(value * multiplier)
            }
        }
        return nil
    }
}
