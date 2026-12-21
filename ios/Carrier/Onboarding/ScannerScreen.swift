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

/// The camera over the whole screen, with a frame that says where to hold the code and Cancel. It hands back the text of the first QR that is a server code and ignores any other.
struct ScannerScreen: View {
    let found: (String) -> Void
    let close: () -> Void

    var body: some View {
        ZStack {
            // no camera to draw in the Simulator, where fixture mode still shows the screen
            if DataScannerViewController.isSupported { QRScanner(found: found).ignoresSafeArea() }
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.75), location: 0.7)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 0) {
                Spacer(minLength: Tokens.Space.s16)
                ScanFrame()
                VStack(spacing: Tokens.Space.s8) {
                    Text(Copy.phoneScanTitle()).scaledFont(28, weight: .bold).accessibilityAddTraits(.isHeader)
                    Text(Copy.phoneScanHint()).scaledFont(17).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, Tokens.Space.s24).padding(.top, 50)
                Spacer(minLength: Tokens.Space.s16)
                Spacer(minLength: 0)
                Button(action: close) { Text(Copy.serverCancel()).scaledFont(17, weight: .semibold).frame(minWidth: 100) }
                    .buttonStyle(.glass).buttonBorderShape(.capsule).controlSize(.large)
                    // as high as the main button of the other screens
                    .padding(.bottom, 54)
            }
        }
        .foregroundStyle(.white)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
    }
}

/// The four rounded corners where the code goes, with a beam that runs between them (still with Reduce Motion).
private struct ScanFrame: View {
    @State private var low = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Corners().stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .overlay(alignment: .top) {
                Rectangle().fill(Color.blue).frame(height: 2).shadow(color: .blue, radius: 7).padding(.horizontal, Tokens.Space.s8)
                    .offset(y: reduceMotion ? 119 : low ? 218 : 20)
            }
            .frame(width: 240, height: 240)
            .onAppear { withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { low = true } }
            .accessibilityHidden(true)
    }

    private struct Corners: Shape {
        func path(in rect: CGRect) -> Path {
            let box = rect.insetBy(dx: 3, dy: 3), radius: CGFloat = 28, arm: CGFloat = 17
            var path = Path()
            // each corner: its point, and the direction into the frame along each side
            for (corner, x, y) in [
                (CGPoint(x: box.minX, y: box.minY), 1.0, 1.0), (CGPoint(x: box.maxX, y: box.minY), -1.0, 1.0),
                (CGPoint(x: box.maxX, y: box.maxY), -1.0, -1.0), (CGPoint(x: box.minX, y: box.maxY), 1.0, -1.0),
            ] {
                path.move(to: CGPoint(x: corner.x, y: corner.y + y * (radius + arm)))
                path.addArc(tangent1End: corner, tangent2End: CGPoint(x: corner.x + x * radius, y: corner.y), radius: radius)
                path.addLine(to: CGPoint(x: corner.x + x * (radius + arm), y: corner.y))
            }
            return path
        }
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
