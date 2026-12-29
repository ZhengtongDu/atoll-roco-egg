import Foundation

let identifier = "io.github.zhengtongdu.AtollRocoEgg"
let tabID = "roco-merchant"
let liveID = "roco-egg-on-sale"
private let accent = ["red":0.60,"green":0.80,"blue":0.95,"alpha":1.0]
typealias Object = [String:Any]

final class Atoll {
    private var connection: URLSessionWebSocketTask?
    private var rendered: String?
    private var lastContact = Date.distantPast
    private(set) var connected = false
    private(set) var presented = false

    func disconnect() {
        connection?.cancel(with:.goingAway,reason:nil)
        connection = nil
        rendered = nil
        connected = false
        presented = false
    }

    private func rpc(_ method: String, _ params: Object = [:]) async throws -> Object {
        guard let ws = connection else { throw Problem("Atoll 连接已断开") }
        let id = UUID().uuidString
        let body: Object = ["jsonrpc":"2.0","id":id,"method":"atoll." + method,
                            "params":params.merging(["bundleIdentifier":identifier]) { _,new in new }]
        let data = try JSONSerialization.data(withJSONObject:body)
        let timeout = Task {
            do { try await Task.sleep(nanoseconds:12_000_000_000) } catch { return }
            ws.cancel(with:.goingAway,reason:nil)
        }
        defer { timeout.cancel() }
        try await ws.send(.string(String(decoding:data,as:UTF8.self)))
        while true {
            let reply: Data
            switch try await ws.receive() {
            case .data(let bytes): reply = bytes
            case .string(let text): reply = Data(text.utf8)
            @unknown default: throw Problem("Atoll 消息格式未知")
            }
            guard let response = try JSONSerialization.jsonObject(with:reply) as? Object else {
                throw Problem("Atoll 响应格式错误")
            }
            guard response["id"] as? String == id else { continue }
            if let error = response["error"] as? Object {
                throw Problem(error["message"] as? String ?? "Atoll 拒绝了请求")
            }
            guard let result = response["result"] as? Object, result["success"] as? Bool != false else {
                throw Problem("Atoll 未确认操作")
            }
            lastContact = Date()
            return result
        }
    }

    func connect(authorized: Bool) async throws {
        if connection == nil {
            let ws = URLSession.shared.webSocketTask(with:URL(string:"ws://127.0.0.1:9020")!)
            connection = ws
            ws.resume()
        }
        if !connected || Date().timeIntervalSince(lastContact) > 55 {
            let result = try await rpc(authorized ? "checkAuthorization" : "requestAuthorization")
            guard result["authorized"] as? Bool == true else {
                throw Problem("请在 Atoll 的扩展设置中允许远行商人插件")
            }
            connected = true
        }
    }

    static func finished(_ active: String, _ stock: Stock?, _ now: Date) throws -> Bool {
        guard let stock, stock.current(now), stock.roundID == active, stock.egg != nil else { return true }
        return try Purchase.confirmed(active)
    }

    func dismiss(_ state: inout State) async throws {
        try await connect(authorized:state.authorized)
        _ = try await rpc("dismissLiveActivity", ["activityID":liveID])
        state.active = nil
    }

    func sync(_ state: inout State, now: Date, purchase: Purchase) async throws {
        try await connect(authorized:state.authorized)
        state.authorized = true
        if let active = state.active, try Self.finished(active,state.stock,now) {
            try await dismiss(&state)
        }
        let html = try Panel.render(state,now:Date(),purchase:purchase)
        if html != rendered {
            let content: Object = ["html":html,"preferredHeight":204,"isTransparent":true,
                                   "allowLocalhostRequests":true,"allowRemoteRequests":false]
            let tab: Object = ["title":"远行商人","iconSymbolName":"sparkles","preferredHeight":262,
                               "sections":[],"webContent":content,"allowWebInteraction":true,"contentLayout":"contentOnly"]
            let descriptor: Object = ["id":tabID,"bundleIdentifier":identifier,"priority":"normal",
                                      "accentColor":accent,"metadata":["source":"roco"],"tab":tab]
            _ = try await rpc(presented ? "updateNotchExperience" : "presentNotchExperience", ["descriptor":descriptor])
            rendered = html
            presented = true
        }
        guard state.problem == nil, let goods = state.stock, let egg = goods.egg,
              goods.canNotify(at:Date(),last:state.notified,purchased:try Purchase.confirmed(goods.roundID)) else { return }
        let title = "远行商人有炫彩蛋"
        let subtitle = "\(egg.displayPrice) · \(goods.until) 下架"
        let descriptor: Object = [
            "id":liveID,"bundleIdentifier":identifier,"title":title,"subtitle":subtitle,"priority":"normal",
            "leadingIcon":["type":"symbol","name":"sparkles","size":15,"weight":"semibold"],
            "trailingContent":["type":"text","text":goods.until+" 前","color":accent,
                               "font":["size":12,"weight":"semibold","design":"rounded","isMonospacedDigit":true]],
            "accentColor":accent,"progress":0,"allowsMusicCoexistence":true,"centerTextStyle":"inheritUser",
            "sneakPeekConfig":["enabled":true,"duration":5.0,"style":"standard","showOnUpdate":false],
            "sneakPeekTitle":title,"sneakPeekSubtitle":subtitle,"metadata":["round":goods.roundID]
        ]
        _ = try await rpc("presentLiveActivity",["descriptor":descriptor])
        state.notified = goods.roundID
        state.active = goods.roundID
    }

    func remove() async throws {
        try await connect(authorized:true)
        var failures: [String] = []
        do { _ = try await rpc("dismissLiveActivity",["activityID":liveID]) }
        catch { failures.append(error.localizedDescription) }
        do { _ = try await rpc("dismissNotchExperience",["experienceID":tabID]) }
        catch { failures.append(error.localizedDescription) }
        disconnect()
        if !failures.isEmpty { throw Problem(failures.joined(separator:"，")) }
    }
}

enum Panel {
    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;")
            .replacingOccurrences(of:">",with:"&gt;").replacingOccurrences(of:"\"",with:"&quot;")
            .replacingOccurrences(of:"'",with:"&#39;")
    }
    static func render(_ state: State, now: Date, purchase: Purchase) throws -> String {
        guard let url = Bundle.main.url(forResource:"Panel",withExtension:"html") else { throw Problem("缺少 Panel.html") }
        let template = try String(contentsOf:url,encoding:.utf8)
        let next = Beijing.next(now)
        let clock = Beijing.format(next)
        let label = Beijing.calendar.isDate(now,inSameDayAs:next) ? clock : "明天 " + clock
        let stock = state.stock.flatMap { $0.current(now) ? $0 : nil }
        let egg = stock?.egg
        let bought = try stock.map { try Purchase.confirmed($0.roundID) } ?? false
        let action = try stock.flatMap { current in
            current.egg != nil && !bought ? try purchase.options(round:current.roundID) : nil
        } ?? "null"
        let retrying = state.problem != nil && Beijing.slot(now) != nil
        let heading: String
        let detail: String
        let badge: String
        if bought {
            heading = "本轮已买到"
            detail = "本轮不再提醒，下一轮继续查看"
            badge = "已确认"
        } else if let current = stock {
            heading = egg != nil ? "炫彩精灵蛋在售" : "本轮没有炫彩蛋"
            detail = egg.map { $0.displayPrice + "  ·  " + $0.displayLimit }
                ?? current.products.map(\.name).joined(separator:"、")
            badge = current.until + " 下架"
        } else if retrying {
            heading = "本轮还没查到"
            detail = "货架尚未更新或网络连接失败"
            badge = "等待复查"
        } else {
            heading = Beijing.roundEnd(now) == nil ? "远行商人休息中" : "等待下一次检查"
            detail = "每天 10:00 到 20:00，间隔两小时"
            badge = "北京时间"
        }
        let stamp = stock.map { $0.source + " · " + Beijing.format($0.checked) + " 查询" } ?? "洛克王国：世界"
        let footer = retrying ? "本轮查询异常" : "下次检查 " + label
        let values = ["STATE":egg == nil || bought ? "quiet" : "sale","TITLE":heading,"DETAIL":detail,"BADGE":badge,
                      "STAMP":stamp,"FOOTER":footer,"EXPIRY":String(Int(stock?.end.timeIntervalSince1970 ?? 0))]
        return values.reduce(template.replacingOccurrences(of:"@ACTION@",with:action)) { html, entry in
            html.replacingOccurrences(of:"@\(entry.key)@",with:escaped(entry.value))
        }
    }
}
