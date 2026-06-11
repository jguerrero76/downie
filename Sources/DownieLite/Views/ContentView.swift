import SwiftUI

private enum HistoryFilter: String, CaseIterable, Identifiable {
    case all = "Todo"
    case completed = "Completadas"
    case failed = "Fallidas"
    case cancelled = "Canceladas"

    var id: String { rawValue }
}

struct ContentView: View {
    @ObservedObject var manager: DownloadManager

    var body: some View {
        ZStack {
            DownieTheme.appBackground.ignoresSafeArea()

            TabView {
                HomeView(manager: manager)
                    .tabItem {
                        Label("Inicio", systemImage: "link")
                    }

                QueueView(manager: manager)
                    .tabItem {
                        Label("Cola", systemImage: "arrow.down.circle")
                    }

                HistoryView(manager: manager)
                    .tabItem {
                        Label("Historial", systemImage: "clock")
                    }

                SettingsView(manager: manager)
                    .tabItem {
                        Label("Ajustes", systemImage: "gearshape")
                    }
            }
        }
        .frame(minWidth: 860, minHeight: 620)
        .alert("Aviso", isPresented: Binding(
            get: { manager.alertMessage != nil },
            set: { if !$0 { manager.alertMessage = nil } }
        )) {
            Button("Cerrar", role: .cancel) {}
        } message: {
            Text(manager.alertMessage ?? "")
        }
    }
}

private struct HomeView: View {
    @ObservedObject var manager: DownloadManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroHeader

                VStack(alignment: .leading, spacing: 14) {
                    Text("Nueva descarga")
                        .font(.system(.title3, design: .rounded, weight: .bold))

                    HStack(spacing: 12) {
                        TextField("https://youtube.com/watch?v=... o URL directa", text: $manager.draftURL)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.body, design: .rounded))
                            .onSubmit {
                                manager.enqueueDraft()
                            }

                        Button("Pegar") {
                            manager.pasteFromClipboard()
                        }
                        .buttonStyle(DownieSecondaryButtonStyle())

                        Button("Anadir URL") {
                            manager.enqueueDraft()
                        }
                        .buttonStyle(DowniePrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(20)
                .downiePanelStyle()

                HStack(spacing: 16) {
                    StatView(title: "Activas", value: "\(manager.activeItems.count)", icon: "bolt.fill")
                    StatView(title: "Totales", value: "\(manager.items.count)", icon: "tray.full.fill")
                    StatView(title: "Completadas", value: "\(manager.items.filter { $0.status == .completed }.count)", icon: "checkmark.circle.fill")
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Ultimas descargas")
                            .font(.system(.title3, design: .rounded, weight: .bold))
                        Spacer()
                        Button("Carpeta") {
                            manager.revealDownloadsFolder()
                        }
                        .buttonStyle(DownieSecondaryButtonStyle())
                    }

                    if manager.items.isEmpty {
                        EmptyCardView(
                            title: "Sin descargas",
                            message: "Pega una URL directa para empezar a descargar.",
                            symbol: "tray"
                        )
                    } else {
                        LazyVStack(spacing: 14) {
                            ForEach(Array(manager.items.prefix(5))) { item in
                                DownloadRow(item: item, manager: manager)
                            }
                        }
                    }
                }
                .padding(20)
                .downiePanelStyle()
            }
            .padding(24)
        }
    }

    private var heroHeader: some View {
        HStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(DownieTheme.heroGradient)
                    .frame(width: 108, height: 108)
                    .shadow(color: DownieTheme.shadow, radius: 18, y: 12)

                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(.white, DownieTheme.accentSoft)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("DownieLite")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text("Descargas directas con cola local, historial persistente y flujo de escritorio al estilo Capture.")
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(22)
        .downiePanelStyle()
    }
}

private struct QueueView: View {
    @ObservedObject var manager: DownloadManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Cola de descargas")
                    .font(.system(.title2, design: .rounded, weight: .bold))

                if manager.items.isEmpty {
                    EmptyCardView(
                        title: "No hay elementos en cola",
                        message: "Las nuevas URLs apareceran aqui con su progreso y acciones.",
                        symbol: "arrow.down.circle"
                    )
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(manager.items) { item in
                            DownloadRow(item: item, manager: manager)
                        }
                    }
                }
            }
            .padding(24)
        }
    }
}

private struct HistoryView: View {
    @ObservedObject var manager: DownloadManager
    @State private var filter: HistoryFilter = .all

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Historial")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Spacer()
                    Button("Limpiar historial") {
                        manager.clearHistory()
                    }
                    .buttonStyle(DownieSecondaryButtonStyle())
                    .disabled(!manager.canClearHistory)
                }

                Picker("Filtro", selection: $filter) {
                    ForEach(HistoryFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)

                if filteredHistoryItems.isEmpty {
                    EmptyCardView(
                        title: "Todavia no hay historial",
                        message: "Los elementos completados, fallidos o cancelados se mostraran aqui.",
                        symbol: "clock"
                    )
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(filteredHistoryItems) { item in
                            DownloadRow(item: item, manager: manager)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private var filteredHistoryItems: [DownloadItem] {
        switch filter {
        case .all:
            return manager.historyItems
        case .completed:
            return manager.historyItems.filter { $0.status == .completed }
        case .failed:
            return manager.historyItems.filter { $0.status == .failed }
        case .cancelled:
            return manager.historyItems.filter { $0.status == .cancelled }
        }
    }
}

private struct SettingsView: View {
    @ObservedObject var manager: DownloadManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Ajustes")
                    .font(.system(.title2, design: .rounded, weight: .bold))

                VStack(alignment: .leading, spacing: 18) {
                    LabeledContent("Carpeta destino") {
                        VStack(alignment: .trailing, spacing: 8) {
                            Text(manager.downloadDirectoryPath)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing)
                            Button("Cambiar carpeta") {
                                manager.chooseDownloadFolder()
                            }
                            .buttonStyle(DownieSecondaryButtonStyle())
                        }
                    }

                    LabeledContent("Descargas simultaneas") {
                        Stepper(value: $manager.maxConcurrentDownloads, in: 1...5) {
                            Text("\(manager.maxConcurrentDownloads)")
                        }
                        .frame(width: 120)
                    }

                    Toggle("Vigilar portapapeles", isOn: $manager.clipboardMonitoringEnabled)
                        .toggleStyle(.switch)
                }
                .padding(20)
                .downiePanelStyle()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Acciones rapidas")
                        .font(.system(.title3, design: .rounded, weight: .bold))

                    HStack(spacing: 12) {
                        Button("Mostrar descargas") {
                            manager.revealDownloadsFolder()
                        }
                        .buttonStyle(DownieSecondaryButtonStyle())

                        Button("Cancelar activas") {
                            manager.cancelAllActiveDownloads()
                        }
                        .buttonStyle(DownieSecondaryButtonStyle())
                        .disabled(!manager.canCancelAllActive)
                    }
                }
                .padding(20)
                .downiePanelStyle()
            }
            .padding(24)
        }
    }
}

private struct DownloadRow: View {
    let item: DownloadItem
    @ObservedObject var manager: DownloadManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.suggestedFilename)
                        .font(.system(.body, design: .rounded, weight: .semibold))
                    Text(item.sourceURL)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()
                statusBadge
            }

            ProgressView(value: item.progress)

            HStack {
                Text(progressLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                if item.status == .failed || item.status == .cancelled {
                    Button("Reintentar") {
                        manager.retry(item)
                    }
                    .buttonStyle(DownieSecondaryButtonStyle())
                }

                if item.status == .completed {
                    Button("Mostrar archivo") {
                        manager.revealFile(for: item)
                    }
                    .buttonStyle(DownieSecondaryButtonStyle())
                }

                if item.status.isTerminal {
                    Button("Eliminar") {
                        manager.remove(item)
                    }
                    .buttonStyle(DownieSecondaryButtonStyle())
                }

                if item.status == .queued || item.status == .downloading || item.status == .validating {
                    Button("Cancelar", role: .destructive) {
                        manager.cancel(item)
                    }
                    .buttonStyle(DownieSecondaryButtonStyle())
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(DownieTheme.rowSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(DownieTheme.rowBorder)
        )
        .shadow(color: DownieTheme.shadow, radius: 12, y: 8)
    }

    private var progressLabel: String {
        if let errorMessage = item.errorMessage, !errorMessage.isEmpty {
            return errorMessage
        }
        if let total = item.totalBytes, total > 0 {
            let written = ByteCountFormatter.string(fromByteCount: item.bytesWritten, countStyle: .file)
            let totalText = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
            return "\(written) de \(totalText)"
        }
        return item.status.rawValue.capitalized
    }

    @ViewBuilder
    private var statusBadge: some View {
        Text(item.status.rawValue.capitalized)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(backgroundColor.opacity(0.14), in: Capsule())
            .foregroundStyle(backgroundColor)
    }

    private var backgroundColor: Color {
        switch item.status {
        case .queued:
            return .orange
        case .validating, .downloading:
            return .blue
        case .completed:
            return .green
        case .failed:
            return .red
        case .cancelled:
            return .gray
        }
    }
}

private struct StatView: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(DownieTheme.accentStrong)
                .frame(width: 42, height: 42)
                .background(Color.white.opacity(0.86), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(value)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .downiePanelStyle()
    }
}

private struct EmptyCardView: View {
    let title: String
    let message: String
    let symbol: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(DownieTheme.heroGradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            Text(title)
                .font(.system(.title3, design: .rounded, weight: .bold))
            Text(message)
                .font(.system(.body, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .downiePanelStyle()
    }
}

private struct DowniePrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded, weight: .semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(DownieTheme.heroGradient.opacity(configuration.isPressed ? 0.85 : 1), in: Capsule())
            .foregroundStyle(.white)
            .shadow(color: DownieTheme.shadow.opacity(0.9), radius: 8, y: 6)
    }
}

private struct DownieSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(configuration.isPressed ? 0.7 : 0.84), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.7))
            )
            .foregroundStyle(DownieTheme.accentStrong)
    }
}
