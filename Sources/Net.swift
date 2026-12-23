import Foundation
import CommonCrypto

func asInt(_ v: Any?) -> Int {
    if let i = v as? Int { return i }
    if let n = v as? NSNumber { return n.intValue }
    if let d = v as? Double { return Int(d) }
    if let s = v as? String { return Int(s) ?? 0 }
    return 0
}

func asStr(_ v: Any?) -> String {
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
}

func md5hex(_ s: String) -> String {
    let d = Data(s.utf8)
    var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
    d.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
        _ = CC_MD5(p.baseAddress, CC_LONG(d.count), &digest)
    }
    return digest.map { String(format: "%02x", $0) }.joined()
}

func urlEnc(_ s: String) -> String {
    var cs = CharacterSet.alphanumerics
    cs.insert(charactersIn: "-._~")
    return s.addingPercentEncoding(withAllowedCharacters: cs) ?? ""
}

// MARK: - 商品

struct MallItem {
    var name = ""
    var pic = ""
    var desc = ""
    var mark = ""
    var status = ""
    var startTime = ""
    var actCode = ""
    var exchangeId = ""
    var exchangeActId = ""
    var exchangeCollectionId = ""
    var cost = 0
    var origin = 0
    var gap = 0

    var affordable: Bool { gap <= 0 }

    var buyableNow: Bool {
        return ["AVAILABLE", "EXCHANGE_ABLE", "CAN_EXCHANGE", "ONLINE", ""].contains(status)
    }

    var statusText: String {
        switch status {
        case "AVAILABLE": return "可兑换"
        case "EXCHANGE_NOT_STARTED": return "未开始"
        case "INVENTORY_NOT_ENOUGH": return "库存不足"
        case "SOLD_OUT": return "已抢完"
        case "OVER_LIMIT": return "本月已兑"
        case "PROPERTY_NOT_ENOUGH": return "星不够"
        case "OFF_SHELF": return "已下架"
        default: return status.isEmpty ? "可兑换" : status
        }
    }

    var timeText: String {
        var s = ""
        if startTime.count >= 16 {
            let a = startTime.index(startTime.startIndex, offsetBy: 5)
            let b = startTime.index(startTime.startIndex, offsetBy: 16)
            s = "开售 " + String(startTime[a..<b]).replacingOccurrences(of: "-", with: "/")
        }
        if !desc.isEmpty { s += (s.isEmpty ? "" : " · ") + desc }
        return s
    }

    var saleAt: Date? {
        guard let d = MallItem.parseTime(startTime) else { return nil }
        var t = d
        var guardCount = 0
        while t <= Date() && guardCount < 60 {
            t = t.addingTimeInterval(86400)
            guardCount += 1
        }
        return t
    }

    static func parseTime(_ raw: String) -> Date? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        s = s.replacingOccurrences(of: "T", with: " ")
        if s.count > 19 { s = String(s.prefix(19)) }
        if s.isEmpty { return nil }
        let full = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy/MM/dd HH:mm:ss", "yyyy/MM/dd HH:mm"]
        for f in full {
            let df = DateFormatter()
            df.locale = Locale(identifier: "zh_CN")
            df.dateFormat = f
            if let d = df.date(from: s) { return d }
        }
        let part = ["MM-dd HH:mm:ss", "MM-dd HH:mm", "MM/dd HH:mm:ss", "MM/dd HH:mm"]
        for f in part {
            let df = DateFormatter()
            df.locale = Locale(identifier: "zh_CN")
            df.dateFormat = f
            if let d = df.date(from: s) {
                let cal = Calendar.current
                var c = cal.dateComponents([.month, .day, .hour, .minute, .second], from: d)
                c.year = cal.component(.year, from: Date())
                return cal.date(from: c)
            }
        }
        return nil
    }

    static func from(_ d: [String: Any]) -> MallItem {
        var m = MallItem()
        if let mi = d["materialInfo"] as? [String: Any] {
            m.name = asStr(mi["title"])
            m.pic = asStr(mi["pic"])
            m.desc = asStr(mi["description"])
        }
        if m.name.isEmpty, let bx = d["bizExtInfo"] as? [String: Any] {
            let s = asStr(bx["exchangeIntroduction"])
            m.name = s.count > 14 ? String(s.prefix(14)) : s
        }
        if m.name.isEmpty {
            let id = asStr(d["exchangeId"])
            m.name = "商品" + (id.count > 4 ? String(id.suffix(4)) : id)
        }
        if let ex = d["exchangeInfo"] as? [String: Any] {
            m.cost = asInt(ex["consumeAmount"])
            m.origin = asInt(ex["originConsumeAmount"])
            m.gap = asInt(ex["gapAmount"])
            m.status = asStr(ex["exchangeStatus"])
            m.startTime = asStr(ex["exchangeStartTime"])
        }
        m.mark = asStr(d["cornerMark"])
        m.actCode = asStr(d["actCode"])
        m.exchangeId = asStr(d["exchangeId"])
        m.exchangeActId = asStr(d["exchangeActId"])
        m.exchangeCollectionId = asStr(d["exchangeCollectionId"])
        return m
    }
}

// MARK: - 接口

final class Api {
    static let GW = "https://waimai-guide.ele.me/h5/"
    static let APP_KEY = "12574478"
    static let APP_VER = "12.8.8"
    static let APPID = "wxece3a9a4c82f58c9"
    static let BIZ_SCENE = "interact_center"
    static let PAGE_VERSION = "1.4.2"
    static let MALL_LIST = "mtop.alsc.interact.playapp.reward.right.mallrecall"
    static let MALL_EXCHANGE = "mtop.alsc.interact.playapp.reward.right.exchange"
    static let QUERYTASK = "mtop.ele.biz.growth.task.core.querytask"
    static let MALL_ASAC = "alsc5KvbdX5mHl3sdv4guV"

    var cookie: String
    var uid: String
    var lat: Double = 31.2304
    var lng: Double = 121.4737

    private let ua: String
    private let session: URLSession
    private let lock = NSLock()

    init(cookie raw: String) {
        let c = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        self.cookie = c
        var u = Api.cookieValue(c, "UTUSER")
        if u.isEmpty { u = Api.cookieValue(c, "unb") }
        self.uid = u
        self.ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.47(0x18002f2f) NetType/WIFI Language/zh_CN miniProgram/" + Api.APPID
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpCookieStorage = nil
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 25
        self.session = URLSession(configuration: cfg)
    }

    static func cookieValue(_ cookie: String, _ key: String) -> String {
        for part in cookie.components(separatedBy: ";") {
            let t = part.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix(key + "=") {
                let v = String(t.dropFirst(key.count + 1))
                return v.removingPercentEncoding ?? v
            }
        }
        return ""
    }

    func token() -> String {
        if let r = cookie.range(of: "_m_h5_tk=") {
            let rest = cookie[r.upperBound...]
            let first = rest.split(separator: ";").first.map(String.init) ?? ""
            if let u = first.firstIndex(of: "_") { return String(first[first.startIndex..<u]) }
            return first
        }
        return ""
    }

    func setCookie(_ name: String, _ value: String) {
        lock.lock()
        defer { lock.unlock() }
        var parts = cookie.components(separatedBy: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix(name + "=") }
        parts.append(name + "=" + value)
        cookie = parts.joined(separator: "; ")
    }

    func ensureToken() {
        if !token().isEmpty { return }
        _ = call(Api.QUERYTASK, ["bizScene": Api.BIZ_SCENE], retry: 3)
    }

    func call(_ api: String, _ data: [String: Any], retry: Int) -> [String: Any] {
        let payload = Api.jsonString(data)
        var last: [String: Any] = ["ret": ["NO_RESULT"]]
        for _ in 0..<max(1, retry) {
            let t = String(Int(Date().timeIntervalSince1970 * 1000))
            let sign = md5hex(token() + "&" + t + "&" + Api.APP_KEY + "&" + payload)
            let q = "jsv=2.7.5&appKey=" + Api.APP_KEY + "&t=" + t + "&sign=" + sign
                + "&api=" + urlEnc(api) + "&v=1.0&type=originaljson&dataType=json"
                + "&data=" + urlEnc(payload)
                + "&platform=android&product=eleme&prodVersion=" + Api.APP_VER
                + "&ttid=android@eleme_android_" + Api.APP_VER
            guard let url = URL(string: Api.GW + api + "/1.0/5.0/?" + q) else { return last }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.httpBody = Data()
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
            req.setValue("https://servicewechat.com/" + Api.APPID + "/831/page-frame.html", forHTTPHeaderField: "Referer")
            req.setValue("https://servicewechat.com", forHTTPHeaderField: "Origin")
            req.setValue("application/json,text/plain,*/*", forHTTPHeaderField: "Accept")
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
            req.setValue("wx", forHTTPHeaderField: "x-tap")
            if !uid.isEmpty { req.setValue(uid, forHTTPHeaderField: "x-uid") }
            let eleUa = "RenderWay/miniProgram MiniAppId/" + Api.APPID + " MiniAppVersion/" + Api.APP_VER
                + (uid.isEmpty ? "" : " DeviceId/" + uid)
                + " AppName/Wechat iPhone/iPhone14,3/iOS 17.0 Wechat/8.0.47 channel/wechat_app subChannel/wechat_app.default"
                + " Longitude/" + String(format: "%.4f", lng) + " Latitude/" + String(format: "%.4f", lat)
            req.setValue(eleUa, forHTTPHeaderField: "x-ele-ua")
            lock.lock()
            let ck = cookie
            lock.unlock()
            req.setValue(ck, forHTTPHeaderField: "Cookie")

            let body = send(req, url: url)
            last = Api.parse(body)
            let r = Api.ret(last)
            if r.contains("TOKEN_EMPTY") || r.contains("TOKEN_EXOIRED") || r.contains("TOKEN_EXPIRED") {
                Thread.sleep(forTimeInterval: 0.4)
                continue
            }
            return last
        }
        return last
    }

    private func send(_ req: URLRequest, url: URL) -> String {
        var body = ""
        var heads: [String: String] = [:]
        let sem = DispatchSemaphore(value: 0)
        let task = session.dataTask(with: req) { data, resp, _ in
            if let d = data { body = String(data: d, encoding: .utf8) ?? "" }
            if let h = (resp as? HTTPURLResponse)?.allHeaderFields {
                for (k, v) in h {
                    if let ks = k as? String { heads[ks] = "\(v)" }
                }
            }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 30)
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: heads, for: url)
        for c in cookies where c.name == "_m_h5_tk" || c.name == "_m_h5_tk_enc" {
            setCookie(c.name, c.value)
        }
        return body
    }

    static func jsonString(_ d: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: d, options: []),
              let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    static func parse(_ s: String) -> [String: Any] {
        guard let d = s.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }

    static func ret(_ o: [String: Any]) -> String {
        if let arr = o["ret"] as? [Any], let first = arr.first as? String { return first }
        return ""
    }
}

// MARK: - 并发抢兑

final class Grabber {
    private let api: Api
    private let item: MallItem
    private let threads: Int
    private let startAt: Date
    private let deadline: Date
    private let lock = NSLock()
    private var _stopped = false
    private var _success = false

    var onLog: ((String) -> Void)?
    var onFinish: ((Bool, String) -> Void)?

    init(api: Api, item: MallItem, threads: Int, startAt: Date, deadline: Date) {
        self.api = api
        self.item = item
        self.threads = max(1, min(20, threads))
        self.startAt = startAt
        self.deadline = deadline
    }

    var stopped: Bool {
        lock.lock(); defer { lock.unlock() }
        return _stopped
    }

    var success: Bool {
        lock.lock(); defer { lock.unlock() }
        return _success
    }

    func stop(_ why: String = "") {
        lock.lock(); _stopped = true; lock.unlock()
    }

    func start() {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "MM-dd HH:mm:ss.SSS"
        onLog?("目标：\(item.name)（\(item.cost) 星）")
        onLog?("开始时间：\(df.string(from: startAt))｜并发：\(threads)｜最长重试：\(Int(max(0, deadline.timeIntervalSince(startAt)))) 秒")
        for i in 0..<threads {
            let t = Thread { [weak self] in self?.worker(i + 1) }
            t.stackSize = 1 << 20
            t.start()
        }
    }

    private func worker(_ idx: Int) {
        while true {
            let wait = startAt.timeIntervalSinceNow
            if wait <= 0 { break }
            if stopped { return }
            Thread.sleep(forTimeInterval: min(wait, 0.2))
        }
        while !stopped && Date() < deadline {
            let d: [String: Any] = [
                "actId": item.exchangeActId,
                "exchangeCollectionId": item.exchangeCollectionId,
                "exchangeId": item.exchangeId,
                "actCode": item.actCode,
                "bizScene": Api.BIZ_SCENE,
                "propertyBizType": "STAR",
                "source": Api.BIZ_SCENE,
                "version": Api.PAGE_VERSION,
                "latitude": api.lat,
                "longitude": api.lng,
                "asac": Api.MALL_ASAC
            ]
            let r = api.call(Api.MALL_EXCHANGE, d, retry: 1)
            let ret = Api.ret(r)
            if ret.hasPrefix("SUCCESS") {
                var already = false
                lock.lock()
                if _success { already = true } else { _success = true; _stopped = true }
                lock.unlock()
                if !already {
                    onLog?("✅ 线程\(idx) 抢到！\(ret)")
                    onFinish?(true, "兑换成功：\(item.name)")
                }
                return
            }
            if ret.contains("OVER_LIMIT") || ret.contains("超过领取次数") || ret.contains("USERID_MONTH") {
                lock.lock(); _stopped = true; lock.unlock()
                onLog?("⛔ 线程\(idx) 已达兑换上限，停止")
                onFinish?(false, "该商品本期已达兑换上限")
                return
            }
            if !ret.contains("TOKEN") { onLog?("· 线程\(idx) \(short(ret))") }
            Thread.sleep(forTimeInterval: 0.12 + Double.random(in: 0...0.12))
        }
        if !success && !stopped { onLog?("⌛ 时间到，线程\(idx) 退出") }
    }

    private func short(_ r: String) -> String {
        if let rng = r.range(of: "::") {
            let s = String(r[rng.upperBound...])
            return s.count > 40 ? String(s.prefix(40)) : s
        }
        return r.count > 40 ? String(r.prefix(40)) : r
    }
}
