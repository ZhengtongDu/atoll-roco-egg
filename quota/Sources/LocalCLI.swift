import Darwin
import Foundation

private typealias JSON = [String: Any]

enum QuotaSource {
    static func fetch(previous: [Reading] = [], retry: Bool = false) async -> [Reading] {
        return await withTaskGroup(of: [Reading].self) { group in
            for provider in Provider.allCases {
                let old = provider.select(previous)
                if retry && provider != .agy {group.addTask {old}; continue}
                group.addTask {
                    await withCheckedContinuation { continuation in
                        DispatchQueue.global(qos:.utility).async {
                            continuation.resume(returning: LocalCLI.read(provider, previous:old))
                        }
                    }
                }
            }
            var rows: [Reading] = []
            for await result in group {rows += result}
            return rows
        }
    }
}

private enum Failure: Error {
    case absent, timeout, command, login, invalid, noWindow
    func code(_ p: Provider) -> String {
        switch self {
        case .absent: return "cli_missing"
        case .timeout: return "quota_timeout"
        case .command: return p == .agy ? "acp_protocol_error" : "cli_failed"
        case .login: return "cli_login"
        case .invalid: return "acp_invalid_quota_response"
        case .noWindow: return "no_window"
        }
    }
}

private enum LocalCLI {
    static func read(_ provider: Provider, previous: [Reading]) -> [Reading] {
        do {
            let payload = try run(provider)
            let rows: [Reading]
            switch provider {
            case .codex: rows = try codex(payload)
            case .agy: rows = try agy(payload)
            }
            guard !rows.isEmpty else {throw Failure.noWindow}
            return rows
        } catch {
            let reason = (error as? Failure) ?? .invalid
            let code = reason.code(provider)
            NSLog("%@ 查询失败 %@",provider.title,code)
            if reason == .timeout || reason == .command {
                let stale = previous.filter {$0.amount != nil}.map {
                    Reading(provider:provider,status:"stale",detail:code,window:$0.window,
                            remaining:$0.remaining,fetchedAt:$0.fetchedAt,resetsAt:$0.resetsAt)
                }
                if !stale.isEmpty {return stale}
            }
            return [Reading(provider:provider,status:reason == .absent || reason == .login ? "unconfigured" : "error",
                    detail:code,window:nil,remaining:nil,fetchedAt:Date(),resetsAt:nil)]
        }
    }

    // 固定使用安装时选定的程序。所有输出只在内存中解析，日志只记录错误类别。
    private static func run(_ p: Provider) throws -> JSON {
        let env = ProcessInfo.processInfo.environment
        let key = "ATOLL_" + p.command.uppercased() + "_BIN"
        guard let path = env[key], path.hasPrefix("/"),
              FileManager.default.isExecutableFile(atPath:path) else {throw Failure.absent}
        let process = Process()
        process.executableURL = URL(fileURLWithPath:path)
        process.currentDirectoryURL = URL(fileURLWithPath:"/")
        switch p {
        case .codex:
            process.arguments = ["app-server","--listen","stdio://","--disable","plugins","--disable","apps","--disable","hooks"]
        case .agy:
            process.arguments = ["-p","/usage","--output-format","json","--sandbox","--log-file","/dev/null"]
        }
        let output = Pipe(), input = Pipe()
        if p == .codex {process.standardInput = input} else {process.standardInput = FileHandle.nullDevice}
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer {
            if p == .codex {input.fileHandleForWriting.closeFile()}
            if process.isRunning {
                process.terminate()
                DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+1) {
                    if process.isRunning {kill(process.processIdentifier,SIGKILL)}
                }
            }
        }
        let until = ProcessInfo.processInfo.systemUptime + 32
        func send(_ body:JSON) throws {
            var data = try JSONSerialization.data(withJSONObject:body)
            data.append(10)
            try input.fileHandleForWriting.write(contentsOf:data)
        }
        if p == .codex {
            try send(["id":1,"method":"initialize","params":[
                "clientInfo":["name":"atoll_quota","version":"1.1.0"],"capabilities":JSON()]])
        }
        var buffer = Data()
        var total = 0
        var pollFD = pollfd(fd:output.fileHandleForReading.fileDescriptor,events:Int16(POLLIN),revents:0)
        var chunk = [UInt8](repeating:0,count:16384)
        while true {
            let left = until - ProcessInfo.processInfo.systemUptime
            guard left > 0 else {throw Failure.timeout}
            let ready = poll(&pollFD,1,Int32(left*1000))
            if ready < 0 && errno == EINTR {continue}
            guard ready > 0 else {throw ready == 0 ? Failure.timeout : Failure.command}
            let n = Darwin.read(pollFD.fd,&chunk,chunk.count)
            if n < 0 && errno == EINTR {continue}
            guard n >= 0 else {throw Failure.command}
            if n == 0 {break}
            total += n
            guard total <= 1_048_576 else {throw Failure.invalid}
            buffer.append(contentsOf:chunk.prefix(n))
            if p != .codex {continue}
            while let end = buffer.firstIndex(of:10) {
                let line = buffer.prefix(upTo:end)
                buffer.removeSubrange(...end)
                if line.isEmpty {continue}
                guard let reply = try JSONSerialization.jsonObject(with:line) as? JSON,
                      let id = reply["id"] as? Int else {continue}
                if reply["error"] != nil {throw failure(line)}
                if id == 1 {
                    try send(["method":"initialized"])
                    try send(["id":2,"method":"account/rateLimits/read","params":JSON()])
                } else if id == 2, let result = reply["result"] as? JSON {return result}
            }
        }
        guard p != .codex, !buffer.isEmpty else {throw Failure.command}
        while process.isRunning {
            if ProcessInfo.processInfo.systemUptime >= until {throw Failure.timeout}
            Thread.sleep(forTimeInterval:0.02)
        }
        guard process.terminationStatus == 0 else {throw failure(buffer)}
        guard let value = try JSONSerialization.jsonObject(with:buffer) as? JSON else {throw Failure.invalid}
        if value["is_error"] as? Bool == true || value["error"] != nil {throw failure(buffer)}
        return value
    }

    private static func failure(_ bytes: Data) -> Failure {
        let hint = String(decoding:bytes.prefix(4096),as:UTF8.self).lowercased()
        if ["login","log in","not logged","unauthenticated","unauthorized","sign in","401"].contains(where:hint.contains) {
            return .login
        }
        return .command
    }

    private static func reading(_ p:Provider,_ window:String,_ amount:Double,_ reset:Date?) throws -> Reading {
        guard (0...100).contains(amount) else {throw Failure.invalid}
        let now = Date()
        return Reading(provider:p,status:"ok",detail:nil,window:window,remaining:amount,
                       fetchedAt:now,resetsAt:reset)
    }

    private static func codex(_ value:JSON) throws -> [Reading] {
        guard let rates = value["rateLimits"] as? JSON ?? (value["rateLimitsByLimitId"] as? [String:JSON])?["codex"]
        else {throw Failure.noWindow}
        return try ["primary","secondary"].compactMap { key in
            guard let row = rates[key] as? JSON else {return nil}
            guard let used = row["usedPercent"] as? Double, let minutes = row["windowDurationMins"] as? Int,
                  minutes > 0 else {throw Failure.invalid}
            let name = minutes % 1440 == 0 ? "\(minutes/1440)d" : minutes % 60 == 0 ? "\(minutes/60)h" : "\(minutes)m"
            return try reading(.codex,name,100-used,(row["resetsAt"] as? Double).map(Date.init(timeIntervalSince1970:)))
        }
    }

    private static func agy(_ value:JSON) throws -> [Reading] {
        guard let command = value["command"] as? JSON, let data = command["data"] as? JSON,
              let groups = data["groups"] as? [JSON] else {throw Failure.invalid}
        var result: [String:Reading] = [:]
        for group in groups {
            guard let buckets = group["buckets"] as? [JSON] else {throw Failure.invalid}
            for bucket in buckets {
                guard let window = bucket["window"] as? String,
                      let value = bucket["remaining_fraction"] as? Double else {throw Failure.invalid}
                let name = ["five_hour":"5h","seven_day":"7d","weekly":"7d"][window.lowercased()] ?? window
                var reset: Date?
                if let time = bucket["reset_time"] as? String {
                    let iso = ISO8601DateFormatter()
                    reset = iso.date(from:time)
                    if reset == nil {
                        iso.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
                        reset = iso.date(from:time)
                    }
                    guard reset != nil else {throw Failure.invalid}
                }
                let row = try reading(.agy,name,value*100,reset)
                if value*100 < (result[name]?.remaining ?? 101) {result[name] = row}
            }
        }
        return Array(result.values)
    }

}
