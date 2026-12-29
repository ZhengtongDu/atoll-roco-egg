import AppKit

enum Atoll {
    static let host = "com.Ebullioscopic.Atoll"
    static let plugin = "io.github.zhengtongdu.AtollQuota"
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        return URLSession(configuration:config)
    }()
    static var running: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier:host).first
    }

    // 首次安装才申请扩展授权。用户撤销后保持关闭。
    static func authorize(install: Bool = false) async throws -> Bool {
        guard running != nil else {throw Issue("Atoll 未启动")}
        let ws = session.webSocketTask(with:URL(string:"ws://127.0.0.1:9020")!)
        ws.resume()
        let deadline = Task {
            do {try await Task.sleep(nanoseconds:install ? 60_000_000_000 : 5_000_000_000)}
            catch is CancellationError {return}
            ws.cancel(with:.goingAway, reason:nil)
        }
        defer {deadline.cancel(); ws.cancel(with:.normalClosure,reason:nil)}
        let id = UUID().uuidString
        let request: [String:Any] = ["jsonrpc":"2.0", "id":id,
            "method":install ? "atoll.requestAuthorization" : "atoll.checkAuthorization",
            "params":["bundleIdentifier":plugin]]
        let message = try JSONSerialization.data(withJSONObject:request)
        try await ws.send(.string(String(decoding:message,as:UTF8.self)))
        while true {
            let data: Data
            switch try await ws.receive() {
            case .string(let value): data = Data(value.utf8)
            case .data(let value): data = value
            @unknown default: throw Issue("Atoll 消息格式未知")
            }
            guard let object = try JSONSerialization.jsonObject(with:data) as? [String:Any] else {
                throw Issue("Atoll 回复格式错误")
            }
            guard object["id"] as? String == id else {continue}
            guard let result = object["result"] as? [String:Any], let ok = result["authorized"] as? Bool else {
                throw Issue("请检查 Atoll 的扩展设置")
            }
            return ok
        }
    }
}

@MainActor
struct Anchor {
    let number: Int
    let screen: NSScreen
    let frame: NSRect
    let edge: CGFloat
    let hasSideTab: Bool
    var probe: NSPoint { NSPoint(x:screen.frame.midX+145, y:screen.frame.maxY-75) }
    var open: Bool {
        NSWindow.windowNumber(at:probe,belowWindowWithWindowNumber:0) == number
    }
    private static let measurementDepth: CGFloat = 126
    var fits: Bool {
        let row = screen.frame.maxY-Self.measurementDepth
        return NSWindow.windowNumber(at:NSPoint(x:edge-1,y:row),belowWindowWithWindowNumber:0) == number &&
            NSWindow.windowNumber(at:NSPoint(x:edge,y:row),belowWindowWithWindowNumber:0) != number
    }

    func matches(_ other: Anchor) -> Bool {
        number == other.number && screen == other.screen && hasSideTab == other.hasSideTab &&
            abs(edge-other.edge) <= 1 && frame.maxY == other.frame.maxY
    }

    // Atoll 收起时仍保留大窗口。用两个不透明区域判断展开状态，再测量右边缘。
    static func locate(on screen: NSScreen, pid: pid_t) -> Anchor? {
        let center = screen.frame.midX, top = screen.frame.maxY
        func window(_ x:CGFloat, _ y:CGFloat) -> Int {
            NSWindow.windowNumber(at:NSPoint(x:x,y:top-y),belowWindowWithWindowNumber:0)
        }
        let id = window(center+145,75)
        guard id > 0, id == window(center-140,62),
              let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(id)) as? [[String:Any]],
              let item = info.first, item[kCGWindowOwnerPID as String] as? pid_t == pid,
              let layer = item[kCGWindowLayer as String] as? Int, layer >= 20,
              let bounds = item[kCGWindowBounds as String] as? [String:CGFloat],
              let width = bounds["Width"], width > 430,
              let origin = bounds["X"], origin <= center-140, origin+width > center+145,
              let originY = bounds["Y"], let primary = NSScreen.screens.first
        else {return nil}
        // 播放器可向单侧扩展，窗口包含两处采样点即可。用实际可见边缘定位。
        let island = screen.safeAreaInsets.top == 0 && originY >= primary.frame.maxY-top-1
        var inside = floor(center + 145)
        var outside = ceil(origin + width)
        guard window(inside,measurementDepth) == id else {return nil}
        while outside - inside > 1 {
            let mid = floor((inside+outside)/2)
            if window(mid,measurementDepth) == id {inside = mid} else {outside = mid}
        }
        let edge = outside
        let margin = island ? (UserDefaults(suiteName:Atoll.host)?.object(forKey:"dynamicIslandTopMargin") as? NSNumber)?.doubleValue ?? 6 : 0
        let useTab = !island && edge+19 <= screen.frame.maxX
        let frame = !useTab ? NSRect(x:edge-25,y:top-margin-75,width:22,height:69) :
            NSRect(x:edge-5,y:top-74,width:24,height:71)
        let anchor = Anchor(number:id,screen:screen,frame:frame,edge:edge,hasSideTab:useTab)
        return anchor.fits ? anchor : nil
    }
}
