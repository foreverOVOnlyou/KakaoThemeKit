import SwiftUI

struct KakaoBubbleSkin {
    let image: UIImage
    let caps: EdgeInsets
    let padding: EdgeInsets
    let ink: Color
}

public struct KakaoChatTheme {
    let outgoing: [KakaoBubbleSkin]
    let incoming: [KakaoBubbleSkin]
    public let background: Data?
    public let canvas, bar, button, sendFill, sendInk, inputInk: Color?

    public init(data: Data) throws {
        let files = try ZipArchiveReader.entries(from: data, entryLimit: 2048) { path in
            !path.contains("__MACOSX/") && (path.hasSuffix("KakaoTalkTheme.css") || path.lowercased().hasSuffix(".png"))
        }
        let invalid = NSError(domain: "KakaoChatTheme", code: 1, userInfo: [NSLocalizedDescriptionKey: "主题缺少可读取的聊天样式或气泡图片。"])
        guard let entry = files.first(where: { $0.key.components(separatedBy: "/").last == "KakaoTalkTheme.css" }),
              let raw = String(data: entry.value, encoding: .utf8) else { throw invalid }
        let folder = String(entry.key.dropLast("KakaoTalkTheme.css".count))
        let css = raw.replacingOccurrences(of: #"(?s)/\*.*?\*/"#, with: "", options: .regularExpression)
        func properties(_ selector: String) -> [String: String] {
            guard let start = css.range(of: selector + #"\s*\{"#, options: .regularExpression),
                  let end = css[start.upperBound...].firstIndex(of: "}") else { return [:] }
            var values: [String: String] = [:]
            for statement in css[start.upperBound..<end].split(separator: ";") {
                let parts = statement.split(separator: ":", maxSplits: 1)
                if parts.count == 2 {
                    values[parts[0].trimmingCharacters(in: .whitespacesAndNewlines)] = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            return values
        }
        func asset(_ token: Substring) -> (Data, CGFloat)? {
            let name = token.trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
            let stem = (name as NSString).deletingPathExtension
            for scale in [3, 2, 1] {
                let suffix = scale == 1 ? "" : "@\(scale)x"
                if let bytes = files[folder + "Images/" + stem + suffix + ".png"] { return (bytes, CGFloat(scale)) }
            }
            return nil
        }
        func lengths(_ tokens: [Substring]) -> [CGFloat] {
            tokens.compactMap { token in
                let raw = token.hasSuffix("px") ? token.dropLast(2) : token
                guard let number = Double(raw), number.isFinite, (0...2048).contains(number) else { return nil }
                return CGFloat(number)
            }
        }
        func skins(_ selector: String) throws -> [KakaoBubbleSkin] {
            let p = properties(selector)
            let rgb = UInt32((p["-ios-text-color"] ?? "#000000").trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
            let ink = Color(red: Double(rgb >> 16 & 255)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
            var result: [KakaoBubbleSkin] = []
            for prefix in ["-ios-", "-ios-group-"] {
                guard let spec = p[prefix + "background-image"] else {
                    if result.isEmpty { throw invalid }
                    break
                }
                let tokens = spec.split(whereSeparator: \.isWhitespace)
                guard let first = tokens.first, let (bytes, scale) = asset(first),
                      let image = UIImage(data: bytes, scale: scale) else { throw invalid }
                let offsets = lengths(Array(tokens.dropFirst()))
                let pad = lengths((p[prefix + "title-edgeinsets"] ?? "").split(whereSeparator: \.isWhitespace))
                guard offsets.count == 2, pad.count == 4 else { throw invalid }
                let pixel = 1 / scale
                let left = min(offsets[0], image.size.width - pixel)
                let top = min(offsets[1], image.size.height - pixel)
                let caps = EdgeInsets(top: top, leading: left, bottom: max(0, image.size.height-top-pixel), trailing: max(0, image.size.width-left-pixel))
                result.append(KakaoBubbleSkin(image: image, caps: caps, padding: EdgeInsets(top: pad[0], leading: pad[1], bottom: pad[2], trailing: pad[3]), ink: ink))
            }
            return result
        }
        func color(_ value: String?) -> Color? {
            guard let value, value.first == "#", value.count == 7, let rgb = UInt32(value.dropFirst(), radix: 16) else { return nil }
            return Color(red: Double(rgb >> 16)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
        }
        let input = properties("InputBarStyle-Chat")
        canvas = color(properties("BackgroundStyle-ChatRoom")["background-color"])
        bar = color(input["background-color"])
        button = color(input["-ios-button-normal-foreground-color"])
        sendFill = color(input["-ios-send-normal-background-color"])
        sendInk = color(input["-ios-send-normal-foreground-color"])
        inputInk = color(input["-ios-button-text-color"])
        outgoing = try skins("MessageCellStyle-Send")
        incoming = try skins("MessageCellStyle-Receive")
        background = properties("BackgroundStyle-ChatRoom")["-ios-background-image"].flatMap { asset($0[...])?.0 }
    }
}

