import AnchorCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var pairing: PairingStore
    @EnvironmentObject private var session: HoldViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showImporter = false
    @State private var showPairOnDevice = false
    @State private var tunnelIP = TunnelConfig.targetIP
    @State private var localDevVPNInstalled = LocalDevVPN.isInstalled
    @Environment(\.scenePhase) private var scenePhase

    private var supportsOnDevicePairing: Bool {
        if #available(iOS 27.0, *) { return true }
        return false
    }

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label {
                        Text(pairing.hasPairingFile ? "Сопряжение есть" : "Нет сопряжения")
                    } icon: {
                        Image(systemName: pairing.hasPairingFile ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(pairing.hasPairingFile ? AnchorTheme.statusGood : AnchorTheme.statusWarn)
                    }

                    if supportsOnDevicePairing {
                        Button {
                            showPairOnDevice = true
                        } label: {
                            Label("Сопряжение на этом iPhone", systemImage: "iphone.gen3.radiowaves.left.and.right")
                        }
                    }

                    Button("Импортировать файл RPPairing…") { showImporter = true }
                    Button("Вставить RPPairing из буфера") {
                        do {
                            try pairing.importPairingFromClipboard()
                        } catch {
                            session.lastError = error.localizedDescription
                        }
                    }
                    if pairing.hasPairingFile {
                        Button("Удалить сопряжение", role: .destructive) {
                            try? pairing.removePairing()
                        }
                    }
                } header: {
                    Text("Сопряжение")
                } footer: {
                    Text(supportsOnDevicePairing
                         ? "На iOS 27 компьютер не нужен: нажми «Сопряжение на этом iPhone» и подтверди код в Настройках › Конфиденциальность и безопасность › Режим разработчика › Pair with Host. Файл сопряжения хранится только на телефоне и не попадает в бэкап."
                         : "Импортируй файл RPPairing, созданный один раз на компьютере через idevice_pair. Файл хранится только на телефоне и не попадает в бэкап.")
                }

                Section {
                    LabeledContent("Статус") {
                        Text(LocalDevVPN.isConnected ? "Подключён" : "Не подключён")
                            .foregroundStyle(LocalDevVPN.isConnected ? AnchorTheme.statusGood : AnchorTheme.statusWarn)
                    }
                    Button {
                        if localDevVPNInstalled {
                            LocalDevVPN.openInstalled()
                        } else {
                            LocalDevVPN.openAppStore()
                        }
                    } label: {
                        Label(
                            localDevVPNInstalled ? "Открыть LocalDevVPN" : "Скачать LocalDevVPN (App Store)",
                            systemImage: localDevVPNInstalled ? "lock.shield.fill" : "arrow.down.app.fill"
                        )
                    }
                    TextField("IP туннеля", text: $tunnelIP)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.numbersAndPunctuation)
                        .onSubmit { TunnelConfig.setTargetIP(tunnelIP) }
                } header: {
                    Text("Туннель LocalDevVPN")
                } footer: {
                    Text("LocalDevVPN должен быть подключён, пока держится точка. IP по умолчанию — 10.7.0.1. Первую точку лучше ставить на Wi‑Fi, дальше она держится и на мобильном интернете.")
                }

                Section {
                    Picker("Повторять точку", selection: $session.resendInterval) {
                        Text("каждые 3 с").tag(TimeInterval(3))
                        Text("каждые 5 с").tag(TimeInterval(5))
                        Text("каждые 10 с").tag(TimeInterval(10))
                    }
                    NavigationLink {
                        LogView(log: session.log)
                    } label: {
                        Label("Журнал", systemImage: "list.bullet.rectangle")
                    }
                } header: {
                    Text("Удержание")
                } footer: {
                    Text("Чем чаще повтор, тем быстрее Anchor замечает обрыв, но тем больше расход батареи.")
                }

                Section("Важно знать") {
                    Text("Не смахивай Anchor из многозадачности и не перезагружай телефон — удержание остановится. После перезапуска Anchor сам вернёт последнюю точку.")
                    Text("Приложения могут видеть, что геолокация подменена (флаг «симулированная»). Без джейлбрейка это не убрать.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)

                Section("О приложении") {
                    LabeledContent("Версия", value: appVersion)
                    Text("Anchor работает полностью на телефоне: без аккаунтов, аналитики и серверов. Основан на Locus (MIT) и библиотеке idevice (MIT).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Настройки")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Готово") {
                        TunnelConfig.setTargetIP(tunnelIP)
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showImporter) {
                PairingDocumentPicker(
                    onPick: { url in
                        showImporter = false
                        do {
                            try pairing.importPairing(from: url)
                        } catch {
                            session.lastError = error.localizedDescription
                        }
                    },
                    onCancel: { showImporter = false }
                )
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showPairOnDevice) {
                PairOnDeviceView()
                    .environmentObject(pairing)
            }
            .onAppear {
                localDevVPNInstalled = LocalDevVPN.isInstalled
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    localDevVPNInstalled = LocalDevVPN.isInstalled
                }
            }
        }
    }
}

struct LogView: View {
    let log: HoldLog
    @State private var entries: [LogEntry] = []

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd.MM HH:mm:ss"
        return f
    }()

    var body: some View {
        List {
            if entries.isEmpty {
                Text("Пока пусто. События удержания появятся здесь.")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(entries.enumerated().reversed()), id: \.offset) { _, entry in
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.formatter.string(from: entry.date))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Text(entry.message)
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("Журнал")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    entries = log.entries
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Обновить")
                ShareLink(item: log.exportText()) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Поделиться журналом")
            }
        }
        .onAppear { entries = log.entries }
    }
}

struct PlacesView: View {
    @EnvironmentObject private var session: HoldViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var placeToRename: SavedPlace?
    @State private var renameText = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Избранное") {
                    if session.favorites.isEmpty {
                        Text("Нажми звёздочку на карте, чтобы сохранить точку.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(session.favorites) { place in
                        placeButton(place)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    session.removeFavorite(place)
                                } label: {
                                    Label("Удалить", systemImage: "trash.fill")
                                }
                                Button {
                                    placeToRename = place
                                    renameText = place.name
                                } label: {
                                    Label("Переименовать", systemImage: "pencil")
                                }
                                .tint(.gray)
                            }
                    }
                }

                Section("Недавние") {
                    if session.recents.isEmpty {
                        Text("Здесь появятся точки, которые ты держал.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(session.recents) { place in
                        placeButton(place)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    session.removeRecent(place)
                                } label: {
                                    Label("Удалить", systemImage: "trash.fill")
                                }
                            }
                    }
                }
            }
            .navigationTitle("Места")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Готово") { dismiss() }
                }
            }
            .alert("Переименовать", isPresented: Binding(
                get: { placeToRename != nil },
                set: { if !$0 { placeToRename = nil } }
            )) {
                TextField("Название", text: $renameText)
                Button("Отмена", role: .cancel) { placeToRename = nil }
                Button("Сохранить") {
                    if let place = placeToRename {
                        session.renameFavorite(place, to: renameText)
                    }
                    placeToRename = nil
                }
            }
        }
    }

    /// Tapping a place holds it right away.
    private func placeButton(_ place: SavedPlace) -> some View {
        Button {
            session.hold(place.coordinate, name: place.name)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).foregroundStyle(.primary)
                Text(String(format: "%.5f, %.5f", place.latitude, place.longitude))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }
}
