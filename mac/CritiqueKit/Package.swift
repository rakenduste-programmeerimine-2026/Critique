// swift-tools-version: 5.10
// The data layer that the Mac app and the widget share. Issue #26 adds the client and the data calls.
import PackageDescription

let package = Package(
    name: "CritiqueKit",
    platforms: [.macOS(.v14)],
    products: [.library(name: "CritiqueKit", targets: ["CritiqueKit"])],
    dependencies: [.package(url: "https://github.com/supabase/supabase-swift", from: "2.0.0")],
    targets: [
        .target(name: "CritiqueKit", dependencies: [.product(name: "Supabase", package: "supabase-swift")]),
    ]
)
