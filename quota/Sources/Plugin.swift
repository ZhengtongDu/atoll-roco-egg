import AppKit

@MainActor
final class QuotaPlugin: NSObject, NSApplicationDelegate {
    private let strip: Strip
    private let detail: Detail
    private let side: Floating
    private let pop: Floating
    private var anchor: Anchor?
    private var measuring: Anchor?
    private var monitor: Any?
    private var timer: Timer?
    private var updateTimer: Timer?
    private let period: TimeInterval = 30 * 60
    private var candidate: NSScreen?
    private var probeUntil = Date.distantPast
    private var screens: [NSScreen] = []
    private var nextLayoutCheck = Date.distantPast
    private var lastCheck = Date.distantPast
    private var lastFetch = Date.distantPast
    private var retryAt: Date?
    private let retryDelays: [TimeInterval] = [75, 300]
    private var retryIndex = 0
    private var authorizing = false
    private var hostRetries = 0
    private var allowed = false
    private var state = Snapshot()
    private var previousMinute = 0
    private var active = true

    init(_ images: Images) {
        strip = Strip(images)
        detail = Detail(images)
        side = Floating(strip)
        pop = Floating(detail)
        super.init()
        pop.hasShadow = true
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(self,selector:#selector(hostChanged),name:name,object:nil)
        }
        for name in [NSWorkspace.screensDidSleepNotification,NSWorkspace.willSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self,selector:#selector(pause),name:name,object:nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification,NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self,selector:#selector(resume),name:name,object:nil)
        }
        center.addObserver(self,selector:#selector(reset),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(reset),
            name:NSApplication.didChangeScreenParametersNotification,object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(pause),
            name:NSNotification.Name("com.apple.screenIsLocked"),object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(resume),
            name:NSNotification.Name("com.apple.screenIsUnlocked"),object:nil)
        attach()
    }
    @objc private func pause() {
        active = false
        detach()
    }
    @objc private func resume() {
        active = true
        attach()
    }
    @objc private func reset() {
        hide()
        screens = NSScreen.screens
        if active && monitor != nil {movement()}
    }
    @objc private func hostChanged(_ notification:Notification) {
        guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              application.bundleIdentifier == Atoll.host else {return}
        detach()
        if notification.name == NSWorkspace.didLaunchApplicationNotification {attach()}
    }
    private func detach() {
        hide()
        updateTimer?.invalidate()
        updateTimer = nil
        if let monitor {NSEvent.removeMonitor(monitor)}
        monitor = nil
        lastCheck = .distantPast
        allowed = false
        hostRetries = 0
    }
    private func attach() {
        guard active, monitor == nil, Atoll.running != nil else {return}
        screens = NSScreen.screens
        monitor = NSEvent.addGlobalMonitorForEvents(matching:[.mouseMoved,.leftMouseUp,.leftMouseDragged]) {
            [weak self] _ in self?.movement()
        }
        if monitor == nil {NSLog("无法监听鼠标移动")}
        check()
        movement()
    }
    private func check() {
        guard !authorizing, let pid = Atoll.running?.processIdentifier,
              Date().timeIntervalSince(lastCheck) >= (allowed ? 30 : 4) else {return}
        authorizing = true
        lastCheck = Date()
        Task {
            defer {authorizing = false}
            do {
                let result = try await Atoll.authorize()
                guard active, Atoll.running?.processIdentifier == pid else {return}
                if allowed != result {NSLog("Atoll 扩展授权 %@",result ? "已开启" : "已关闭")}
                allowed = result
                hostRetries = 0
                if allowed {
                    scheduleFetch()
                    if candidate == nil {movement()}
                } else {hide();scheduleFetch(after:period)}
            } catch {
                allowed = false
                hide()
                NSLog("连接 Atoll 失败 %@",error.localizedDescription)
                hostRetries += 1
                if active, Atoll.running != nil {
                    scheduleFetch(after:hostRetries < 4 ? 15 : period)
                }
            }
        }
    }
    private func scheduleFetch(after interval: TimeInterval? = nil) {
        guard active, monitor != nil, !state.updating else {return}
        updateTimer?.invalidate()
        let regular = lastFetch.addingTimeInterval(period)
        let nextFetch = min(regular, retryAt ?? regular)
        let seconds = interval ?? max(0,nextFetch.timeIntervalSinceNow)
        if seconds <= 0, allowed {fetch();return}
        let next = Timer(timeInterval:max(1,seconds),target:self,selector:#selector(due),userInfo:nil,repeats:false)
        next.tolerance = min(10,seconds/10)
        RunLoop.main.add(next,forMode:.common)
        updateTimer = next
    }
    @objc private func due() {
        updateTimer = nil
        guard active, Atoll.running != nil else {return}
        lastCheck = .distantPast
        check()
    }
    // 每轮最多补查两次。保留原定的半小时时间点，唤醒时合并已到期的查询。
    private func fetch() {
        guard active, allowed, !state.updating else {return}
        let now = Date()
        let retry = retryAt != nil && now < lastFetch.addingTimeInterval(period)
        retryAt = nil
        if !retry {
            lastFetch = now
            retryIndex = 0
        }
        state.updating = true
        redraw()
        Task {
            state.rows = await QuotaSource.fetch(previous:state.rows,retry:retry)
            if let issue = state.agyIssue, retryIndex < retryDelays.count {
                let delay = retryDelays[retryIndex]
                retryAt = Date().addingTimeInterval(delay)
                retryIndex += 1
                NSLog("Antigravity 查询%@，%d 秒后补查",issue,Int(delay))
            }
            state.updating = false
            do {try state.writeStatus()} catch {NSLog("无法写入状态 %@",error.localizedDescription)}
            if retry, state.agyIssue == nil {NSLog("Antigravity 补查结果 %@",state.note(.agy).0)}
            redraw()
            if allowed {scheduleFetch()} else {scheduleFetch(after:period)}
        }
    }
    private func redraw() {
        strip.state = state
        detail.state = state
        if let focus = detail.focus {showDetail(focus)}
    }
    private func showDetail(_ focus: Provider) {
        guard let anchor else {return}
        strip.focus = focus
        detail.focus = focus
        let screen = anchor.screen.frame, frame = anchor.frame
        let size = detail.desiredSize(focus)
        let x = frame.maxX+13+size.width < screen.maxX-6 ? frame.maxX+13 : frame.minX-13-size.width
        let y = max(screen.minY+6,frame.maxY-CGFloat(focus.rawValue)*35-size.height)
        pop.setFrame(NSRect(origin:NSPoint(x:x,y:y),size:size),display:true)
        if !pop.isVisible {pop.orderFrontRegardless()}
    }
    private func hover(_ point: NSPoint) {
        guard let anchor else {return}
        let box = anchor.frame
        let focus = box.contains(point) ? Provider(rawValue:Int((box.maxY-point.y)/35)) : nil
        if focus == strip.focus {return}
        if let focus {showDetail(focus)}
        else {pop.orderOut(nil); strip.focus = nil; detail.focus = nil}
    }
    private func hide() {
        timer?.invalidate()
        timer = nil
        candidate = nil
        measuring = nil
        anchor = nil
        if side.isVisible {side.orderOut(nil)}
        if pop.isVisible {pop.orderOut(nil)}
        strip.focus = nil
        detail.focus = nil
    }
    private func movement() {
        guard active else {return}
        let p = NSEvent.mouseLocation
        if anchor != nil {hover(p); return}
        if let screen = candidate, screen.frame.contains(p) {return}
        guard let screen = screens.first(where:{
            p.y > $0.frame.maxY-52 && p.y <= $0.frame.maxY+1 && abs(p.x-$0.frame.midX)<480
        }) else {return}
        if candidate === screen {return}
        observe(screen)
    }
    private func observe(_ screen: NSScreen) {
        candidate = screen
        measuring = nil
        probeUntil = Date().addingTimeInterval(2.4)
        check()
        schedule(0.06)
    }
    private func schedule(_ delay: TimeInterval) {
        timer?.invalidate()
        let new = Timer(timeInterval:delay,target:self,selector:#selector(tick),userInfo:nil,repeats:false)
        new.tolerance = delay/6
        RunLoop.main.add(new,forMode:.common)
        timer = new
    }
    private func present(_ found: Anchor) {
        measuring = nil
        anchor = found
        strip.hasSideTab = found.hasSideTab
        side.ignoresMouseEvents = !found.hasSideTab
        nextLayoutCheck = Date().addingTimeInterval(0.12)
        previousMinute = Int(Date().timeIntervalSince1970/60)
        side.setFrame(found.frame,display:true)
        redraw()
        if !side.isVisible {side.orderFrontRegardless()}
        hover(NSEvent.mouseLocation)
    }
    // 鼠标接近刘海时短暂检查，收起后结束计时。悬停只读内存中的额度。
    @objc private func tick() {
        timer = nil
        guard active, let screen = candidate else {hide();return}
        let point = NSEvent.mouseLocation
        if let anchor {
            guard anchor.open else {
                hide()
                // 快速重开、切换标签页时窗口可能短暂不可见，鼠标静止时也需重新定位。
                if screen.frame.maxY-point.y < 180 && abs(point.x-screen.frame.midX) < 480 {
                    observe(screen)
                }
                return
            }
            if Date() >= nextLayoutCheck {
                nextLayoutCheck = Date().addingTimeInterval(0.25)
                if !anchor.fits {
                    // 内容宽度变化时直接移动图标，避免关闭再打开产生闪烁。
                    if let pid = Atoll.running?.processIdentifier,
                       let updated = Anchor.locate(on:screen,pid:pid) {
                        present(updated)
                    } else {
                        nextLayoutCheck = Date()
                    }
                }
            }
            let minute = Int(Date().timeIntervalSince1970/60)
            if minute != previousMinute {
                previousMinute = minute
                check()
                redraw()
            }
            hover(point)
            schedule(0.12)
            return
        }
        guard allowed, let pid = Atoll.running?.processIdentifier,
              let found = Anchor.locate(on:screen,pid:pid) else {
            measuring = nil
            if Date() < probeUntil {
                schedule(0.09)
            } else if allowed && point.y >= screen.frame.maxY-52 && point.y <= screen.frame.maxY+1 &&
                          abs(point.x-screen.frame.midX)<210 {
                // 刘海仍在展开或系统繁忙时，保留低频检查，鼠标移出后停止。
                schedule(0.55)
            } else {hide()}
            return
        }
        // 连续两次测到同一位置才显示，避免把动画中途的宽度当成最终宽度。
        guard let previous = measuring, previous.matches(found) else {
            measuring = found
            schedule(0.055)
            return
        }
        present(found)
        schedule(0.12)
    }
}

@main
struct Entry {
    @MainActor static func main() {
        signal(SIGPIPE, SIG_IGN)
        let args = CommandLine.arguments
        if args.count > 1 {
            guard args.count == 2 && ["--enable","--check","--query"].contains(args[1]) else {exit(2)}
            Task {
                do {
                    if args[1] == "--query" {
                        let _ = try Images()
                        let readings = await QuotaSource.fetch()
                        for p in Provider.allCases {
                            print(p.title, Snapshot(rows:readings).note(p).0)
                            for row in p.rows(readings,details:true) {
                                print("  ",row.name,row.label,row.reset)
                            }
                        }
                        if !readings.contains(where: {$0.amount != nil && !$0.stale}) {exit(4)}
                    } else {
                        let authorized = try await Atoll.authorize(install:args[1] == "--enable")
                        print("Atoll 授权",authorized)
                        guard authorized else {exit(3)}
                    }
                    exit(0)
                } catch {print(error.localizedDescription);exit(1)}
            }
            RunLoop.main.run()
            return
        }
        do {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let owner = try QuotaPlugin(Images())
            app.delegate = owner
            withExtendedLifetime(owner) {app.run()}
        } catch {NSLog("无法启动额度插件 %@",error.localizedDescription);exit(1)}
    }
}
