import AVFoundation
import SwiftUI
import UIKit

final class LiveCameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var isSessionRunning: Bool = false
    @Published var isFlashEnabled: Bool = false
    @Published var cameraPosition: AVCaptureDevice.Position = .back
    @Published var errorMessage: String?
    @Published var authorizationStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.riseai.camera.session")
    private var captureCompletion: ((Result<UIImage, Error>) -> Void)?
    private var isConfigured: Bool = false

    func start() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        DispatchQueue.main.async {
            self.authorizationStatus = status
        }

        switch status {
        case .authorized:
            configureAndStartSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.authorizationStatus = granted ? .authorized : .denied
                }
                if granted {
                    self?.configureAndStartSession()
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.errorMessage = "Camera access is required to verify photo wake-up missions. Enable Camera in iOS Settings."
            }
        @unknown default:
            break
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
            DispatchQueue.main.async {
                self.isSessionRunning = false
            }
        }
    }

    func toggleCameraPosition() {
        let nextPosition: AVCaptureDevice.Position = (cameraPosition == .back) ? .front : .back
        DispatchQueue.main.async {
            self.cameraPosition = nextPosition
        }
        sessionQueue.async { [weak self] in
            self?.reconfigureInput(position: nextPosition)
        }
    }

    func captureLivePhoto(completion: @escaping (Result<UIImage, Error>) -> Void) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.session.isRunning else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(
                        domain: "RiseAI.Camera",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Live camera is not running."]
                    )))
                }
                return
            }

            self.captureCompletion = completion
            let settings = AVCapturePhotoSettings()
            if self.photoOutput.supportedFlashModes.contains(self.isFlashEnabled ? .on : .off) {
                settings.flashMode = self.isFlashEnabled ? .on : .off
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let completion = captureCompletion
        captureCompletion = nil

        if let error {
            DispatchQueue.main.async {
                completion?(.failure(error))
            }
            return
        }

        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            DispatchQueue.main.async {
                completion?(.failure(NSError(
                    domain: "RiseAI.Camera",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Could not read live photograph from camera sensor."]
                )))
            }
            return
        }

        DispatchQueue.main.async {
            completion?(.success(image))
        }
    }

    private func configureAndStartSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo

                guard let device = self.findCamera(position: self.cameraPosition),
                      let input = try? AVCaptureDeviceInput(device: device),
                      self.session.canAddInput(input) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async {
                        self.errorMessage = "No physical camera sensor was detected on this device. AI photo missions require a live camera on an iPhone or iPad."
                    }
                    return
                }

                self.session.addInput(input)
                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                }

                self.session.commitConfiguration()
                self.isConfigured = true
            }

            if !self.session.isRunning {
                self.session.startRunning()
            }

            DispatchQueue.main.async {
                self.errorMessage = nil
                self.isSessionRunning = self.session.isRunning
            }
        }
    }

    private func reconfigureInput(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        for existing in session.inputs {
            session.removeInput(existing)
        }
        if let device = findCamera(position: position),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }
        session.commitConfiguration()
    }

    private func findCamera(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
            ?? AVCaptureDevice.default(for: .video)
    }
}

struct CameraPreviewSurface: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }
}

struct LiveCameraCaptureView: View {
    let mission: MissionConfiguration
    var providerName: String = AIProvider.gemini.displayName
    let onCaptured: (UIImage) -> Void
    let onBack: () -> Void

    @StateObject private var controller = LiveCameraController()
    @State private var isCapturing: Bool = false
    @State private var captureError: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if controller.isSessionRunning {
                CameraPreviewSurface(session: controller.session)
                    .ignoresSafeArea()
            } else {
                cameraUnavailableOverlay
            }

            VStack(spacing: 16) {
                topBar
                Spacer()
                if controller.isSessionRunning {
                    reticleGuide
                }
                Spacer()
                bottomControls
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .onAppear {
            controller.start()
        }
        .onDisappear {
            controller.stop()
        }
    }

    private var topBar: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(.black.opacity(0.55)))
                }

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        controller.isFlashEnabled.toggle()
                    } label: {
                        Image(systemName: controller.isFlashEnabled ? "bolt.fill" : "bolt.slash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(controller.isFlashEnabled ? RiseTheme.sunriseEnd : .white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(.black.opacity(0.55)))
                    }

                    Button {
                        controller.toggleCameraPosition()
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(.black.opacity(0.55)))
                    }
                }
            }

            VStack(spacing: 4) {
                Label("LIVE CAMERA ONLY • NO GALLERY", systemImage: "camera.metering.center.weighted")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(RiseTheme.sunriseEnd)
                Text(mission.instructionHeadline)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.black.opacity(0.65))
            )
        }
    }

    private var reticleGuide: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .strokeBorder(.white.opacity(0.55), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
            .frame(maxWidth: 300, maxHeight: 300)
            .allowsHitTesting(false)
    }

    private var bottomControls: some View {
        VStack(spacing: 12) {
            if let captureError {
                Text(captureError)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(RiseTheme.alertRed.opacity(0.9)))
            }

            Text(L10n.fmt("Photo is sent directly to %@ for verification.", providerName))
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.8))

            Button {
                takePhoto()
            } label: {
                ZStack {
                    Circle()
                        .strokeBorder(.white, lineWidth: 4)
                        .frame(width: 78, height: 78)
                    Circle()
                        .fill(isCapturing ? Color.gray : Color.white)
                        .frame(width: 64, height: 64)
                    if isCapturing {
                        ProgressView()
                            .tint(.black)
                    }
                }
            }
            .disabled(!controller.isSessionRunning || isCapturing)
            .accessibilityLabel("Capture Live Verification Photo")
        }
        .padding(.bottom, 12)
    }

    private var cameraUnavailableOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 48))
                .foregroundStyle(RiseTheme.sunriseStart)
            Text("Live Camera Required")
                .font(.title3.bold())
                .foregroundStyle(.white)
            Text(controller.errorMessage ?? "Initializing live camera sensor...")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if controller.authorizationStatus == .denied || controller.authorizationStatus == .restricted {
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(PrimarySunriseButtonStyle())
                .padding(.horizontal, 40)
            }
        }
    }

    private func takePhoto() {
        isCapturing = true
        captureError = nil
        controller.captureLivePhoto { result in
            isCapturing = false
            switch result {
            case .success(let image):
                onCaptured(image)
            case .failure(let error):
                captureError = error.localizedDescription
            }
        }
    }
}
