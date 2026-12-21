import CarrierCore
import CarrierUI
import SwiftUI

/// Which app this is, where to read about it and tell what is wrong, and the introduction again. What the Mac's About has about updates is not here: the app
/// updates through TestFlight or the App Store, and what each host runs is on the host's own page.
struct AboutSettings: View {
    let servers: PhoneServers
    @State private var showsIntro = false

    var body: some View {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
        let links = phoneAboutLinks()
        Section {
            VStack(spacing: Tokens.Space.s4) {
                BrandMark().foregroundStyle(.white).padding(Tokens.Space.s12).frame(width: 84, height: 84)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
                    .padding(.bottom, Tokens.Space.s8)
                Text(Copy.appName()).scaledFont(22, weight: .bold)
                Text(Copy.aboutVersion(version: version)).scaledFont(13).foregroundStyle(.secondary).textSelection(.enabled)
                Text(Copy.phoneWelcomeTitle().replacingOccurrences(of: "\n", with: " ")).scaledFont(13).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
            .listRowBackground(Color.clear)
        }
        ForEach(Array(links.enumerated()), id: \.offset) { index, group in
            SettingsGroup(id: "links-\(index)", title: "", footer: index == links.count - 1 ? Copy.phoneAboutLicense() : nil) {
                ForEach(group, id: \.title) { link in
                    Link(destination: link.url) {
                        HStack {
                            Text(link.title).foregroundStyle(.primary)
                            Spacer()
                            Glyph(.arrowUpRight, size: 13).foregroundStyle(.secondary).accessibilityHidden(true)
                        }
                    }
                }
                .tint(.primary)
            }
        }
        SettingsGroup(id: "intro", title: "") {
            Button { showsIntro = true } label: {
                HStack {
                    Text(Copy.phoneAboutIntro()).foregroundStyle(.primary)
                    Spacer()
                    Glyph(.chevronRight, size: 13).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
            }
            .tint(.primary)
        }
        .fullScreenCover(isPresented: $showsIntro) { OnboardingView(servers: servers, replay: true) { showsIntro = false }.themed() }
    }
}
