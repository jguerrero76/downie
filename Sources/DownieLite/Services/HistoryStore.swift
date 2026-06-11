import Foundation

final class HistoryStore {
    private let fileManager = FileManager.default
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init() {
        guard let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            fileURL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".DownieLite/history.json")
            return
        }
        let directory = appSupport.appendingPathComponent("DownieLite", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("history.json")
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func load() -> [DownloadItem] {
        guard let data = try? Data(contentsOf: fileURL) else {
            return []
        }
        return (try? decoder.decode([DownloadItem].self, from: data)) ?? []
    }

    func save(_ items: [DownloadItem]) {
        guard let data = try? encoder.encode(items) else {
            return
        }
        try? data.write(to: fileURL, options: .atomic)
    }
}
