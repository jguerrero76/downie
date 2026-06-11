import SwiftUI

@main
struct DownieLiteApp: App {
    @StateObject private var manager = DownloadManager()

    var body: some Scene {
        MenuBarExtra("DownieLite", systemImage: "arrow.down.circle.fill") {
            MenuBarPanel(manager: manager)
        }

        .commands {
            CommandGroup(after: .newItem) {
                Button("Pegar y anadir URL") {
                    manager.pasteFromClipboard()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("Mostrar carpeta de descargas") {
                    manager.revealDownloadsFolder()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }

            CommandMenu("Descargas") {
                Button("Cancelar activas") {
                    manager.cancelAllActiveDownloads()
                }
                .disabled(!manager.canCancelAllActive)

                Button("Limpiar historial") {
                    manager.clearHistory()
                }
                .disabled(!manager.canClearHistory)
            }
        }
    }
}

private struct MenuBarPanel: View {
    @ObservedObject var manager: DownloadManager

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            urlComposer
            stats
            actions
            recentDownloads
        }
        .padding(14)
        .frame(width: 360)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("DownieLite")
                .font(.system(.headline, design: .rounded, weight: .bold))
            Text("Descargas directas desde la barra de estado")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var urlComposer: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("https://ejemplo.com/video.mp4", text: $manager.draftURL)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    manager.enqueueDraft()
                }

            HStack(spacing: 8) {
                Button("Pegar") {
                    manager.pasteFromClipboard()
                }

                Button("Anadir") {
                    manager.enqueueDraft()
                }
                .keyboardShortcut(.defaultAction)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var stats: some View {
        HStack(spacing: 8) {
            MenuStatPill(title: "Activas", value: "\(manager.activeItems.count)")
            MenuStatPill(title: "Completadas", value: "\(manager.completedCount)")
            MenuStatPill(title: "Total", value: "\(manager.items.count)")
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Vigilar portapapeles", isOn: $manager.clipboardMonitoringEnabled)

            HStack(spacing: 8) {
                Button("Carpeta") {
                    manager.revealDownloadsFolder()
                }

                Button("Cancelar") {
                    manager.cancelAllActiveDownloads()
                }
                .disabled(!manager.canCancelAllActive)

                Button("Limpiar") {
                    manager.clearHistory()
                }
                .disabled(!manager.canClearHistory)
            }
        }
    }

    private var recentDownloads: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text("Recientes")
                .font(.system(.subheadline, design: .rounded, weight: .bold))

            if manager.items.isEmpty {
                Text("Sin descargas recientes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(manager.items.prefix(5))) { item in
                        MenuBarDownloadRow(item: item, manager: manager)
                    }
                }
            }
        }
    }
}

private struct MenuStatPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(.body, design: .rounded, weight: .bold))
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct MenuBarDownloadRow: View {
    let item: DownloadItem
    @ObservedObject var manager: DownloadManager

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.suggestedFilename)
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .lineLimit(1)
                    Text(item.status.rawValue.capitalized)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if item.status == .completed {
                    Button {
                        manager.revealFile(for: item)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.borderless)
                }

                if item.status == .failed || item.status == .cancelled {
                    Button("↻") {
                        manager.retry(item)
                    }
                    .buttonStyle(.borderless)
                }
            }

            if item.status == .downloading || item.status == .validating || item.status == .queued {
                ProgressView(value: item.progress)
                    .controlSize(.small)
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
