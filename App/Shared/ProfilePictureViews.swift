import PhotosUI
import SwiftUI
import TodoCore

/// The signed-in person as a circle: their picture, without one the initials (B05C5E03).
struct AccountAvatar: View {
    @Environment(AppModel.self) private var model
    let side: CGFloat
    var font: Font = .caption.weight(.bold)

    private var initials: String {
        let parts = (model.user?.displayName ?? "?").split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    var body: some View {
        if let picture = model.profilePicture {
            Image(decorative: picture, scale: 1).renderingMode(.original).resizable().scaledToFill()
                .frame(width: side, height: side).clipShape(Circle())
        } else {
            Text(verbatim: initials).font(font).foregroundStyle(Color.onBrand)
                .frame(width: side, height: side).background(Color.brand, in: Circle())
        }
    }
}

#if os(iOS)
/// Settings → Profile: the own picture, change and remove.
struct ProfileSection: View {
    @Environment(AppModel.self) private var model
    @State private var picked: PhotosPickerItem?
    @State private var choosing: PickedImage?
    @State private var busy = false
    @State private var errorKey: LocalizedStringKey?
    @ScaledMetric(relativeTo: .body) private var pictureSide = 88

    private struct PickedImage: Identifiable {
        let id = UUID()
        let image: CGImage
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Space.m) {
                AdaptiveStack(spacing: Space.l) {
                    AccountAvatar(side: pictureSide, font: .title2.weight(.semibold))
                        .accessibilityElement()
                        .accessibilityLabel(model.profilePicture == nil ? Text(verbatim: model.user?.displayName ?? "") : Text("profile.picture.own"))
                        .accessibilityAddTraits(.isImage)
                        .accessibilityIdentifier(model.profilePicture == nil ? "profile.initials" : "profile.picture")
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text(verbatim: model.user?.displayName ?? "").font(.body.weight(.semibold))
                        if model.profilePicturesAvailable { actions }
                    }
                }
                if let errorKey {
                    Text(errorKey).font(.footnote).foregroundStyle(Color.dueOverdue).accessibilityIdentifier("profile.error")
                }
                if model.profilePicturesAvailable {
                    Text("profile.picture.hint").font(.footnote).foregroundStyle(Color.textSecondary)
                }
            }
            .padding(.vertical, Space.s)
            // On the row, not on the Section: a Section hands its modifiers to header and row, and two
            // presenters of one sheet close it again.
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                errorKey = nil
                Task {
                    busy = true
                    defer { busy = false }
                    guard let data = try? await item.loadTransferable(type: Data.self), let image = ProfilePicture.decode(data) else {
                        errorKey = "profile.picture.error.load"
                        return
                    }
                    choosing = PickedImage(image: image)
                }
            }
            .sheet(item: $choosing) { ProfileCropSheet(image: $0.image) }
        } header: { Text("profile.title") }
    }

    private var actions: some View {
        // Side by side as designed; one below the other where the words would be cut off.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s) { buttons }
            VStack(alignment: .leading, spacing: Space.s) { buttons }
        }
        // Each button on its own: a plain List row would trigger all of them with one tap.
        .buttonStyle(.deviceKey)
        .font(.subheadline)
        .disabled(busy)
    }

    @ViewBuilder private var buttons: some View {
        PhotosPicker(selection: $picked, matching: .images) { Text("profile.picture.change").lineLimit(1) }
            .accessibilityIdentifier("profile.change")
        if model.profilePicture != nil {
            Button {
                errorKey = nil
                Task {
                    busy = true
                    defer { busy = false }
                    do { try await model.removeProfilePicture() } catch { errorKey = "profile.picture.error.remove" }
                }
            } label: { Text("profile.picture.remove").lineLimit(1) }
            .accessibilityIdentifier("profile.remove")
        }
        if busy { ProgressView() }
    }
}

/// "Choose the part": drag the picture under the circle, the slider sets its size.
struct ProfileCropSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let image: CGImage
    @State private var crop: AvatarCrop
    @State private var dragged: CGSize = .zero
    @State private var saving = false
    @State private var failed = false

    private static let side: CGFloat = 240
    /// The circle sits a little inside the square, as in the approved design.
    private static let circleInset: CGFloat = 6

    init(image: CGImage) {
        self.image = image
        _crop = State(initialValue: AvatarCrop(imageSize: CGSize(width: image.width, height: image.height), viewSide: Self.side))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.l) {
                    cropView
                    VStack(alignment: .leading, spacing: Space.s) {
                        Text("profile.crop.size").font(.subheadline)
                        Slider(value: Binding(get: { crop.zoom }, set: { crop.setZoom($0) }), in: AvatarCrop.zoomRange) {
                            Text("profile.crop.size")
                        }
                        .accessibilityIdentifier("profile.crop.zoom")
                        Text("profile.crop.hint").font(.footnote).foregroundStyle(Color.textSecondary)
                    }
                    if failed {
                        Text("profile.picture.error.save").font(.footnote).foregroundStyle(Color.dueOverdue).accessibilityIdentifier("profile.crop.error")
                    }
                    AdaptiveStack(spacing: Space.s) {
                        Button("profile.crop.save") { save() }
                            .buttonStyle(.primaryKey).accessibilityIdentifier("profile.crop.save")
                        Button("cancel") { dismiss() }
                            .buttonStyle(.deviceKey).accessibilityIdentifier("profile.crop.cancel")
                        if saving { ProgressView() }
                    }
                    .disabled(saving)
                }
                .padding(Space.page)
                .readableWidth()
            }
            .navigationTitle("profile.crop.title")
            .navigationBarTitleDisplayMode(.inline)
        }
        // Dragging the picture must not pull the sheet away.
        .interactiveDismissDisabled()
    }

    private var cropView: some View {
        let size = crop.displaySize
        return Image(decorative: image, scale: 1).resizable()
            .frame(width: size.width, height: size.height)
            .offset(crop.offset)
            .frame(width: Self.side, height: Self.side)
            .overlay {
                // Everything outside the circle is dimmed.
                Rectangle().fill(.black.opacity(0.5))
                    .overlay { Circle().padding(Self.circleInset).blendMode(.destinationOut) }
                    .compositingGroup()
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.l))
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 1)
                .onChanged { value in
                    crop.pan(by: CGSize(width: value.translation.width - dragged.width, height: value.translation.height - dragged.height))
                    dragged = value.translation
                }
                .onEnded { _ in dragged = .zero })
            .accessibilityElement()
            .accessibilityLabel(Text("profile.crop.title"))
            .accessibilityHint(Text("profile.crop.hint"))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("profile.crop.image")
            .accessibilityAction(named: Text("profile.crop.left")) { crop.pan(by: CGSize(width: -20, height: 0)) }
            .accessibilityAction(named: Text("profile.crop.right")) { crop.pan(by: CGSize(width: 20, height: 0)) }
            .accessibilityAction(named: Text("profile.crop.up")) { crop.pan(by: CGSize(width: 0, height: -20)) }
            .accessibilityAction(named: Text("profile.crop.down")) { crop.pan(by: CGSize(width: 0, height: 20)) }
    }

    private func save() {
        guard let jpeg = ProfilePicture.jpeg(image, crop: crop) else { failed = true; return }
        failed = false
        saving = true
        Task {
            defer { saving = false }
            do {
                try await model.saveProfilePicture(jpeg)
                dismiss()
            } catch { failed = true }
        }
    }
}
#endif
