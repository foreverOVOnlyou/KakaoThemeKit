// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KakaoThemeKit",
    platforms: [.iOS(.v17)],
    products: [.library(name: "KakaoThemeKit", targets: ["KakaoThemeKit"])],
    targets: [.target(name: "KakaoThemeKit", resources: [.copy("Resources/FourCorners.ktheme")])]
)
