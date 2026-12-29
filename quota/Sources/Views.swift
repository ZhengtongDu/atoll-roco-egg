import AppKit

struct Snapshot {
    var rows: [Reading] = []
    var updating = false
    var agyIssue: String? {
        Provider.agy.select(rows).compactMap(\.transientIssue).first
    }
    // 便于安装器核对已启动的进程。只写来源、状态和时间，保留额度数值在内存中。
    func writeStatus() throws {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/AtollQuota/status.json")
        let ready = Provider.allCases.filter { p in
            p.select(rows).contains {$0.amount != nil && !$0.stale}
        }
        let summary = Provider.allCases.map { $0.title + " · " + note($0).0 }.joined(separator:"\n")
        let info: [String:Any] = ["pid":getpid(),
                                 "ready":ready.count,"summary":summary]
        try JSONSerialization.data(withJSONObject:info).write(to:url,options:.atomic)
    }
    func note(_ provider: Provider) -> (String, Bool) {
        let current = provider.select(rows)
        if current.isEmpty {return (updating ? "正在获取额度" : "没有此来源",!updating)}
        if current.contains(where: {$0.detail == "cli_missing"}) {return ("未安装命令行工具",true)}
        if current.contains(where: {$0.detail == "no_window"}) {return ("未返回订阅额度",true)}
        if current.contains(where: {$0.detail == "cli_login"}) {return ("请登录命令行工具",true)}
        if current.contains(where: {$0.detail == "cli_failed"}) {return ("命令执行失败",true)}
        if current.contains(where: {$0.status == "unconfigured"}) {return ("需要登录或配置",true)}
        if provider == .agy, let issue = agyIssue {
            if let previous = current.filter({$0.amount != nil}).map(\.fetchedAt).min() {
                return (issue + " · 上次 " + stamp(previous),true)
            }
            return (issue == "超时" ? "查询超时" : issue,true)
        }
        if current.contains(where: {$0.detail == "acp_invalid_quota_response"}) {return ("额度格式异常",true)}
        if current.contains(where: {$0.status == "error"}) {return ("获取失败",true)}
        if current.contains(where: {$0.resetsAt.map({ $0 <= Date() }) == true}) {
            return ("等待新一轮数据",true)
        }
        let time = current.map(\.fetchedAt).min().map(stamp) ?? ""
        if current.contains(where:\.stale) {return ("上次 " + time,true)}
        return (updating ? "更新中" : "更新 " + time,false)
    }
}

@MainActor
final class Images {
    let icons: [NSImage]
    init() throws {
        icons = try Provider.allCases.map { provider in
            guard let file = Bundle.main.url(forResource:provider.icon,withExtension:"pdf"),
                  let image = NSImage(contentsOf:file), image.isValid else {
                throw Issue("找不到图标 " + provider.title)
            }
            return image
        }
    }
}

@MainActor
final class Floating: NSPanel {
    init(_ contents: NSView) {
        super.init(contentRect:contents.bounds,styleMask:[.borderless,.nonactivatingPanel],
                   backing:.buffered,defer:true)
        isOpaque = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        hasShadow = false
        backgroundColor = .clear
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue + 4)
        contentView = contents
        animationBehavior = .none
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool {false}
    override var canBecomeMain: Bool {false}
}

@MainActor
class Canvas: NSView {
    override var isFlipped: Bool {true}
    let images: Images
    var state = Snapshot() {didSet {needsDisplay = true}}
    var focus: Provider? {didSet {needsDisplay = true}}
    init(_ images: Images, width: CGFloat, height: CGFloat) {
        self.images = images
        super.init(frame:NSRect(x:0,y:0,width:width,height:height))
    }
    @available(*,unavailable)
    required init?(coder: NSCoder) {fatalError()}
    func icon(_ provider: Provider, x:CGFloat, y:CGFloat, size:CGFloat) {
        images.icons[provider.rawValue].draw(in:NSRect(x:x,y:y,width:size,height:size),
            from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high.rawValue])
    }
    func rounded(_ rect:NSRect, _ color:NSColor, _ radius:CGFloat) {
        color.setFill()
        NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius).fill()
    }
    func tint(_ row: QuotaRow) -> NSColor {
        guard let r = row.reading, r.amount != nil, !r.stale
        else {return NSColor(white:0.58,alpha:1)}
        return NSColor(white:r.window == "5h" ? 0.99 : 0.70,alpha:1)
    }
    func gauge(_ row:QuotaRow, x:CGFloat, y:CGFloat, width:CGFloat, height:CGFloat) {
        let track = NSRect(x:x,y:y,width:width,height:height)
        rounded(track, NSColor(white:0.28,alpha:1),height/2)
        guard let amount = row.reading?.amount else {
            rounded(NSRect(x:x+width/2-2,y:y,width:4,height:height),.lightGray,height/2)
            return
        }
        if amount == 0 {
            rounded(NSRect(x:x,y:y,width:height,height:height),tint(row),height/2)
        } else {
            rounded(NSRect(x:x,y:y,width:max(height,width*amount/100),height:height),tint(row),height/2)
        }
    }
}

@MainActor
final class Strip: Canvas {
    init(_ images:Images) {super.init(images,width:22,height:69)}
    var hasSideTab = false {didSet {needsDisplay = true}}
    override func draw(_ dirtyRect: NSRect) {
        if hasSideTab {
            let bg = NSBezierPath(roundedRect:bounds,xRadius:10,yRadius:10)
            bg.appendRect(NSRect(x:0,y:0,width:6,height:bounds.height))
            NSColor.black.setFill()
            bg.fill()
        }
        for p in Provider.allCases {
            let top = CGFloat(p.rawValue)*35
            if p == focus {
                rounded(NSRect(x:bounds.midX-11,y:top,width:22,height:32), NSColor(white:0.17,alpha:1),7)
            }
            icon(p,x:bounds.midX-7.5,y:top+3,size:15)
            let rows = p.rows(state.rows,details:false)
            for (i,row) in rows.prefix(2).enumerated() {
                gauge(row,x:bounds.midX-7.5,y:top+21+CGFloat(i)*4,width:15,height:rows.count == 1 ? 2.5 : 2)
            }
        }
    }
}

@MainActor
final class Detail: Canvas {
    init(_ images:Images) {super.init(images,width:262,height:130)}
    func desiredSize(_ provider:Provider) -> NSSize {
        NSSize(width:262,height:60+CGFloat(provider.rows(state.rows,details:true).count)*51)
    }
    private func text(_ value:String,x:CGFloat,y:CGFloat,w:CGFloat,size:CGFloat,
                      color:NSColor = .white, weight:NSFont.Weight = .regular, right:Bool = false) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = right ? .right : .left
        paragraph.lineBreakMode = .byTruncatingTail
        let font = NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight)
        (value as NSString).draw(in:NSRect(x:x,y:y,width:w,height:22),
            withAttributes:[.font:font,.foregroundColor:color,.paragraphStyle:paragraph])
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let p = focus else {return}
        let bg = bounds.insetBy(dx:0.5,dy:0.5)
        rounded(bg,NSColor(calibratedWhite:0.064,alpha:0.99),17)
        NSColor(white:1,alpha:0.19).setStroke()
        NSBezierPath(roundedRect:bg,xRadius:17,yRadius:17).stroke()
        icon(p,x:15,y:14,size:20)
        text(p.title,x:42,y:15,w:109,size:14,weight:.semibold)
        let note = state.note(p)
        let muted = NSColor(white:0.66,alpha:1)
        text(note.0,x:144,y:18,w:102,size:10.5,color:note.1 ? .white : muted,right:true)
        for (index,row) in p.rows(state.rows,details:true).enumerated() {
            let y = CGFloat(index)*51+46
            text(row.name + "  剩余",x:16,y:y,w:153,size:12.5,weight:.medium)
            text(row.label,x:164,y:y-3,w:82,size:16,color:row.reading?.amount == nil ? muted : .white,weight:.semibold,right:true)
            gauge(row,x:16,y:y+25,width:102,height:4)
            text(row.reset,x:119,y:y+19,w:127,size:10.5,color:muted,right:true)
        }
    }
}
