import Foundation

enum QQWebPolicy {
    static func allows(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased(),
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
        return host == "qq.com" || host.hasSuffix(".qq.com") || host == "tencent.com" || host.hasSuffix(".tencent.com")
    }
}
