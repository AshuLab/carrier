import AVFoundation
import CarrierCore
import CarrierUI
import SwiftUI
import VisionKit

/// Whether the camera can read a server code, asked only when Scan code is tapped: the system's prompt comes then and never at launch.
enum ScanAccess {
    /// nil when it can; else why not: no scanner on this device (the Simulator), or the camera refused.
    @MainActor static func check() async -> ServerEntryModel.ScanProblem? {
        guard DataScannerViewController.isSupported else { return .unavailable }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined: if await AVCaptureDevice.requestAccess(for: .video) == false { return .refused }
        default: return .refused
        }
        return DataScannerViewController.isAvailable ? nil : .refused
    }
}

/// The camera over the whole screen, with Cancel and a line that says what to point it at. It hands back the text of the first QR that is a server code and ignores any other.
struct ScannerScreen: View {
    let found: (String) -> Void
    let close: () -> Void

    var body: some View {
        ZStack {
            QRScanner(found: found).ignoresSafeArea()
            VStack {
                HStack {
                    Button(action: close) { Text(Copy.serverCancel()).scaledFont(16, weight: .semibold).padding(.horizontal, Tokens.Space.s6) }
                        .buttonStyle(.glass).controlSize(.large)
                    Spacer()
                }
                Spacer()
                VStack(spacing: Tokens.Space.s4) {
                    Text(Copy.phoneScanTitle()).scaledFont(17, weight: .semibold).accessibilityAddTraits(.isHeader)
                    Text(Copy.phoneScanHint()).scaledFont(14).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(Tokens.Space.s16).frame(maxWidth: .infinity)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding(Tokens.Space.s16)
        }
        .background(Color.black)
    }
}

/// `DataScannerViewController` for QR codes, wrapped and nothing more.
private struct QRScanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true, isGuidanceEnabled: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if scanner.isScanning == false { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) { scanner.stopScanning() }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        private var handed = false

        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { read(addedItems) }
        func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) { read([item]) }

        private func read(_ items: [RecognizedItem]) {
            guard handed == false else { return }
            for case .barcode(let barcode) in items {
                guard let text = barcode.payloadStringValue, ServerCode(link: text) != nil else { continue }
                handed = true
                found(text)
                return
            }
        }
    }
}
