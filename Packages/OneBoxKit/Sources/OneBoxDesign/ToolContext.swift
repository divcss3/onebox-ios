import Foundation
import OneBoxCore
import SwiftUI

/// ServerInfo 是工具要知道的服务器信息：地址（拼公开链接用）与版本（取不到就是 nil）。
public struct ServerInfo: Sendable, Equatable {
    public let address: ServerAddress
    public var version: String?

    public init(address: ServerAddress, version: String? = nil) {
        self.address = address
        self.version = version
    }

    /// publicURL 拼出服务器上一个公开地址，`path` 以 `/` 开头（如文件管理的 `/file/Ab1234`）。
    public func publicURL(path: String) -> URL? {
        URL(string: path, relativeTo: address.url)?.absoluteURL
    }
}

/// ToolContext 是外壳交给每个工具根视图的上下文：工具要用的一切都从这里取，不自己造网络客户端，也不自己弹提示。
///
/// 外壳在登录之后造一个、经环境（`\.toolContext`）交下去；换人登录、退出时丢掉，所以里面的缓存不会跨人。
@MainActor
public struct ToolContext {
    /// api 已带门禁令牌与会话令牌；所有请求都经它。
    public let api: APIClient
    /// identity 是现在登录的人：邮箱、是不是超管、被授权了哪些应用。
    public let identity: Identity
    public let server: ServerInfo
    /// tools 是全部已注册应用的元数据（系统管理的授权清单要用）。
    public let tools: [ToolMeta]
    public let toasts: ToastCenter
    public let leaveGuard: LeaveGuard
    /// images 是这次登录里取过的图的内存缓存，`RemoteImage` 用它。
    public let images: RemoteImageCache
    /// orientation 用来报告当前页面要不要放开横屏（目前只有 MeshRemote 的远程桌面页用），默认锁竖屏。
    public let orientation: OrientationController

    public init(
        api: APIClient, identity: Identity, server: ServerInfo, tools: [ToolMeta],
        toasts: ToastCenter = ToastCenter(), leaveGuard: LeaveGuard = LeaveGuard(),
        images: RemoteImageCache = RemoteImageCache(), orientation: OrientationController? = nil
    ) {
        self.api = api
        self.identity = identity
        self.server = server
        self.tools = tools
        self.toasts = toasts
        self.leaveGuard = leaveGuard
        self.images = images
        self.orientation = orientation ?? .shared
    }

    /// perform 做一件会改动数据的事：成功交回结果；失败弹一条错误提示（服务器的原话，没有就是兜底文案）并交回 nil。
    /// 取消不是失败，不弹；被门禁挡下（`请先登录`）也不弹：认证流程会接手，再弹一条只会添乱。
    /// 读数据不走这里：读失败写在界面里（`LoadState.failed`），不弹提示。
    public func perform<Value>(_ work: () async throws -> Value) async -> Value? {
        do {
            return try await work()
        } catch is CancellationError {
            return nil
        } catch  where isGateRefusal(error) {
            return nil
        } catch {
            toasts.error(describeError(error))
            return nil
        }
    }
}

extension EnvironmentValues {
    /// toolContext 是外壳放进环境的上下文；只有工具根视图以下才有，所以是可选的。
    @Entry public var toolContext: ToolContext?
}
