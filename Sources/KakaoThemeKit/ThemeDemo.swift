import SwiftUI
import UniformTypeIdentifiers

public struct ThemeDemo: View {
    @State private var theme: KakaoChatTheme?
    @State private var picking = false
    @State private var errorText: String?

    public init() {}

    public var body: some View {
        VStack {
            if let theme {
                ScrollView {
                    VStack(spacing: 8) {
                        KakaoBubble("看气泡四角的小点。", theme: theme, outgoing: false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        KakaoBubble("看到了！", theme: theme, outgoing: true)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        KakaoBubble("换成多行文字，\n四个角依然留在原位。", theme: theme, outgoing: true, joinsPrevious: true)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }.padding()
                }.background {
                    if let data = theme.background, let image = UIImage(data: data) {
                        GeometryReader { proxy in
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                        }
                    } else { theme.canvas ?? Color.gray.opacity(0.12) }
                }
            }
            Button("选择 .ktheme 文件") { picking = true }
            if let errorText { Text(errorText).font(.footnote) }
        }
        .task {
            if theme == nil, let url = Bundle.module.url(forResource: "FourCorners", withExtension: "ktheme") {
                load(url)
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                load(url)
            } catch {
                if (error as NSError).code != NSUserCancelledError { errorText = error.localizedDescription }
            }
        }
    }

    private func load(_ url: URL) {
        do {
            theme = try KakaoChatTheme(data: Data(contentsOf: url, options: .mappedIfSafe))
            errorText = nil
        } catch { errorText = error.localizedDescription }
    }
}

#Preview { ThemeDemo() }
