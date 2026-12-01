import SwiftUI

public struct KakaoBubble: View {
    private let text: String
    private let skin: KakaoBubbleSkin

    public init(_ text: String, theme: KakaoChatTheme, outgoing: Bool, joinsPrevious: Bool = false) {
        self.text = text
        let skins = outgoing ? theme.outgoing : theme.incoming
        skin = skins[joinsPrevious ? skins.count - 1 : 0]
    }

    public var body: some View {
        Text(text)
            .foregroundStyle(skin.ink)
            .padding(skin.padding)
            .frame(minWidth: skin.image.size.width, minHeight: skin.image.size.height)
            .background {
                Image(uiImage: skin.image).resizable(capInsets: skin.caps, resizingMode: .stretch)
            }
    }
}
