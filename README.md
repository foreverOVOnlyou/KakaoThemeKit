# KakaoThemeKit

在 iOS 的 SwiftUI 聊天界面中读取和绘制 KakaoTalk 主题气泡。解析在设备上完成，使用 Apple 的 SwiftUI、UIKit 和 Compression，无第三方依赖。

## 运行示例

用 Xcode 15 或更高版本打开 Package.swift，选择 iOS 17 或更高版本的 iPhone 模拟器。在 ThemeDemo.swift 中打开 Canvas 和实时预览。内置的 FourCorners.ktheme 会展示左右气泡和连续消息，彩点可以用来观察拉伸时四角的位置。点「选择 .ktheme 文件」可以预览自己的主题。

在已有 iOS App 中，通过 Xcode 的 Add Package Dependencies → Add Local 添加此目录，并把 KakaoThemeKit 产品链接到 App target。将下面的视图放在窗口中即可打开同一示例。

```swift
import SwiftUI
import KakaoThemeKit

struct ContentView: View {
    var body: some View { ThemeDemo() }
}
```

## 接入聊天记录

打开主题时解析一次，保存实例供消息列表复用。

```swift
let theme = try KakaoChatTheme(data: themeData)
```

在 SwiftUI 视图中传入消息方向，以及这条消息是否紧跟同一人的上一条。应用自行决定分组时间间隔。

```swift
KakaoBubble("第一条消息", theme: theme, outgoing: true)
KakaoBubble("接着上一条", theme: theme, outgoing: true, joinsPrevious: true)
```

## 渲染原理

1. 从 ZIP 容器读取 KakaoTalkTheme.css 和 PNG，按 CSS 所在目录寻找同级 Images 文件夹。
2. 分别解析 MessageCellStyle-Send 和 MessageCellStyle-Receive。首条使用 -ios-background-image，连续消息优先使用 -ios-group-background-image，缺省时复用首条。
3. 同名图片按 @3x、@2x、原尺寸查找。用对应倍率创建 UIImage，将 CSS 的左、上偏移作为逻辑坐标，在该位置保留一个原图像素作为中心拉伸区，并推算右边和下边的固定宽度。SwiftUI 通过 resizable(capInsets:resizingMode:) 伸展图像。
4. 把 -ios-title-edgeinsets 和连续消息对应字段的上、左、下、右映射到 EdgeInsets，再根据 -ios-text-color 绘制文字。

当前支持 PNG、上述气泡规则、六位十六进制颜色、聊天背景色与背景图，以及输入栏的部分颜色。解析器只读取这些字段。头像、时间、列表布局和主题收藏由宿主应用实现。包内 Resource 是用于测试本库的最小示例。

## 许可

代码和内置的原创 FourCorners 素材采用 [MIT License](LICENSE)。用户自行导入的主题由各自作者授权。本项目为独立实现，与 Kakao 无隶属关系。
