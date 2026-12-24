#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

struct ComponentAttachmentRowVariants: View {
    var body: some View {
        ComponentSection("1 · one row that scrolls sideways") {
            ComponentSample("three files") { box(3) }
            ComponentSample("ten files — as tall as three") { box(10) }
            ComponentSample("no files — ten add 52 pt at most") { box(0) }
        }
        ComponentSection("2 · the control beside it") {
            ComponentSample("IconButton(size: .control)") {
                IconButton(icon: .plus, name: Copy.chatAttachFile(), size: .control, action: {}).padding(Tokens.Space.s10)
            }
        }
    }

    private func box(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            if count > 0 {
                AttachmentRow {
                    ForEach(0..<count, id: \.self) { index in
                        AttachmentChip(file: AttachedFile(path: "/sample/\(sample(.value))-\(index + 1).md", kind: .code), remove: {})
                    }
                }
            }
            Text(sample(.value))
        }
        .padding(Tokens.Space.s14)
        .accessibilityElement(children: .contain)
    }
}
#endif
