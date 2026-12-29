import Foundation

@main struct Live {
    static func main() async {
        do { try await verify() }
        catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }
    static func verify() async throws {
        let now = Date()
        let slots = (0...23).filter {
            let hour = Beijing.time($0,on:now)
            return Beijing.slot(hour) == hour
        }
        precondition(slots == [10,12,14,16,18,20])
        precondition(Beijing.slot(Beijing.time(20,on:now).addingTimeInterval(60)) == nil)
        precondition(Beijing.slot(Beijing.time(10,on:now).addingTimeInterval(-1)) == nil)
        print("北京时间检查时段",slots)
        guard Beijing.roundEnd(now) != nil else { print("当前休市，需在营业时间验证实时货架"); return }
        for url in [Merchant.primary,Merchant.secondary] {
            let result = try await Merchant.fetch(url)
            precondition(result.current(Date()) && !result.current(result.end))
            precondition(!result.canNotify(at:result.end,last:nil,purchased:false))
            precondition(!result.canNotify(at:result.checked,last:result.roundID,purchased:false))
            precondition(!result.canNotify(at:result.checked,last:nil,purchased:true))
            precondition(result.canNotify(at:result.checked,last:nil,purchased:false)
                         == (result.egg != nil && Beijing.slot(result.checked) != nil))
            print(result.source, result.roundID, result.products, result.egg != nil)
        }
    }
}
