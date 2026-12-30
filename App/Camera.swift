import AVFoundation
import SwiftUI
import UIKit
import Vision

/// The live camera. Pictures are looked at on the phone and thrown away.
final class Camera: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureMetadataOutputObjectsDelegate {
    enum Status { case starting, on, denied, missing }

    @Published var status = Status.starting
    @Published var code: String?
    let session = AVCaptureSession()

    /// Called on the main thread with every tracked body (nil: nobody there) and the time in seconds.
    var onPose: ((Pose?, Double) -> Void)?

    private let queue = DispatchQueue(label: "rooster.camera")
    private let output = AVCaptureVideoDataOutput()
    private let front: Bool, poses: Bool, codes: Bool
    private var latest: CVPixelBuffer?
    private var ready = false
    private var lastPose = 0.0

    init(front: Bool = false, poses: Bool = false, codes: Bool = false) {
        self.front = front
        self.poses = poses
        self.codes = codes
        super.init()
    }

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
            guard let self else { return }
            guard ok else { self.show(.denied); return }
            self.queue.async {
                if !self.ready { self.ready = self.setUp() }
                guard self.ready else { self.show(.missing); return }
                if !self.session.isRunning { self.session.startRunning() }
                self.show(.on)
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            self.latest = nil
        }
    }

    private func show(_ s: Status) { DispatchQueue.main.async { self.status = s } }

    private func setUp() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: front ? .front : .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // The alarm keeps playing: the camera must not touch the sound.
        session.automaticallyConfiguresApplicationAudioSession = false
        session.sessionPreset = .hd1280x720
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.addOutput(output)
        // Upright pictures, so Vision needs no turning.
        if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        if codes {
            let meta = AVCaptureMetadataOutput()
            if session.canAddOutput(meta) {
                session.addOutput(meta)
                meta.setMetadataObjectsDelegate(self, queue: .main)
                let good: [AVMetadataObject.ObjectType] = [.ean8, .ean13, .upce, .qr, .code128, .code39, .dataMatrix]
                meta.metadataObjectTypes = good.filter { meta.availableMetadataObjectTypes.contains($0) }
            }
        }
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let picture = CMSampleBufferGetImageBuffer(buffer) else { return }
        latest = picture
        guard poses else { return }
        let time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(buffer))
        guard time - lastPose > 0.06 else { return }
        lastPose = time
        let pose = Self.pose(in: picture)
        DispatchQueue.main.async { self.onPose?(pose, time) }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        if let text = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue { code = text }
    }

    /// The picture on screen right now.
    func snap() async -> CVPixelBuffer? {
        await withCheckedContinuation { done in queue.async { done.resume(returning: self.latest) } }
    }

    private static let joints: [(Joint, VNHumanBodyPoseObservation.JointName)] = [
        (.nose, .nose), (.lShoulder, .leftShoulder), (.rShoulder, .rightShoulder), (.lElbow, .leftElbow), (.rElbow, .rightElbow),
        (.lWrist, .leftWrist), (.rWrist, .rightWrist), (.lHip, .leftHip), (.rHip, .rightHip), (.lKnee, .leftKnee),
        (.rKnee, .rightKnee), (.lAnkle, .leftAnkle), (.rAnkle, .rightAnkle),
    ]

    static func pose(in picture: CVPixelBuffer) -> Pose? {
        let request = VNDetectHumanBodyPoseRequest()
        try? VNImageRequestHandler(cvPixelBuffer: picture, orientation: .up).perform([request])
        guard let bodies = request.results, !bodies.isEmpty else { return nil }
        let shape = Double(CVPixelBufferGetWidth(picture)) / Double(max(1, CVPixelBufferGetHeight(picture)))
        // The biggest person in the picture.
        let all: [Pose] = bodies.map { body in
            var found: [Joint: BodyPoint] = [:]
            for (mine, theirs) in joints {
                if let p = try? body.recognizedPoint(theirs), p.confidence > 0.3 {
                    found[mine] = BodyPoint(Double(p.location.x) * shape, Double(p.location.y))
                }
            }
            return Pose(found)
        }
        return all.filter { $0.j.count >= 3 }.max { ($0.torso ?? 0) < ($1.torso ?? 0) }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    final class Screen: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> Screen {
        let v = Screen()
        v.preview.session = session
        v.preview.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ view: Screen, context: Context) {}
}

/// Apple's picture recognition, on the phone.
enum Eyes {
    static let known: Set<String> = Set((try? VNClassifyImageRequest().supportedIdentifiers()) ?? [])

    static var huntable: [HuntItem] {
        let ok = HuntItem.all.filter { !known.isDisjoint(with: $0.labels) }
        return ok.isEmpty ? HuntItem.all : ok
    }

    static func labels(in picture: CVPixelBuffer) async -> [String: Float] {
        await Task.detached(priority: .userInitiated) {
            let request = VNClassifyImageRequest()
            try? VNImageRequestHandler(cvPixelBuffer: picture, orientation: .up).perform([request])
            var out: [String: Float] = [:]
            for r in request.results ?? [] where r.confidence > 0.05 { out[r.identifier] = r.confidence }
            return out
        }.value
    }

    // MARK: The made bed

    static var bedFile: URL { URL.applicationSupportDirectory.appendingPathComponent("made-bed.jpg") }
    static var hasBed: Bool { FileManager.default.fileExists(atPath: bedFile.path) }

    static func saveBed(_ picture: CVPixelBuffer) -> Bool {
        let image = CIImage(cvPixelBuffer: picture)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let jpg = CIContext().jpegRepresentation(of: image, colorSpace: space) else { return false }
        return (try? jpg.write(to: bedFile, options: .atomic)) != nil
    }

    /// How different this bed looks from the saved one. 0 is the same picture.
    static func bedDifference(_ picture: CVPixelBuffer) async -> Float? {
        await Task.detached(priority: .userInitiated) { () -> Float? in
            func print(_ handler: VNImageRequestHandler) -> VNFeaturePrintObservation? {
                let r = VNGenerateImageFeaturePrintRequest()
                try? handler.perform([r])
                return r.results?.first as? VNFeaturePrintObservation
            }
            guard let a = print(VNImageRequestHandler(url: bedFile)),
                  let b = print(VNImageRequestHandler(cvPixelBuffer: picture, orientation: .up)) else { return nil }
            var d: Float = 0
            do { try a.computeDistance(&d, to: b) } catch { return nil }
            return d
        }.value
    }
    /// A guess until it has been tried on real beds.
    static let bedLimit: Float = 0.75
}
