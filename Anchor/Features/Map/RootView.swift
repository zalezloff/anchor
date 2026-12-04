import AnchorCore
import NetworkExtension
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var session: HoldViewModel
    @EnvironmentObject private var pairing: PairingStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @State private var showPlaces = false

    var body: some View {
        ZStack(alignment: .bottom) {
            MapHomeView()

            BottomControlsView(
                showSettings: $showSettings,
                showPlaces: $showPlaces
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: session.appMovedToBackground()
            case .active: session.appBecameActive()
            default: break
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showPlaces) {
            PlacesView()
        }
        .alert("Anchor", isPresented: Binding(
            get: { session.lastError != nil },
            set: { if !$0 { session.lastError = nil } }
        )) {
            Button("OK", role: .cancel) { session.lastError = nil }
        } message: {
            Text(session.lastError ?? "")
        }
    }
}

struct StatusBarView: View {
    @EnvironmentObject private var session: HoldViewModel
    @Environment(\.scenePhase) private var scenePhase

    @State private var tunnelConnected = LocalDevVPN.isConnected

    private var needsVPN: Bool {
        session.state == .idle && !session.releasePending && !tunnelConnected
    }

    private var color: Color {
        if needsVPN { return AnchorTheme.statusWarn }
        if session.state == .idle && session.releasePending { return AnchorTheme.statusWarn }
        switch session.state {
        case .idle: return Color.primary.opacity(0.55)
        case .holding: return AnchorTheme.statusGood
        case .connecting, .reconnecting: return AnchorTheme.statusWarn
        case .lost: return AnchorTheme.statusBad
        }
    }

    private func title(at now: Date) -> String {
        if needsVPN { return "Подключи LocalDevVPN" }
        if session.state == .idle && session.releasePending { return "Возвращаю реальную геолокацию…" }
        switch session.state {
        case .idle: return "Не держится"
        case .connecting: return "Подключаюсь…"
        case .holding(let since): return "Держится · \(Self.duration(now.timeIntervalSince(since)))"
        case .reconnecting: return "Переподключение…"
        case .lost: return "Слетела — восстанавливаю"
        }
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600
        let m = (total % 3600) / 60
        if h > 0 { return "\(h) ч \(m) мин" }
        if m > 0 { return "\(m) мин" }
        return "\(total) с"
    }

    var body: some View {
        Group {
            if needsVPN {
                Button(action: LocalDevVPN.openOrInstall) { statusContent }
                    .buttonStyle(.plain)
            } else {
                statusContent
            }
        }
        .onAppear { refreshTunnel() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshTunnel() }
        }
        .onChange(of: session.state) { _, _ in refreshTunnel() }
        .onReceive(NotificationCenter.default.publisher(for: .NEVPNStatusDidChange)) { _ in
            refreshTunnel()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                refreshTunnel()
            }
        }
    }

    private var statusContent: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(spacing: 10) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                    .shadow(color: color.opacity(0.7), radius: 4)

                Text(title(at: context.date))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if needsVPN {
                    Image(systemName: "lock.shield.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AnchorTheme.accent)
                } else if let held = session.heldPoint {
                    Text(String(format: "%.4f, %.4f", held.latitude, held.longitude))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .anchorGlass(.clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func refreshTunnel() {
        tunnelConnected = LocalDevVPN.isConnected
    }
}

struct BottomControlsView: View {
    @EnvironmentObject private var session: HoldViewModel
    @Binding var showSettings: Bool
    @Binding var showPlaces: Bool

    private let trayShape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    /// The pin differs from the point being held: offer to move the hold there.
    private var pinMoved: Bool {
        guard let pin = session.pin, let held = session.heldPoint else { return false }
        return abs(pin.latitude - held.latitude) > 0.000_01 || abs(pin.longitude - held.longitude) > 0.000_01
    }

    var body: some View {
        VStack(spacing: 10) {
            if session.isHolding {
                Text("Не смахивай Anchor из многозадачности — иначе удержание остановится.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            HStack(spacing: 10) {
                trayIcon("gearshape.fill", label: "Настройки") { showSettings = true }
                trayIcon("star.fill", label: "Места") { showPlaces = true }

                if session.isHolding {
                    if pinMoved, let pin = session.pin {
                        primaryButton("Сюда", fill: AnchorTheme.accent, foreground: .black) {
                            session.hold(pin)
                        }
                    }
                    primaryButton("Вернуть реальную", fill: AnchorTheme.danger, foreground: .white) {
                        session.release()
                    }
                } else {
                    primaryButton("Держать здесь", fill: AnchorTheme.accent, foreground: .black) {
                        guard let pin = session.pin else {
                            session.lastError = "Сначала поставь точку: тапни по карте или найди адрес."
                            return
                        }
                        session.hold(pin)
                    }
                }
            }
        }
        .padding(14)
        .anchorGlass(.regular, in: trayShape)
        .contentShape(trayShape)
    }

    private func primaryButton(_ title: String, fill: Color, foreground: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func trayIcon(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.primary.opacity(0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct IconButton: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .anchorGlass(.interactive, in: Circle())
        .foregroundStyle(.primary)
    }
}
