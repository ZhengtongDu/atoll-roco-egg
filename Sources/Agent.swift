import Foundation
import Darwin

struct State: Codable, Equatable {
    var pid: Int32?
    var stock: Stock?
    var scheduled: Date?
    var lastAttempt: Date?
    var nextRetry: Date?
    var attempts = 0
    var problem: String?
    var primaryError: String?
    var atollError: String?
    var authorized = false
    var connected = false
    var tab = false
    var notified: String?
    var active: String?

    mutating func check(_ now: Date) async {
        guard let slot = Beijing.slot(now) else { return }
        if scheduled != slot {
            scheduled = slot
            attempts = 0
            nextRetry = nil
        }
        guard attempts == 0 || (nextRetry ?? .distantFuture) <= now else { return }
        attempts += 1
        lastAttempt = now
        nextRetry = nil
        primaryError = nil
        do {
            stock = try await Merchant.fetch(Merchant.primary)
            problem = nil
        } catch {
            primaryError = error.localizedDescription
            log("好游快爆查询失败，正在核对 Wiki。\(error.localizedDescription)")
            do {
                stock = try await Merchant.fetch(Merchant.secondary)
                problem = nil
            } catch {
                problem = "两个来源都未确认本轮商品。\(error.localizedDescription)"
                log(problem!)
                let delays = Beijing.calendar.component(.hour,from:slot) == 20 ? [10,10,10] : [90,240,420]
                if attempts <= delays.count {
                    let retry = Date().addingTimeInterval(Double(delays[attempts-1]))
                    if Beijing.slot(retry) == slot { nextRetry = retry }
                }
                return
            }
        }
        if let stock {
            log("\(stock.source) 本轮 \(stock.products.count) 件商品，\(stock.egg == nil ? "没有炫彩蛋" : "有炫彩蛋")，\(stock.until) 下架")
        }
    }
}

func log(_ text: String) {
    FileHandle.standardError.write(Data((Beijing.format(Date(),"yyyy-MM-dd HH:mm:ss") + "  " + text + "\n").utf8))
}

enum Storage {
    static let folder = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        .appendingPathComponent("AtollRocoEgg",isDirectory:true)
    static let file = folder.appendingPathComponent("status.json")
    static func load() throws -> State {
        guard FileManager.default.fileExists(atPath:file.path) else { return State() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(State.self,from:Data(contentsOf:file))
    }
    static func save(_ state: State) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(state).write(to:file,options:.atomic)
    }
}

@main struct Agent {
    static func main() async {
        do { try await run() }
        catch { log(error.localizedDescription); exit(1) }
    }

    static func run() async throws {
        let atoll = Atoll()
        if CommandLine.arguments.contains("--remove") { try await atoll.remove(); return }
        if CommandLine.arguments.contains("--status") {
            let s = try Storage.load()
            print("Atoll 连接 \(s.connected) · 标签页 \(s.tab)")
            if let checked = s.lastAttempt {
                print("上次查询",Beijing.format(checked,"MM-dd HH:mm:ss"),"北京时间")
            }
            if let stock = s.stock, stock.current(Date()) {
                print("\(stock.source) · \(stock.until) 下架")
                for p in stock.products { print(p.name,p.displayPrice,p.displayLimit) }
                if try Purchase.confirmed(stock.roundID) { print("已买到，本轮不再提醒") }
                else if stock.egg != nil { print(s.notified == stock.roundID ? "本轮已提醒" : "本轮尚未提醒") }
            } else { print("暂无本轮有效货架") }
            print("下次例行检查",Beijing.format(Beijing.next(Date()),"MM-dd HH:mm"),"北京时间")
            if let retry = s.nextRetry, retry > Date() { print("下次复查",Beijing.format(retry,"HH:mm:ss")) }
            for issue in [s.primaryError,s.problem,s.atollError].compactMap({ $0 }) { print(issue) }
            guard let pid = s.pid, kill(pid,0) == 0, s.connected, s.tab, s.atollError == nil else {
                throw Problem("插件尚未就绪，请检查 Atoll 的扩展设置及 agent.log")
            }
            try await atoll.connect(authorized:true)
            atoll.disconnect()
            if s.problem != nil && Beijing.slot(Date()) != nil { throw Problem("本轮数据尚未核实") }
            return
        }
        guard CommandLine.arguments.count == 1 else { throw Problem("不支持的启动参数") }
        try FileManager.default.createDirectory(at:Storage.folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let lock = open(Storage.folder.appendingPathComponent("agent.lock").path,O_CREAT|O_RDWR,0o600)
        guard lock >= 0, flock(lock,LOCK_EX|LOCK_NB) == 0 else { throw Problem("插件已在运行或无法锁定数据目录") }
        defer { close(lock) }
        var state = try Storage.load()
        state.pid = getpid()
        state.connected = false
        state.tab = false
        try Storage.save(state)
        var retryAt = Date.distantPast
        var failures = 0
        let (events, wake) = AsyncStream<Void>.makeStream(bufferingPolicy:.bufferingNewest(1))
        var iterator = events.makeAsyncIterator()
        let purchase = try Purchase(wake:wake)
        try await purchase.start()
        while true {
            let previous = state
            let now = Date()
            // 到点先关闭上一轮提醒，网络慢时也不让旧提示继续显示。
            if let active = state.active, Date() >= retryAt, try Atoll.finished(active,state.stock,now) {
                do {
                    try await atoll.dismiss(&state)
                    try Storage.save(state)
                } catch {
                    log("关闭提醒失败。\(error.localizedDescription)")
                    atoll.disconnect()
                }
            }
            await state.check(now)
            if state != previous { try Storage.save(state) }
            if Date() >= retryAt {
                do {
                    try await atoll.sync(&state,now:Date(),purchase:purchase)
                    state.atollError = nil
                    failures = 0
                } catch {
                    atoll.disconnect()
                    failures += 1
                    let message = error.localizedDescription
                    if message != state.atollError { log("Atoll 连接失败。\(message)") }
                    state.atollError = message
                    retryAt = Date().addingTimeInterval(min(90,Double(failures * 10)))
                }
                state.connected = atoll.connected
                state.tab = atoll.presented
            }
            if state != previous { try Storage.save(state) }
            let next = [Beijing.next(Date()),state.nextRetry,state.stock?.end].compactMap { $0 }
                .filter { $0 > Date() }.min() ?? .distantFuture
            let seconds = max(0.05,min(15,next.timeIntervalSinceNow))
            let timer = Task {
                try await Task.sleep(nanoseconds:UInt64(seconds * 1_000_000_000))
                wake.yield(())
            }
            _ = await iterator.next()
            timer.cancel()
        }
    }
}
