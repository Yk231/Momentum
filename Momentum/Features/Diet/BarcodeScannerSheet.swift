import SwiftUI
import VisionKit
import AVFoundation
import UIKit
internal import Vision

/// Live barcode scanner (VisionKit), with typed entry as a fallback for the Simulator,
/// devices without a supported camera, or when camera access was denied.
struct BarcodeScannerSheet: View {
    let onScan: (String) -> Void

    private enum CameraState { case checking, ready, unsupported, denied }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var camera = CameraState.checking
    @State private var typedCode = ""
    @FocusState private var typing: Bool

    private var typedBarcode: String? { Barcode.normalize(typedCode) }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Scan Barcode")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
                .safeAreaInset(edge: .bottom) { manualEntry }
        }
        .task { await checkCamera() }
    }

    @ViewBuilder private var content: some View {
        switch camera {
        case .checking:
            ProgressView()
        case .ready:
            DataScannerView { onScan($0) }
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    Text("Point the camera at a barcode")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.top, 12)
                }
        case .unsupported:
            ContentUnavailableView("Scanning unavailable",
                                   systemImage: "barcode.viewfinder",
                                   description: Text("This device can't scan barcodes. Type the numbers under the barcode instead."))
        case .denied:
            ContentUnavailableView {
                Label("Camera access is off", systemImage: "camera.fill")
            } description: {
                Text("Allow camera access in Settings to scan barcodes, or type the numbers below.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        }
    }

    private var manualEntry: some View {
        HStack {
            TextField("Or type the barcode number", text: $typedCode)
                .keyboardType(.numberPad)
                .focused($typing)
                .textFieldStyle(.roundedBorder)
            Button("Look up") {
                if let code = typedBarcode { onScan(code) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(typedBarcode == nil)
        }
        .padding()
        .background(.bar)
    }

    private func checkCamera() async {
        guard DataScannerViewController.isSupported else {
            camera = .unsupported
            return
        }
        // `isAvailable` stays false until the user has answered the camera prompt, so ask first.
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        camera = DataScannerViewController.isAvailable ? .ready : .denied
    }
}

/// Wraps `DataScannerViewController` for retail barcodes. Reports the first valid code once.
private struct DataScannerView: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        // UPC-A is reported as EAN-13 with a leading 0, so .ean13 covers US products too.
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    // Start here rather than in make: the controller must be in the view hierarchy first.
    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        guard !scanner.isScanning, !context.coordinator.didScan else { return }
        try? scanner.startScanning()
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        var didScan = false
        private let haptics = UINotificationFeedbackGenerator()

        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            report(addedItems, from: scanner)
        }

        func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            report([item], from: scanner)
        }

        private func report(_ items: [RecognizedItem], from scanner: DataScannerViewController) {
            guard !didScan else { return }
            for item in items {
                guard case .barcode(let barcode) = item,
                      let code = barcode.payloadStringValue.flatMap(Barcode.normalize) else { continue }
                didScan = true
                scanner.stopScanning()
                haptics.notificationOccurred(.success)
                onScan(code)
                return
            }
        }
    }
}
