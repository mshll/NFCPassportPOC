import AVFoundation
import OSLog
import SwiftUI
import Vision

struct MRZScannerView: UIViewControllerRepresentable {
    let onKey: (String) -> Void

    func makeUIViewController(context: Context) -> MRZCameraController {
        MRZCameraController(onKey: onKey)
    }

    func updateUIViewController(_ controller: MRZCameraController, context: Context) {}
}

final class MRZCameraController: UIViewController {
    private let session = AVCaptureSession()
    private let frames = DispatchQueue(label: "mrz.frames")
    private let reader: MRZFrameReader
    private let preview = AVCaptureVideoPreviewLayer()
    private let dimming = CAShapeLayer()
    private let guide = CAShapeLayer()
    private let hint = UILabel()

    private static let passportPageAspectRatio: CGFloat = 125.0 / 88.0

    init(onKey: @escaping (String) -> Void) {
        reader = MRZFrameReader { key in
            Task { @MainActor in
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onKey(key)
            }
        }
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        preview.session = session
        preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(preview)

        dimming.fillRule = .evenOdd
        dimming.fillColor = UIColor.black.withAlphaComponent(0.55).cgColor
        view.layer.addSublayer(dimming)

        guide.fillColor = UIColor.clear.cgColor
        guide.strokeColor = UIColor.white.cgColor
        guide.lineWidth = 3
        view.layer.addSublayer(guide)

        hint.textColor = .white
        hint.textAlignment = .center
        hint.numberOfLines = 0
        hint.font = .preferredFont(forTextStyle: .headline)
        view.addSubview(hint)

        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                hint.text = "Allow camera access in Settings to scan the passport."
                return
            }
            configureSession()
            let session = session
            frames.async { session.startRunning() }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview.frame = view.bounds
        let width = view.bounds.width - 32
        let height = width / Self.passportPageAspectRatio
        let frame = CGRect(x: 16, y: (view.bounds.height - height) / 2, width: width, height: height)
        let cutout = UIBezierPath(roundedRect: frame, cornerRadius: 16)
        let mask = UIBezierPath(rect: view.bounds)
        mask.append(cutout)
        dimming.path = mask.cgPath
        guide.path = cutout.cgPath
        hint.frame = CGRect(x: 24, y: frame.maxY + 24, width: view.bounds.width - 48, height: 60)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let session = session
        frames.async { session.stopRunning() }
    }

    private func configureSession() {
        guard let camera = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        else { return }
        do {
            let input = try AVCaptureDeviceInput(device: camera)
            try camera.lockForConfiguration()
            camera.videoZoomFactor = camera.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1
            camera.unlockForConfiguration()

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(reader, queue: frames)

            session.beginConfiguration()
            session.sessionPreset = .hd1920x1080
            session.addInput(input)
            session.addOutput(output)
            session.commitConfiguration()
        } catch {
            Logger().error("Camera setup failed: \(error)")
            hint.text = "The camera couldn't start."
        }
    }
}

nonisolated final class MRZFrameReader: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let onKey: @Sendable (String) -> Void
    private var found = false

    init(onKey: @escaping @Sendable (String) -> Void) {
        self.onKey = onKey
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !found, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        do {
            try VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .right).perform([request])
        } catch {
            Logger().error("Text recognition failed: \(error)")
            return
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        guard let key = MRZKey.find(in: lines.joined(separator: "\n")) else { return }
        found = true
        onKey(key)
    }
}
