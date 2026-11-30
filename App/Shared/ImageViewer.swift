#if os(iOS)
import SwiftUI
import TodoCore
import UIKit

/// An image attachment, ready to be shown. Holds the bytes: the downloaded preview file may be cleared meanwhile.
struct ViewerImage: Identifiable {
    let id: UUID
    let filename: String
    let data: Data
    let image: UIImage

    /// Nil when the file cannot be drawn; the system preview takes it then.
    init?(_ attachment: TaskAttachment, file: URL) {
        guard attachment.isImage, let data = try? Data(contentsOf: file), let image = UIImage(data: data) else { return nil }
        id = attachment.id; filename = attachment.filename; self.data = data; self.image = image
    }

    init(filename: String, data: Data, image: UIImage) {
        id = UUID(); self.filename = filename; self.data = data; self.image = image
    }
}

/// One picture full screen: pinch, double tap and pan; "In Fotos sichern" with add-only access (card 54B1B960).
struct ImageViewer: View {
    let picture: ViewerImage
    @Environment(\.dismiss) private var dismiss
    @State private var saving = PhotoSaveModel(library: PhotoLibrary.current)
    @State private var zoomed = false
    @State private var resets = 0

    var body: some View {
        NavigationStack {
            ZoomableImage(image: picture.image, label: picture.filename, resets: resets, zoomed: $zoomed)
                .background(Color.canvas)
                .overlay(alignment: .bottom) {
                    PhotoSaveStatus(state: saving.state) { saving.cancel() }.padding(Space.page)
                }
                // The bar keeps its height: a changing viewport would fit the picture anew and drop the zoom.
                .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
                // Above this size card and button no longer fit on a phone together with the picture.
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                .navigationTitle(Text(verbatim: picture.filename))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("done") { dismiss() }.accessibilityIdentifier("attachment.viewer.close")
                    }
                    if zoomed {
                        ToolbarItem(placement: .primaryAction) {
                            Button { resets += 1 } label: {
                                Label("attachment.viewer.reset", systemImage: "arrow.down.right.and.arrow.up.left")
                            }
                            .accessibilityIdentifier("attachment.viewer.reset")
                        }
                    }
                }
        }
        .tint(Color.brand)
        .onDisappear { saving.close() }
        .onChange(of: saving.state) { _, state in
            if let message = PhotoSaveStatus.message(state) {
                AccessibilityNotification.Announcement(String(localized: message)).post()
            }
        }
    }

    /// Not a bottom toolbar item: from iOS 26 on that shows the symbol only, which does not say where the picture goes.
    private var saveBar: some View {
        Button { saving.save(picture.data) } label: {
            Label("attachment.viewer.save", systemImage: "square.and.arrow.down")
        }
        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
        // On-brand text is unreadable on the grey of the disabled button.
        .foregroundStyle(saving.state == .saving ? Color.textSecondary : Color.onBrand)
        .disabled(saving.state == .saving)
        .accessibilityIdentifier("attachment.viewer.save")
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Space.page)
        .padding(.vertical, Space.s)
        .background(Color.canvas)
    }
}

/// What happened to the last save; gone again when the state is idle.
private struct PhotoSaveStatus: View {
    let state: PhotoSaveState
    let cancel: () -> Void
    @Environment(\.openURL) private var openURL

    static func message(_ state: PhotoSaveState) -> String.LocalizationValue? {
        switch state {
        case .idle: nil
        case .saving: "attachment.viewer.saving"
        case .saved: "attachment.viewer.saved"
        case .denied: "attachment.viewer.denied"
        case .failed: "attachment.viewer.failed"
        case .cancelled: "attachment.viewer.cancelled"
        }
    }

    var body: some View {
        if let message = Self.message(state) {
            VStack(spacing: Space.s) {
                // The spinner has no text baseline; it sits beside the line, the symbols on its first baseline.
                HStack(alignment: state == .saving ? .center : .firstTextBaseline, spacing: Space.s) {
                    icon.accessibilityHidden(true)
                    Text(String(localized: message))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("attachment.viewer.status")
                }
                if state == .saving {
                    Button(action: cancel) { Text("cancel").tapTarget() }
                        .accessibilityIdentifier("attachment.viewer.cancel")
                }
                if state == .denied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: { Text("attachment.viewer.settings").tapTarget() }
                        .accessibilityIdentifier("attachment.viewer.settings")
                }
            }
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .padding(Space.m)
            .cardSurface()
        }
    }

    @ViewBuilder private var icon: some View {
        switch state {
        case .saving: ProgressView()
        case .saved: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brand)
        case .denied, .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.dueOverdue)
        case .cancelled: Image(systemName: "xmark.circle").foregroundStyle(Color.textSecondary)
        case .idle: EmptyView()
        }
    }
}

/// UIKit's scroll view does pinch around the fingers, momentum and edges; SwiftUI has nothing equivalent from iOS 17 on.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let label: String
    /// Counts the taps on "reset".
    let resets: Int
    @Binding var zoomed: Bool

    final class Coordinator { var resets = 0 }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView(image: image, label: label) }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        view.onZoomed = { value in
            // The scroll view reports during layout; the state must change outside SwiftUI's view update.
            DispatchQueue.main.async { if zoomed != value { zoomed = value } }
        }
        if context.coordinator.resets != resets {
            context.coordinator.resets = resets
            view.setZoomScale(1, animated: true)
        }
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    var onZoomed: (Bool) -> Void = { _ in }
    private let picture: AdjustableImageView
    private var viewport = CGSize.zero

    init(image: UIImage, label: String) {
        picture = AdjustableImageView(image: image)
        super.init(frame: .zero)
        delegate = self
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        accessibilityIdentifier = "attachment.viewer.scroll"
        picture.isUserInteractionEnabled = true
        picture.isAccessibilityElement = true
        picture.accessibilityIdentifier = "attachment.viewer.image"
        picture.accessibilityLabel = label
        picture.accessibilityTraits = [.image, .adjustable]
        picture.adjust = { [weak self] factor in
            guard let self else { return }
            setZoomScale(min(maximumZoomScale, max(minimumZoomScale, zoomScale * factor)), animated: false)
        }
        addSubview(picture)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    /// A new size (first layout, rotation) starts fitted again.
    override func layoutSubviews() {
        super.layoutSubviews()
        guard let image = picture.image, bounds.size != viewport, bounds.width > 0, bounds.height > 0 else { return }
        viewport = bounds.size
        minimumZoomScale = 1
        zoomScale = 1
        picture.frame = CGRect(origin: .zero, size: ImageZoom.fittedSize(image: image.size, viewport: viewport))
        contentSize = picture.frame.size
        maximumZoomScale = ImageZoom.maximumScale(image: image.size, viewport: viewport)
        center()
        contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
        report()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        center()
        report()
    }

    private func center() {
        let insets = ImageZoom.centeringInsets(content: picture.frame.size, viewport: bounds.size)
        contentInset = UIEdgeInsets(top: insets.vertical, left: insets.horizontal, bottom: insets.vertical, right: insets.horizontal)
    }

    private func report() {
        picture.accessibilityValue = "\(Int((zoomScale * 100).rounded())) %"
        onZoomed(zoomScale > 1.01)
    }

    @objc private func doubleTapped(_ tap: UITapGestureRecognizer) {
        guard let image = picture.image else { return }
        if zoomScale > 1.01 { setZoomScale(1, animated: true); return }
        let scale = ImageZoom.doubleTapScale(image: image.size, viewport: bounds.size)
        zoom(to: ImageZoom.zoomRect(around: tap.location(in: picture), scale: scale, viewport: bounds.size), animated: true)
    }
}

/// VoiceOver: swipe up or down on the picture zooms in or out.
private final class AdjustableImageView: UIImageView {
    var adjust: (CGFloat) -> Void = { _ in }
    override func accessibilityIncrement() { adjust(1.5) }
    override func accessibilityDecrement() { adjust(1 / 1.5) }
}

#if DEBUG
@MainActor private func viewerPreview() -> some View {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 300)).image { context in
        UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 900, height: 300))
    }
    return ImageViewer(picture: ViewerImage(filename: "Sammelbild.png", data: image.pngData() ?? Data(), image: image))
}
#Preview("Viewer light") { viewerPreview().preferredColorScheme(.light) }
#Preview("Viewer dark") { viewerPreview().preferredColorScheme(.dark) }
#Preview("Viewer accessibility5") { viewerPreview().dynamicTypeSize(.accessibility5) }
#endif
#endif
