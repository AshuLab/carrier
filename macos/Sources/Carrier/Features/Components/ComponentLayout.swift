#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

// How every page of the window is laid out: numbered sections, read left to right and top to bottom, each example under the code that makes it.

/// A numbered block of a page: its examples in two fixed columns, so the order of the cases is the order they are read in.
struct ComponentSection<Content: View>: View {
    private let name: String
    private let content: Content

    init(_ name: String, @ViewBuilder content: () -> Content) { (self.name, self.content) = (name, content()) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s12) {
            Text(name).scaledFont(13, weight: .semibold, design: .monospaced)
            Divider()
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(componentColumn), spacing: Tokens.Space.s20, alignment: .topLeading), count: 2), alignment: .leading, spacing: Tokens.Space.s18) {
                content
            }
        }
        .frame(width: componentColumn * 2 + Tokens.Space.s20, alignment: .leading)
    }
}

let componentColumn: CGFloat = 480

/// A variant under the code that makes it, on a faint fill that shows the room it was given.
struct ComponentSample<Content: View>: View {
    private let code: String
    private let width: CGFloat
    private let content: Content

    init(_ code: String, width: CGFloat = componentColumn, @ViewBuilder content: () -> Content) { (self.code, self.width, self.content) = (code, width, content()) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s5) {
            Text(code).scaledFont(11, design: .monospaced).foregroundStyle(.tertiary)
            content.frame(width: width, alignment: .leading).background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(Color.primary.opacity(0.035)))
        }
    }
}

/// One example of a button in every size, side by side.
struct ComponentSizes<Content: View>: View {
    private let code: String
    private let content: (CarrierButtonStyle.Size) -> Content

    init(_ code: String, @ViewBuilder content: @escaping (CarrierButtonStyle.Size) -> Content) { (self.code, self.content) = (code, content) }

    var body: some View {
        ComponentSample(code) {
            // wraps when the four do not fit the column, so none is squeezed
            FlowLayout(spacing: Tokens.Space.s10) { ForEach(CarrierButtonStyle.Size.allCases, id: \.self) { content($0) } }.padding(Tokens.Space.s10)
        }
    }
}
#endif
