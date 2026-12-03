import SwiftUI

@main
struct AnchorApp: App {
    @StateObject private var pairing: PairingStore
    @StateObject private var session: HoldViewModel
    @AppStorage(SetupGate.defaultsKey) private var setupComplete = false
    @State private var restored = false

    init() {
        let pairing = PairingStore()
        _pairing = StateObject(wrappedValue: pairing)
        _session = StateObject(wrappedValue: HoldViewModel(pairing: pairing))
    }

    /// Map when setup finished, or when already paired outside this walkthrough.
    private var showMap: Bool {
        setupComplete || (pairing.hasPairingFile && !SetupGate.isInProgress)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if showMap {
                    RootView()
                } else {
                    SetupFlowView(initialStep: SetupGate.initialStep(hasPairingFile: pairing.hasPairingFile)) {
                        SetupGate.markComplete()
                        setupComplete = true
                    }
                }
            }
            .environmentObject(session)
            .environmentObject(pairing)
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                handleIncoming(url)
            }
            .onAppear {
                if !setupComplete, pairing.hasPairingFile, !SetupGate.isInProgress {
                    SetupGate.markComplete()
                    setupComplete = true
                }
                if !restored {
                    restored = true
                    session.restoreIfNeeded()
                }
            }
        }
    }

    private func handleIncoming(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if ["plist", "mobiledevicepairing", "mobiledevicepair"].contains(ext) {
            try? pairing.importPairing(from: url)
        }
    }
}
