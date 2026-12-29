import Foundation

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

enum Beijing {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return c
    }()
    static let hours = [10, 12, 14, 16, 18, 20]
    static func format(_ date: Date, _ format: String = "HH:mm") -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = format
        return f.string(from: date)
    }
    static func time(_ hour: Int, on date: Date) -> Date {
        calendar.date(byAdding: .hour, value: hour, to: calendar.startOfDay(for: date))!
    }
    static func slot(_ now: Date) -> Date? {
        guard now >= time(10,on:now), now < time(20,on:now).addingTimeInterval(60) else { return nil }
        return hours.map { time($0,on:now) }.last { $0 <= now }
    }
    static func next(_ now: Date) -> Date {
        hours.map { time($0,on:now) }.first { $0 > now } ?? time(34,on:now)
    }
    static func roundEnd(_ now: Date) -> Date? {
        let hour = calendar.component(.hour,from:now)
        return hour < 8 ? nil : time((hour / 4 + 1) * 4, on: now)
    }
}

struct Product: Codable, Equatable {
    let name: String
    let price: String
    let limit: String
    var displayPrice: String {
        price.replacingOccurrences(of:"万 ",with:" 万")
    }
    var displayLimit: String {
        let count = limit.replacingOccurrences(of:"限购",with:"").trimmingCharacters(in:.whitespaces)
        return Int(count) == nil ? limit : "限购 \(count) 个"
    }
    var isEgg: Bool {
        ["炫彩蛋","炫彩精灵蛋"].contains(name.filter { !$0.isWhitespace })
    }
}

struct Stock: Codable, Equatable {
    let source: String
    let end: Date
    let products: [Product]
    let checked: Date
    var egg: Product? { products.first(where: \.isEgg) }
    var roundID: String { Beijing.format(end,"yyyy-MM-dd-HH") }
    var until: String { Beijing.format(end) == "00:00" ? "24:00" : Beijing.format(end) }
    func current(_ now: Date) -> Bool {
        end == Beijing.roundEnd(now) && now < end && checked <= now && checked >= end.addingTimeInterval(-14400)
    }
    func canNotify(at now: Date, last: String?, purchased: Bool) -> Bool {
        current(now) && egg != nil && Beijing.slot(now) != nil && last != roundID && !purchased
    }
}

extension XMLNode {
    func text(_ xpath: String) throws -> String {
        guard let s = try nodes(forXPath:xpath).first?.stringValue?.trimmingCharacters(in:.whitespacesAndNewlines),
              !s.isEmpty, s.count <= 100 else { throw Problem("货架字段缺失或格式已更改") }
        return s
    }
}

enum Merchant {
    static let primary = "https://www.onebiji.com/hykb_tools/comm/lkwgmerchant/preview.php?id=1&immgj=0"
    static let secondary = "https://rocomwiki.com/merchant"

    static func parse(_ data: Data, url: String, now: Date) throws -> Stock {
        guard data.count < 2_000_000, let expected = Beijing.roundEnd(now) else {
            throw Problem("商人休市或页面长度异常")
        }
        guard let html = String(data:data, encoding:.utf8) else { throw Problem("来源页面不是 UTF-8") }
        // Foundation 使用旧版 HTML 编码检测，需要显式声明 UTF-8。
        let header = "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=UTF-8\">"
        let document = try XMLDocument(data: Data((header + html).utf8), options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever])
        let products: [Product]
        let source: String
        if url == primary {
            source = "好游快爆"
            let rows = try document.nodes(forXPath: "//ul[contains(concat(' ',normalize-space(@class),' '),' shop-list ')]/li[@data-time]")
            // 页面会保留已下架的商品，只有结束时间与本轮相符的行才参与提醒。
            products = try rows.compactMap { row -> Product? in
                let end = try row.text("./@data-time")
                guard let epoch = Double(end), epoch.isFinite else {throw Problem("商品下架时间无效")}
                guard Date(timeIntervalSince1970:epoch) == expected else {return nil}
                let name = try row.text(".//em[@class='shop_name']")
                let amount = try row.text(".//em[@class='shop_price']").replacingOccurrences(of:"价格：",with:"")
                    .replacingOccurrences(of:"w",with:"万").replacingOccurrences(of:"W",with:"万")
                let currency = try row.text("./@data-currency")
                let limit = try row.text(".//div[@class='gitem']/em")
                return Product(name:name, price:amount + " " + currency, limit:limit)
            }
        } else if url == secondary {
            source = "洛克王国世界 Wiki"
            let endText = try document.text("//p[@class='hero-countdown']/@data-end")
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let end = formatter.date(from:endText) ?? ISO8601DateFormatter().date(from:endText)
            guard end == expected else { throw Problem("Wiki 尚未更新本轮货架") }
            let rows = try document.nodes(forXPath:"//ul[@class='merchant-products']/li")
            products = try rows.map { row in
                let name = try row.text(".//h3")
                let value = try row.text(".//div[@class='product-meta']/p/strong")
                let limit = try row.text(".//div[@class='product-meta']/span")
                let price: String
                if let number = Int(value), number >= 10000, number % 10000 == 0 {
                    price = "\(number / 10000)万"
                } else { price = value }
                return Product(name:name,price:price + " 洛克贝",limit:limit)
            }
        } else { throw Problem("不支持的数据来源") }
        guard !products.isEmpty, products.allSatisfy({ $0.limit.contains("限购") }) else {
            throw Problem("\(source) 暂未给出可核对的本轮商品")
        }
        return Stock(source:source, end:expected, products:products, checked:now)
    }

    static func fetch(_ url: String) async throws -> Stock {
        let address = URL(string:url)!
        var request = URLRequest(url:address,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12)
        request.setValue("AtollRocoEgg/1.0 (+https://github.com/ZhengtongDu/atoll-roco-egg)", forHTTPHeaderField:"User-Agent")
        let (data,response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", http.url?.host == address.host else { throw Problem("来源未正常返回货架") }
        return try parse(data,url:url,now:Date())
    }
}
