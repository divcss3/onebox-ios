// swift-tools-version: 6.2
import PackageDescription

// 目标之间的依赖方向：OneBoxCore ← OneBoxDesign ← OneBoxShell，OneBoxTestSupport 与 OneBoxFixtures 只依赖 OneBoxCore；
// OneBoxFixtures 是夹具模式的假传输，不发布成产品：App 的 Debug 构建把它的源文件直接编进自己（见 project.yml），
// Release 排除，所以发布的二进制里没有它；外壳与应用都不依赖它；
// 之后加的每个应用的 Tool 目标只依赖 Core 与 Design，不依赖 Shell，也不互相依赖。
// 警告一律当错误，与 App 目标的 SWIFT_TREAT_WARNINGS_AS_ERRORS 保持一致。
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "OneBoxKit",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "OneBoxCore", targets: ["OneBoxCore"]),
        .library(name: "OneBoxDesign", targets: ["OneBoxDesign"]),
        .library(name: "OneBoxShell", targets: ["OneBoxShell"]),
        .library(name: "ToolFiles", targets: ["ToolFiles"]),
        .library(name: "ToolSystem", targets: ["ToolSystem"]),
        .library(name: "ToolMonitor", targets: ["ToolMonitor"]),
        .library(name: "ToolRewards", targets: ["ToolRewards"]),
        .library(name: "ToolBackup", targets: ["ToolBackup"]),
        .library(name: "ToolWeizhang", targets: ["ToolWeizhang"]),
        .library(name: "ToolAgent", targets: ["ToolAgent"]),
        .library(name: "ToolClash", targets: ["ToolClash"]),
        .library(name: "ToolFund", targets: ["ToolFund"]),
        .library(name: "ToolBinance", targets: ["ToolBinance"]),
        .library(name: "ToolPlaces", targets: ["ToolPlaces"]),
        .library(name: "ToolMeshRemote", targets: ["ToolMeshRemote"]),
        .library(name: "ToolV2ex", targets: ["ToolV2ex"]),
        // onebox:ios-products
    ],
    // 三方依赖都用 exact 钉死，名单与版本写法由 scripts/ios-architecture.test.mjs 守着：
    // swift-markdown 给 Agent 页渲染 Markdown（只有 ToolAgent 能用）；swift-cmark 是它的传递依赖，
    // 它的清单只写了 from: "0.9.0"，不在这里钉住，就会随 0.x 的新版本漂移。
    // SwiftTerm 给 MeshRemote 的 SSH 终端用（只有 MeshRemote 能用）；swift-argument-parser 是它清单里的传递依赖，同样钉住。
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", exact: "0.9.0"),
        .package(url: "https://github.com/swiftlang/swift-cmark.git", exact: "0.9.0"),
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.13.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", exact: "1.8.2"),
    ],
    targets: [
        .target(name: "OneBoxCore", swiftSettings: strict),
        .target(name: "OneBoxDesign", dependencies: ["OneBoxCore"], swiftSettings: strict),
        .target(name: "OneBoxShell", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .target(name: "OneBoxTestSupport", dependencies: ["OneBoxCore"], swiftSettings: strict),
        .target(name: "OneBoxFixtures", dependencies: ["OneBoxCore"], swiftSettings: strict),
        .testTarget(name: "OneBoxCoreTests", dependencies: ["OneBoxCore", "OneBoxTestSupport"], swiftSettings: strict),
        .testTarget(
            name: "OneBoxDesignTests", dependencies: ["OneBoxDesign", "OneBoxCore", "OneBoxTestSupport"],
            swiftSettings: strict),
        .testTarget(
            name: "OneBoxShellTests",
            dependencies: ["OneBoxShell", "OneBoxDesign", "OneBoxCore", "OneBoxTestSupport"], swiftSettings: strict),
        .testTarget(
            name: "OneBoxFixturesTests", dependencies: ["OneBoxFixtures", "OneBoxCore", "OneBoxTestSupport"],
            swiftSettings: strict),
        .testTarget(
            name: "OneBoxTestSupportTests", dependencies: ["OneBoxTestSupport", "OneBoxCore"], swiftSettings: strict),
        .target(name: "ToolFiles", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(name: "ToolFilesTests", dependencies: ["ToolFiles", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolSystem", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(name: "ToolSystemTests", dependencies: ["ToolSystem", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolMonitor", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(
            name: "ToolMonitorTests", dependencies: ["ToolMonitor", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolRewards", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(
            name: "ToolRewardsTests", dependencies: ["ToolRewards", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolBackup", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(name: "ToolBackupTests", dependencies: ["ToolBackup", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolWeizhang", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(
            name: "ToolWeizhangTests", dependencies: ["ToolWeizhang", "OneBoxTestSupport", "OneBoxFixtures"],
            swiftSettings: strict),
        .target(
            name: "ToolAgent",
            dependencies: ["OneBoxCore", "OneBoxDesign", .product(name: "Markdown", package: "swift-markdown")],
            swiftSettings: strict),
        .testTarget(
            name: "ToolAgentTests", dependencies: ["ToolAgent", "OneBoxTestSupport", "OneBoxFixtures"],
            swiftSettings: strict),
        .target(name: "ToolClash", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(name: "ToolClashTests", dependencies: ["ToolClash", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolFund", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(name: "ToolFundTests", dependencies: ["ToolFund", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolBinance", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(
            name: "ToolBinanceTests", dependencies: ["ToolBinance", "OneBoxTestSupport"], swiftSettings: strict),
        .target(name: "ToolPlaces", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(
            name: "ToolPlacesTests", dependencies: ["ToolPlaces", "OneBoxTestSupport", "OneBoxFixtures"],
            swiftSettings: strict),
        // MeshRemote 是上游 divcss3/MeshRemote 的源码镜像，保留它自己的 Swift 5 语言模式与宽松警告，
        // 免得每次同步上游都被 OneBox 的严格并发与警告即错误挡下；接入层 ToolMeshRemote 仍是 Swift 6。
        .target(
            name: "MeshRemote",
            dependencies: [.product(name: "SwiftTerm", package: "swiftterm")],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "MeshRemoteTests", dependencies: ["MeshRemote"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(
            name: "ToolMeshRemote", dependencies: ["OneBoxCore", "OneBoxDesign", "MeshRemote"],
            swiftSettings: strict),
        .testTarget(
            name: "ToolMeshRemoteTests", dependencies: ["ToolMeshRemote"], swiftSettings: strict),
        .target(name: "ToolV2ex", dependencies: ["OneBoxCore", "OneBoxDesign"], swiftSettings: strict),
        .testTarget(name: "ToolV2exTests", dependencies: ["ToolV2ex", "OneBoxTestSupport"], swiftSettings: strict),
        // onebox:ios-targets
    ],
    swiftLanguageModes: [.v6]
)
