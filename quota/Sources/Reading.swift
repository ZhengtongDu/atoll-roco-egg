import Foundation

struct Issue: LocalizedError {
    let errorDescription: String?
    init(_ message: String) {errorDescription = message}
}

enum Provider: Int, CaseIterable {
    case codex, agy
    var title: String {self == .codex ? "Codex" : "Antigravity"}
    var icon: String {self == .codex ? "codex" : "antigravity"}
    var command: String {self == .codex ? "codex" : "agy"}

    func select(_ records: [Reading]) -> [Reading] {
        records.filter {$0.provider == self}.sorted {
            ($0.rank, $0.window ?? "") < ($1.rank, $1.window ?? "")
        }
    }

    func rows(_ source: [Reading], details: Bool) -> [QuotaRow] {
        let selected = select(source)
        var result = selected.compactMap { row -> QuotaRow? in
            guard let name = row.window else {return nil}
            return QuotaRow(name:["5h":"5 小时","7d":"7 天"][name] ?? name, reading:row)
        }
        if self == .agy {
            if !selected.contains(where:{$0.window == "5h"}) {
                result.insert(QuotaRow(name:"5 小时",reading:nil),at:0)
            }
            if !selected.contains(where:{$0.window == "7d"}) {
                result.insert(QuotaRow(name:"7 天",reading:nil),at:1)
            }
        }
        if result.isEmpty {return [QuotaRow(name:"剩余额度",reading:nil)]}
        return Array(result.prefix(details ? 8 : 2))
    }
}

struct Reading {
    let provider: Provider
    let status: String
    let detail: String?
    let window: String?
    let remaining: Double?
    let fetchedAt: Date
    let resetsAt: Date?
    var rank: Int {window == "5h" ? 0 : window == "7d" ? 1 : 2}
    var stale: Bool {status == "stale" || Date().timeIntervalSince(fetchedAt) >= 1800}
    var transientIssue: String? {
        switch detail {
        case "quota_timeout": return "超时"
        case "acp_protocol_error": return "命令异常"
        default: return nil
        }
    }
    var amount: Double? {
        guard let remaining, (0...100).contains(remaining),
              resetsAt.map({$0 > Date()}) ?? true else {return nil}
        return remaining
    }
}

struct QuotaRow {
    let name: String
    let reading: Reading?
    var label: String {
        guard let amount = reading?.amount else {return "—"}
        if amount > 0 && amount < 0.05 {return "<0.1%"}
        return amount.formatted(.number.precision(.fractionLength(0...1))) + "%"
    }
    var reset: String {
        guard let date = reading?.resetsAt else {return reading?.amount == nil ? "暂无读数" : "重置时间未知"}
        return date > Date() ? "重置 " + stamp(date) : "等待新一轮数据"
    }
}

func stamp(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier:"zh_CN")
    formatter.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "M月d日 HH:mm"
    return formatter.string(from:date)
}
