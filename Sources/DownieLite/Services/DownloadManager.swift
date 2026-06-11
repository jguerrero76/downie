import AppKit
import Combine
import Foundation

@MainActor
final class DownloadManager: NSObject, ObservableObject {
    private enum DefaultsKeys {
        static let downloadDirectoryPath = "downloadDirectoryPath"
        static let maxConcurrentDownloads = "maxConcurrentDownloads"
        static let clipboardMonitoringEnabled = "clipboardMonitoringEnabled"
    }

    @Published private(set) var items: [DownloadItem] = []
    @Published var draftURL: String = ""
    @Published var alertMessage: String?
    @Published var downloadDirectoryPath: String {
        didSet { UserDefaults.standard.set(downloadDirectoryPath, forKey: DefaultsKeys.downloadDirectoryPath) }
    }
    @Published var maxConcurrentDownloads: Int {
        didSet {
            UserDefaults.standard.set(maxConcurrentDownloads, forKey: DefaultsKeys.maxConcurrentDownloads)
            startQueuedDownloadsIfPossible()
        }
    }
    @Published var clipboardMonitoringEnabled: Bool {
        didSet {
            UserDefaults.standard.set(clipboardMonitoringEnabled, forKey: DefaultsKeys.clipboardMonitoringEnabled)
            configureClipboardMonitoring()
        }
    }

    private let inspector = LinkInspector()
    private let historyStore = HistoryStore()
    private var session: URLSession!
    private var taskToItemID: [Int: UUID] = [:]
    private var itemToTask: [UUID: URLSessionDownloadTask] = [:]
    private var itemToYTDLP: [UUID: YTDLPService] = [:]
    private var clipboardTimer: Timer?
    private var lastKnownPasteboardChangeCount: Int
    private var lastProcessedClipboardURL: String?

    override init() {
        let defaultDownloadPath = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? NSHomeDirectory()
        self.downloadDirectoryPath = UserDefaults.standard.string(forKey: DefaultsKeys.downloadDirectoryPath) ?? defaultDownloadPath
        let storedConcurrency = UserDefaults.standard.integer(forKey: DefaultsKeys.maxConcurrentDownloads)
        self.maxConcurrentDownloads = storedConcurrency > 0 ? storedConcurrency : 2
        self.clipboardMonitoringEnabled = UserDefaults.standard.object(forKey: DefaultsKeys.clipboardMonitoringEnabled) as? Bool ?? false
        self.lastKnownPasteboardChangeCount = NSPasteboard.general.changeCount
        super.init()
        items = historyStore.load().sorted { $0.createdAt > $1.createdAt }

        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = true
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        configureClipboardMonitoring()
        ingestCurrentClipboardIfNeeded()
    }

    var activeItems: [DownloadItem] {
        items.filter { $0.status == .downloading || $0.status == .validating }
    }

    var historyItems: [DownloadItem] {
        items.filter(\.status.isTerminal)
    }

    var completedCount: Int {
        items.filter { $0.status == .completed }.count
    }

    var canClearHistory: Bool {
        !historyItems.isEmpty
    }

    var canCancelAllActive: Bool {
        !activeItems.isEmpty
    }

    func enqueueDraft() {
        let input = draftURL
        draftURL = ""
        enqueue(urlString: input)
    }

    func pasteFromClipboard() {
        guard let clipboardString = NSPasteboard.general.string(forType: .string), !clipboardString.isEmpty else {
            alertMessage = "No hay texto util en el portapapeles."
            return
        }
        draftURL = clipboardString
        enqueueDraft()
    }

    func enqueue(urlString: String) {
        do {
            let result = try inspector.inspect(rawInput: urlString)
            let item = DownloadItem(
                sourceURL: result.normalizedURL.absoluteString,
                suggestedFilename: result.suggestedFilename,
                status: .queued,
                engine: result.engine
            )
            items.insert(item, at: 0)
            lastProcessedClipboardURL = result.normalizedURL.absoluteString
            persist()
            startQueuedDownloadsIfPossible()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func retry(_ item: DownloadItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].status = .queued
        items[index].progress = 0
        items[index].bytesWritten = 0
        items[index].totalBytes = nil
        items[index].localPath = nil
        items[index].errorMessage = nil
        persist()
        startQueuedDownloadsIfPossible()
    }

    func cancel(_ item: DownloadItem) {
        itemToTask[item.id]?.cancel()
        itemToYTDLP[item.id]?.process?.terminate()
        complete(itemID: item.id, status: .cancelled, errorMessage: nil, localPath: nil)
    }

    func revealFile(for item: DownloadItem) {
        guard let localPath = item.localPath else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: localPath)])
    }

    func revealDownloadsFolder() {
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: downloadDirectoryPath)
    }

    func clearHistory() {
        items.removeAll { $0.status.isTerminal }
        persist()
    }

    func remove(_ item: DownloadItem) {
        items.removeAll { $0.id == item.id }
        persist()
    }

    func cancelAllActiveDownloads() {
        let currentActive = activeItems
        currentActive.forEach { cancel($0) }
    }

    func chooseDownloadFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Seleccionar"

        if panel.runModal() == .OK, let url = panel.url {
            downloadDirectoryPath = url.path
        }
    }

    private func startQueuedDownloadsIfPossible() {
        while activeItems.count < maxConcurrentDownloads,
              let next = items.last(where: { $0.status == .queued }) {
            beginDownload(for: next.id)
        }
    }

    private func beginDownload(for itemID: UUID) {
        guard let index = items.firstIndex(where: { $0.id == itemID }),
              let remoteURL = URL(string: items[index].sourceURL) else {
            return
        }

        if items[index].engine == .ytdlp {
            beginYTDLPDownload(for: itemID, remoteURL: remoteURL)
        } else {
            items[index].status = .validating
            persist()
            Task {
                await validateAndStartDownload(for: itemID, remoteURL: remoteURL)
            }
        }
    }

    private func beginYTDLPDownload(for itemID: UUID, remoteURL: URL) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        items[index].status = .downloading
        persist()

        let service = YTDLPService()
        itemToYTDLP[itemID] = service
        let outputDir = downloadDirectoryPath

        Task {
            do {
                let localPath = try await service.download(
                    url: remoteURL,
                    outputDirectory: outputDir,
                    onProgress: { [weak self] progress in
                        Task { @MainActor [weak self] in
                            self?.updateItem(itemID) { item in
                                item.bytesWritten = progress.bytesWritten
                                item.totalBytes = progress.totalBytes
                                item.progress = progress.percent
                            }
                        }
                    }
                )
                let filename = URL(fileURLWithPath: localPath).lastPathComponent
                updateItem(itemID) { item in item.suggestedFilename = filename }
                complete(itemID: itemID, status: .completed, errorMessage: nil, localPath: localPath)
            } catch {
                let nsError = error as NSError
                if nsError.code == NSURLErrorCancelled { return }
                complete(itemID: itemID, status: .failed, errorMessage: error.localizedDescription, localPath: nil)
            }
            itemToYTDLP[itemID] = nil
        }
    }

    private func uniqueDestinationURL(for filename: String) -> URL {
        let baseDirectory = URL(fileURLWithPath: downloadDirectoryPath, isDirectory: true)
        let candidate = baseDirectory.appendingPathComponent(filename)
        guard FileManager.default.fileExists(atPath: candidate.path) else {
            return candidate
        }

        let ext = candidate.pathExtension
        let stem = candidate.deletingPathExtension().lastPathComponent
        let parent = candidate.deletingLastPathComponent()

        for index in 1...999 {
            let nextName = ext.isEmpty ? "\(stem)-\(index)" : "\(stem)-\(index).\(ext)"
            let nextURL = parent.appendingPathComponent(nextName)
            if !FileManager.default.fileExists(atPath: nextURL.path) {
                return nextURL
            }
        }

        return parent.appendingPathComponent(UUID().uuidString + "-" + filename)
    }

    private func updateItem(_ itemID: UUID, mutate: (inout DownloadItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        mutate(&items[index])
        persist()
    }

    private func validateAndStartDownload(for itemID: UUID, remoteURL: URL) async {
        do {
            let validatedFilename = try await validateRemoteMedia(for: remoteURL)
            guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }

            items[index].suggestedFilename = validatedFilename
            items[index].status = .downloading

            let task = session.downloadTask(with: remoteURL)
            taskToItemID[task.taskIdentifier] = itemID
            itemToTask[itemID] = task
            task.resume()
            persist()
        } catch {
            complete(itemID: itemID, status: .failed, errorMessage: error.localizedDescription, localPath: nil)
        }
    }

    private func validateRemoteMedia(for remoteURL: URL) async throws -> String {
        var request = URLRequest(url: remoteURL)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 20

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw LinkInspectorError.unsupportedResource
            }
            return try parseRemoteValidation(response: httpResponse, remoteURL: remoteURL)
        } catch {
            var fallbackRequest = URLRequest(url: remoteURL)
            fallbackRequest.httpMethod = "GET"
            fallbackRequest.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            fallbackRequest.timeoutInterval = 20

            let (_, response) = try await URLSession.shared.data(for: fallbackRequest)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw error
            }
            return try parseRemoteValidation(response: httpResponse, remoteURL: remoteURL)
        }
    }

    private func parseRemoteValidation(response: HTTPURLResponse, remoteURL: URL) throws -> String {
        guard (200...299).contains(response.statusCode) || response.statusCode == 206 else {
            throw NSError(domain: "DownieLite.RemoteValidation", code: response.statusCode, userInfo: [
                NSLocalizedDescriptionKey: "El servidor devolvio estado \(response.statusCode)."
            ])
        }

        if !inspector.looksLikeSupportedMedia(contentType: response.mimeType) {
            let ext = remoteURL.pathExtension.lowercased()
            guard !ext.isEmpty, inspector.supportedExtensions.contains(ext) else {
                throw LinkInspectorError.unsupportedResource
            }
        }

        return inspector.suggestedFilename(from: response, fallbackURL: remoteURL)
    }

    private func configureClipboardMonitoring() {
        clipboardTimer?.invalidate()
        clipboardTimer = nil

        guard clipboardMonitoringEnabled else { return }

        ingestCurrentClipboardIfNeeded()

        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkClipboardForURL()
            }
        }
    }

    private func ingestCurrentClipboardIfNeeded() {
        guard let rawString = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawString.isEmpty else {
            return
        }

        do {
            let result = try inspector.inspect(rawInput: rawString)
            guard rawString != lastProcessedClipboardURL else { return }
            guard !items.contains(where: { $0.sourceURL == result.normalizedURL.absoluteString }) else {
                lastProcessedClipboardURL = result.normalizedURL.absoluteString
                return
            }

            draftURL = result.normalizedURL.absoluteString
            enqueueDraft()
        } catch {
            return
        }
    }

    private func checkClipboardForURL() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastKnownPasteboardChangeCount else { return }
        lastKnownPasteboardChangeCount = pasteboard.changeCount

        guard let rawString = pasteboard.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawString.isEmpty,
              rawString != lastProcessedClipboardURL else {
            return
        }

        do {
            let result = try inspector.inspect(rawInput: rawString)
            guard !items.contains(where: { $0.sourceURL == result.normalizedURL.absoluteString && !$0.status.isTerminal }) else {
                lastProcessedClipboardURL = result.normalizedURL.absoluteString
                return
            }
            draftURL = result.normalizedURL.absoluteString
            enqueueDraft()
        } catch {
            return
        }
    }

    private func complete(itemID: UUID, status: DownloadStatus, errorMessage: String?, localPath: String?) {
        updateItem(itemID) { item in
            item.status = status
            item.errorMessage = errorMessage
            item.localPath = localPath
            if status != .completed {
                item.progress = 0
            } else {
                item.progress = 1
            }
        }
        itemToTask[itemID] = nil
        itemToYTDLP[itemID] = nil
        taskToItemID = taskToItemID.filter { $0.value != itemID }
        startQueuedDownloadsIfPossible()
    }

    private func persist() {
        historyStore.save(items)
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        Task { @MainActor in
            guard let itemID = taskToItemID[downloadTask.taskIdentifier],
                  let item = items.first(where: { $0.id == itemID }) else {
                return
            }

            let destinationURL = uniqueDestinationURL(for: item.suggestedFilename)
            do {
                try FileManager.default.createDirectory(
                    at: destinationURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }
                try FileManager.default.moveItem(at: location, to: destinationURL)
                complete(itemID: itemID, status: .completed, errorMessage: nil, localPath: destinationURL.path)
            } catch {
                complete(itemID: itemID, status: .failed, errorMessage: error.localizedDescription, localPath: nil)
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        Task { @MainActor in
            guard let itemID = taskToItemID[downloadTask.taskIdentifier] else { return }
            updateItem(itemID) { item in
                item.bytesWritten = totalBytesWritten
                item.totalBytes = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : nil
                if totalBytesExpectedToWrite > 0 {
                    item.progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
                }
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let error else { return }
        Task { @MainActor in
            guard let itemID = taskToItemID[task.taskIdentifier] else { return }
            if (error as NSError).code == NSURLErrorCancelled {
                return
            }
            complete(itemID: itemID, status: .failed, errorMessage: error.localizedDescription, localPath: nil)
        }
    }
}
