import Foundation
import Network

// 按钮只发送这一轮的确认，消息由系统 WebSocket 协议处理。
final class Purchase {
    private let queue = DispatchQueue(label:identifier + ".button")
    private let listener: NWListener
    private let token = UUID().uuidString
    private let wake: AsyncStream<Void>.Continuation
    private var clients = 0
    private var port: UInt16 = 0
    private static let file = Storage.folder.appendingPathComponent("purchased.json")

    private struct Confirmation: Codable {
        let round: String
    }

    private struct Message: Decodable {
        let round: String
        let token: String
    }

    static func confirmed(_ round: String) throws -> Bool {
        guard FileManager.default.fileExists(atPath:file.path) else { return false }
        return try JSONDecoder().decode(Confirmation.self,from:Data(contentsOf:file)).round == round
    }

    init(wake: AsyncStream<Void>.Continuation) throws {
        self.wake = wake
        let config = NWParameters.tcp
        config.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:.any)
        let web = NWProtocolWebSocket.Options()
        web.maximumMessageSize = 1024
        config.defaultProtocolStack.applicationProtocols.insert(web,at:0)
        listener = try NWListener(using:config)
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void,Error>) in
            listener.newConnectionHandler = { [weak self] client in self?.receive(client) }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    guard port == 0, let assigned = listener.port else { return }
                    port = assigned.rawValue
                    continuation.resume()
                case .failed(let error):
                    if port == 0 { continuation.resume(throwing:error) }
                    else { log("本机按钮服务关闭。\(error.localizedDescription)"); exit(1) }
                default: break
                }
            }
            listener.start(queue:queue)
        }
    }

    func options(round: String) throws -> String {
        let settings: Object = ["url":"ws://127.0.0.1:\(port)", "message":["token":token,"round":round]]
        return String(decoding:try JSONSerialization.data(withJSONObject:settings,options:.sortedKeys),as:UTF8.self)
    }

    private func receive(_ client: NWConnection) {
        guard clients < 8 else { client.cancel(); return }
        clients += 1
        client.stateUpdateHandler = { [weak self] state in
            if case .cancelled = state { self?.clients -= 1 }
        }
        client.start(queue:queue)
        queue.asyncAfter(deadline:.now()+5) { client.cancel() }
        client.receiveMessage { [weak self] bytes, _, _, error in
            guard let self, let bytes, error == nil else { client.cancel(); return }
            let result: String
            do {
                let message = try JSONDecoder().decode(Message.self,from:bytes)
                guard message.token == token else { client.cancel(); return }
                guard let stock = try Storage.load().stock, stock.egg != nil, stock.current(Date()),
                      stock.roundID == message.round else { throw Problem("本轮已经结束") }
                try JSONEncoder().encode(Confirmation(round:stock.roundID)).write(to:Self.file,options:.atomic)
                log("已确认买到，本轮停止提醒")
                wake.yield(())
                result = "ok"
            } catch {
                log("确认购买失败。\(error.localizedDescription)")
                result = "error"
            }
            let metadata = NWProtocolWebSocket.Metadata(opcode:.text)
            let context = NWConnection.ContentContext(identifier:"receipt",metadata:[metadata])
            client.send(content:Data(result.utf8),contentContext:context,isComplete:true,
                        completion:.contentProcessed { _ in client.cancel() })
        }
    }
}
