import SwiftUI
import TodoCore

/// The ground of the web app under a system list; iPad and Mac keep theirs.
struct PhoneGround: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        if PhoneLook.on { content.scrollContentBackground(.hidden).background(PWA.ground).font(PWA.font(15)) } else { content }
        #else
        content
        #endif
    }
}

#if os(iOS)
/// The target picker of `DeployTab.svelte`: keys in a well, or just the name when there is one target.
struct PhoneDeployPicker: View {
    let targets: [DeployTargetInfo]
    let chosen: UUID
    let choose: (UUID) -> Void

    private func label(_ target: DeployTargetInfo) -> String {
        let stage = String(localized: target.stage == "prod" ? "deploy.stage.prod" : "deploy.stage.test")
        return target.name == stage ? target.name : "\(target.name) · \(stage)"
    }

    private var keys: some View {
        ForEach(targets) { target in
            Button { choose(target.id) } label: {
                Text(verbatim: label(target)).font(PWA.font(13, .semibold, relativeTo: .footnote))
            }
            .buttonStyle(Choice(on: target.id == chosen))
            .accessibilityAddTraits(target.id == chosen ? .isSelected : [])
            .accessibilityIdentifier("deploy.target")
        }
    }

    var body: some View {
        Group {
            if targets.count > 1 {
                // Side by side as in the web app; large text or long names stack them.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 2) { keys }.fixedSize(horizontal: true, vertical: false).padding(6).pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityElement(children: .contain)
                    VStack(spacing: 2) { keys }.padding(6).pwaWell(RoundedRectangle(cornerRadius: 16, style: .continuous)).accessibilityElement(children: .contain)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let target = targets.first {
                Text(verbatim: label(target)).font(PWA.font(14, .semibold, relativeTo: .subheadline)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(PWA.text)
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    /// The chosen target stands as a raised key, the others are flat (`secondary` and `ghost` of the web app).
    private struct Choice: ButtonStyle {
        let on: Bool
        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            configuration.label
                .padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        shape.fill(LinearGradient(colors: [PWA.keyTop, PWA.keyBottom], startPoint: .top, endPoint: .bottom))
                            .background(PWA.keyRim, in: shape.offset(y: 3))
                    }
                }
                .contentShape(shape)
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}
#endif
