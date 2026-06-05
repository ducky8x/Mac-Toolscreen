import AppKit
import CoreGraphics
import Foundation
import SwiftUI

struct ScreenRegion: Identifiable, Equatable {
    let id = UUID()
    var rect: CGRect

    var label: String {
        let x = Int(rect.origin.x.rounded())
        let y = Int(rect.origin.y.rounded())
        let width = Int(rect.width.rounded())
        let height = Int(rect.height.rounded())
        return "\(x), \(y)  \(width)x\(height)"
    }
}

struct CaptureFrame: @unchecked Sendable {
    var rawImage: CGImage
    var correctedImage: CGImage
}

@MainActor
final class ProjectorModel: ObservableObject {
    @Published var correctedImage: CGImage?
}

@MainActor
final class AppState: ObservableObject {
    @Published var isLive = false
    @Published var projectorAlwaysOnTop = true
    @Published var pieRegion: ScreenRegion?
    @Published var rawPreview: CGImage?
    @Published var correctedPreview: CGImage?
    @Published var stretchMultiplier = 1.00
    @Published var templateHeightRatio = 0.56
    @Published var cropSize = 1.00
    @Published var statusText = "Select the squashed pie area, then start capture."

    private let projector = ProjectorWindowController()
    private let projectorModel = ProjectorModel()
    private let alignmentWindow = PieAlignmentWindowController()
    private var liveTimer: Timer?
    private var isProcessingFrame = false

    init() {
        alignmentWindow.onContentFrameChange = { [weak self] rect in
            Task { @MainActor in
                guard let self else { return }
                self.pieRegion = ScreenRegion(rect: rect)
                if !self.isLive {
                    self.statusText = "Pie area aligned at \(self.pieRegion?.label ?? "")."
                }
            }
        }
    }

    func toggleLive() {
        isLive ? stopLive() : startLive()
    }

    func setProjectorAlwaysOnTop(_ value: Bool) {
        projectorAlwaysOnTop = value
        projector.setAlwaysOnTop(value)
    }

    func updateStretchMultiplier(_ value: Double) {
        stretchMultiplier = value
        if isLive {
            liveTick()
        } else if rawPreview != nil {
            refreshFromCurrentPreview()
        }
    }

    func updateTemplateHeightRatio(_ value: Double) {
        templateHeightRatio = value
        alignmentWindow.updateTemplateHeightRatio(value)
        if isLive {
            liveTick()
        } else if rawPreview != nil {
            refreshFromCurrentPreview()
        }
    }

    func updateCropSize(_ value: Double) {
        cropSize = value
        if isLive {
            liveTick()
        } else if rawPreview != nil {
            refreshFromCurrentPreview()
        }
    }

    func selectPieRegion() {
        if isLive {
            stopLive()
        }

        alignmentWindow.show(
            templateHeightRatio: templateHeightRatio,
            initialContentFrame: pieRegion?.rect
        )
        statusText = "Move and resize the transparent guide window until the ellipse matches the pie."
    }

    func clearRegion() {
        pieRegion = nil
        rawPreview = nil
        correctedPreview = nil
        projectorModel.correctedImage = nil
        alignmentWindow.hide()
        statusText = "Cleared the pie area."
    }

    func startLive() {
        if let contentFrame = alignmentWindow.currentContentFrame {
            pieRegion = ScreenRegion(rect: contentFrame)
        }

        guard pieRegion != nil else {
            statusText = "Select the squashed pie area first."
            return
        }

        alignmentWindow.hide()
        projector.show(model: projectorModel, alwaysOnTop: projectorAlwaysOnTop)
        isLive = true
        statusText = "Watching the selected pie area at 30 Hz."
        liveTick()
        scheduleLiveTimer()
    }

    func stopLive() {
        isLive = false
        liveTimer?.invalidate()
        liveTimer = nil
        isProcessingFrame = false
        statusText = "Stopped."
    }

    private func scheduleLiveTimer() {
        liveTimer?.invalidate()
        liveTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.liveTick()
            }
        }
    }

    private func liveTick() {
        guard !isProcessingFrame, let pieRegion else { return }
        isProcessingFrame = true

        let projectorFrame = projector.frame
        let desktopBounds = Self.desktopBounds()
        let region = pieRegion.rect
        let stretchMultiplier = stretchMultiplier
        let templateHeightRatio = templateHeightRatio
        let cropSize = cropSize

        Task { [weak self] in
            let frame = await Task.detached(priority: .userInitiated) { () -> CaptureFrame? in
                guard let rawImage = Self.captureScreenImage(
                    region: region,
                    cropSize: cropSize,
                    projectorFrame: projectorFrame,
                    desktopBounds: desktopBounds
                ) else {
                    return nil
                }

                guard let correctedImage = Self.correctedPieImage(
                    from: rawImage,
                    templateHeightRatio: templateHeightRatio,
                    stretchMultiplier: stretchMultiplier
                ) else {
                    return nil
                }

                return CaptureFrame(rawImage: rawImage, correctedImage: correctedImage)
            }.value

            await MainActor.run {
                guard let self else { return }
                self.finishFrame(frame)
            }
        }
    }

    private func finishFrame(_ frame: CaptureFrame?) {
        defer { isProcessingFrame = false }

        guard let frame else {
            statusText = "Live capture failed. Check Screen Recording permission."
            return
        }

        rawPreview = frame.rawImage
        correctedPreview = frame.correctedImage
        projectorModel.correctedImage = frame.correctedImage
    }

    private func refreshFromCurrentPreview() {
        guard let rawPreview,
              let corrected = Self.correctedPieImage(
                from: rawPreview,
                templateHeightRatio: templateHeightRatio,
                stretchMultiplier: stretchMultiplier
              ) else {
            return
        }

        correctedPreview = corrected
        projectorModel.correctedImage = corrected
        statusText = "Updated the circle fit."
    }

    private static func desktopBounds() -> CGRect {
        NSScreen.screens
            .map(\.frame)
            .reduce(CGRect.null) { partial, frame in
                partial.union(frame)
            }
    }

    nonisolated private static func captureScreenImage(
        region: CGRect,
        cropSize: Double,
        projectorFrame: CGRect?,
        desktopBounds: CGRect
    ) -> CGImage? {
        let effectiveRegion = centeredCropRect(in: region, cropSize: cropSize)
        let imageRect = quartzRect(fromAppKitRect: effectiveRegion, desktopBounds: desktopBounds)
        guard let cgImage = CGWindowListCreateImage(
            imageRect,
            .optionOnScreenOnly,
            kCGNullWindowID,
            [.bestResolution]
        ) else {
            return nil
        }

        guard let projectorFrame else {
            return cgImage
        }

        let quartzProjectorFrame = quartzRect(fromAppKitRect: projectorFrame, desktopBounds: desktopBounds)
        let quartzRegion = quartzRect(fromAppKitRect: effectiveRegion, desktopBounds: desktopBounds)
        let overlap = quartzRegion.intersection(quartzProjectorFrame)
        guard !overlap.isNull, !overlap.isEmpty else {
            return cgImage
        }

        guard let context = CGContext(
            data: nil,
            width: cgImage.width,
            height: cgImage.height,
            bitsPerComponent: 8,
            bytesPerRow: cgImage.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cgImage
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        context.setFillColor(NSColor.black.cgColor)
        context.fill(
            CGRect(
                x: overlap.minX - quartzRegion.minX,
                y: overlap.minY - quartzRegion.minY,
                width: overlap.width,
                height: overlap.height
            )
        )
        return context.makeImage() ?? cgImage
    }

    nonisolated private static func centeredCropRect(in rect: CGRect, cropSize: Double) -> CGRect {
        let clampedCrop = min(max(cropSize, 0.35), 1.0)
        let width = rect.width * clampedCrop
        let height = rect.height * clampedCrop
        return CGRect(
            x: rect.midX - (width * 0.5),
            y: rect.midY - (height * 0.5),
            width: width,
            height: height
        )
    }

    nonisolated private static func correctedPieImage(
        from rawImage: CGImage,
        templateHeightRatio: Double,
        stretchMultiplier: Double
    ) -> CGImage? {
        let sourceWidth = rawImage.width
        let sourceHeight = rawImage.height
        guard sourceWidth > 1, sourceHeight > 1 else { return nil }

        let safeTemplateHeightRatio = max(0.08, templateHeightRatio)
        let verticalUnsquash = (1.0 / safeTemplateHeightRatio) * stretchMultiplier
        let scaledHeight = max(1, Int((Double(sourceHeight) * verticalUnsquash).rounded()))
        let stretchedWidth = sourceWidth
        let squareSide = max(stretchedWidth, scaledHeight)

        guard let context = CGContext(
            data: nil,
            width: squareSide,
            height: squareSide,
            bitsPerComponent: 8,
            bytesPerRow: squareSide * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.setFillColor(NSColor.black.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: squareSide, height: squareSide))
        context.interpolationQuality = .none

        let drawRect = CGRect(
            x: CGFloat(squareSide - stretchedWidth) * 0.5,
            y: CGFloat(squareSide - scaledHeight) * 0.5,
            width: CGFloat(stretchedWidth),
            height: CGFloat(scaledHeight)
        )
        context.draw(rawImage, in: drawRect)
        return context.makeImage()
    }

    nonisolated private static func quartzRect(fromAppKitRect rect: CGRect, desktopBounds: CGRect) -> CGRect {
        CGRect(
            x: rect.minX,
            y: desktopBounds.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}

struct ContentView: View {
    @StateObject private var state = AppState()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button(action: state.toggleLive) {
                Label(state.isLive ? "Stop" : "Start", systemImage: state.isLive ? "stop.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Toggle("Projected Piechart Always On Top", isOn: Binding(
                get: { state.projectorAlwaysOnTop },
                set: { state.setProjectorAlwaysOnTop($0) }
            ))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Pie Area")
                        .font(.headline)
                    Spacer()
                    Button("Select Pie") {
                        state.selectPieRegion()
                    }
                    Button("Clear") {
                        state.clearRegion()
                    }
                    .disabled(state.pieRegion == nil)
                }

                if let region = state.pieRegion {
                    Text(region.label)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                } else {
                    Text("No pie area selected yet.")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Template Height")
                        .font(.headline)
                    Spacer()
                    Text(String(format: "%.2f", state.templateHeightRatio))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Slider(
                    value: Binding(
                        get: { state.templateHeightRatio },
                        set: { state.updateTemplateHeightRatio($0) }
                    ),
                    in: 0.08...0.90,
                    step: 0.01
                )

                Text("This is the ellipse guide height relative to its width. Match it to the flattened in-game pie first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Crop Size")
                        .font(.headline)
                    Spacer()
                    Text(String(format: "%.2fx", state.cropSize))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Slider(
                    value: Binding(
                        get: { state.cropSize },
                        set: { state.updateCropSize($0) }
                    ),
                    in: 0.45...1.00,
                    step: 0.01
                )

                Text("Smaller values crop tighter around the center of the selected pie area, then scale the result back up.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Circle Fit")
                        .font(.headline)
                    Spacer()
                    Text(String(format: "%.2fx", state.stretchMultiplier))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Slider(
                    value: Binding(
                        get: { state.stretchMultiplier },
                        set: { state.updateStretchMultiplier($0) }
                    ),
                    in: 0.80...1.35,
                    step: 0.01
                )

                Text("The app auto-unsquashes using the selected box shape, then applies this multiplier for the final circle fit.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Raw Capture")
                    .font(.headline)
                CapturePreviewCard(image: state.rawPreview, templateHeightRatio: state.templateHeightRatio)
                    .frame(height: 160)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Corrected Pie")
                    .font(.headline)
                CorrectedPiePreviewCard(image: state.correctedPreview)
                    .frame(height: 180)
            }

            Text(state.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .frame(width: 460)
    }
}

struct CapturePreviewCard: View {
    var image: CGImage?
    var templateHeightRatio: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black)

                if let image {
                    let inset: CGFloat = 12
                    let availableWidth = max(1, proxy.size.width - (inset * 2))
                    let availableHeight = max(1, proxy.size.height - (inset * 2))
                    let imageAspect = CGFloat(image.width) / CGFloat(max(image.height, 1))
                    let containerAspect = availableWidth / availableHeight
                    let drawSize: CGSize = {
                        if imageAspect > containerAspect {
                            let width = availableWidth
                            return CGSize(width: width, height: width / imageAspect)
                        } else {
                            let height = availableHeight
                            return CGSize(width: height * imageAspect, height: height)
                        }
                    }()

                    Image(decorative: image, scale: 1.0)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: drawSize.width, height: drawSize.height)

                    Ellipse()
                        .stroke(Color.yellow.opacity(0.95), lineWidth: 2)
                        .frame(width: drawSize.width * 0.96, height: drawSize.width * templateHeightRatio)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "scope")
                            .font(.system(size: 28))
                        Text("Select a pie area to start previewing.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct CorrectedPiePreviewCard: View {
    var image: CGImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.black)

            if let image {
                Image(decorative: image, scale: 1.0)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .clipShape(Circle())
                    .padding(18)
            } else {
                Circle()
                    .stroke(Color.white.opacity(0.22), lineWidth: 2)
                    .padding(18)
            }
        }
    }
}

struct ProjectedPieView: View {
    var image: CGImage?

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height) * 0.84

            ZStack {
                Color.black

                if let image {
                    Image(decorative: image, scale: 1.0)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: side, height: side)
                        .clipShape(Circle())
                } else {
                    Circle()
                        .stroke(Color.white.opacity(0.22), lineWidth: 2)
                        .frame(width: side, height: side)
                }
            }
        }
    }
}

struct ProjectorHostView: View {
    @ObservedObject var model: ProjectorModel

    var body: some View {
        ProjectedPieView(image: model.correctedImage)
            .background(Color.black)
            .ignoresSafeArea()
    }
}

final class ProjectorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class ProjectorWindowController: NSObject, NSWindowDelegate {
    private var window: ProjectorPanel?
    private var alwaysOnTop = true

    var frame: CGRect? { window?.frame }

    func show(model: ProjectorModel, alwaysOnTop: Bool) {
        self.alwaysOnTop = alwaysOnTop

        if window == nil {
            let screenFrame = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1200, height: 800)
            let defaultFrame = CGRect(
                x: screenFrame.midX - 190,
                y: screenFrame.midY - 170,
                width: 380,
                height: 340
            )

            let window = ProjectorPanel(
                contentRect: defaultFrame,
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.delegate = self
            window.isFloatingPanel = true
            window.hidesOnDeactivate = false
            window.title = "Projected Piechart"
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ProjectorHostView(model: model))
            self.window = window
        } else if let hostingView = window?.contentView as? NSHostingView<ProjectorHostView> {
            hostingView.rootView = ProjectorHostView(model: model)
        }

        applyWindowLevel()

        if window?.isVisible != true {
            window?.center()
        }
        window?.orderFrontRegardless()
    }

    func setAlwaysOnTop(_ value: Bool) {
        alwaysOnTop = value
        applyWindowLevel()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }

    private func applyWindowLevel() {
        guard let window else { return }
        window.level = alwaysOnTop ? .statusBar : .normal
    }
}

@MainActor
final class PieAlignmentWindowController: NSWindowController, NSWindowDelegate {
    var onContentFrameChange: ((CGRect) -> Void)?
    var currentContentFrame: CGRect? {
        guard let window else { return nil }
        return window.contentRect(forFrameRect: window.frame)
    }

    private var templateHeightRatio = 0.56

    func show(templateHeightRatio: Double, initialContentFrame: CGRect?) {
        self.templateHeightRatio = templateHeightRatio

        if window == nil {
            let baseContentRect = initialContentFrame ?? CGRect(x: 240, y: 240, width: 420, height: 240)
            let panel = NSPanel(
                contentRect: baseContentRect,
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            panel.delegate = self
            panel.title = "Pie Alignment"
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.isMovableByWindowBackground = true
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isReleasedWhenClosed = false
            panel.titlebarAppearsTransparent = true
            panel.contentView = NSHostingView(rootView: PieAlignmentGuideView(templateHeightRatio: templateHeightRatio))
            self.window = panel
        }

        if let window {
            if let hostingView = window.contentView as? NSHostingView<PieAlignmentGuideView> {
                hostingView.rootView = PieAlignmentGuideView(templateHeightRatio: templateHeightRatio)
            }

            if let initialContentFrame {
                let frameRect = window.frameRect(forContentRect: initialContentFrame)
                window.setFrame(frameRect, display: true)
            }

            window.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            publishFrame()
        }
    }

    func updateTemplateHeightRatio(_ value: Double) {
        templateHeightRatio = value
        if let window, let hostingView = window.contentView as? NSHostingView<PieAlignmentGuideView> {
            hostingView.rootView = PieAlignmentGuideView(templateHeightRatio: value)
            window.display()
        }
    }

    func hide() {
        window?.orderOut(nil)
    }

    func windowDidMove(_ notification: Notification) {
        publishFrame()
    }

    func windowDidResize(_ notification: Notification) {
        publishFrame()
    }

    func windowWillClose(_ notification: Notification) {
        publishFrame()
    }

    private func publishFrame() {
        guard let rect = currentContentFrame else { return }
        onContentFrameChange?(rect)
    }
}

struct PieAlignmentGuideView: View {
    var templateHeightRatio: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.06)

                Rectangle()
                    .stroke(Color.yellow.opacity(0.95), lineWidth: 2)

                Ellipse()
                    .stroke(Color.yellow.opacity(0.95), lineWidth: 3)
                    .frame(
                        width: max(1, proxy.size.width - 10),
                        height: max(1, (proxy.size.width - 10) * templateHeightRatio)
                    )
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

MTSApp.main()

struct MTSApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("Minecraft Toolscreen") {
            ContentView()
        }
        .windowStyle(.titleBar)
    }
}
