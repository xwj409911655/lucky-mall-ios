import UIKit

func color(_ v: Int) -> UIColor {
    return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255.0,
                   green: CGFloat((v >> 8) & 0xFF) / 255.0,
                   blue: CGFloat(v & 0xFF) / 255.0,
                   alpha: 1)
}

let clrBG = color(0x0E1116)
let clrCard = color(0x171D25)
let clrLine = color(0x232B36)
let clrTxt = color(0xEDF1F7)
let clrSub = color(0x93A0AE)
let clrGold = color(0xFFC94D)
let clrRed = color(0xFF6B6B)
let clrGreen = color(0xFF35D07F)
let clrBlue = color(0xFF58A6FF)

func styleButton(_ b: UIButton, _ title: String, _ bg: UIColor, _ fg: UIColor) {
    b.setTitle(title, for: .normal)
    b.setTitleColor(fg, for: .normal)
    b.titleLabel?.font = .boldSystemFont(ofSize: 14)
    b.backgroundColor = bg
    b.layer.cornerRadius = 12
}

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let win = UIWindow(frame: UIScreen.main.bounds)
        let nav = UINavigationController(rootViewController: MallViewController())
        nav.navigationBar.barTintColor = clrCard
        nav.navigationBar.isTranslucent = false
        nav.navigationBar.titleTextAttributes = [.foregroundColor: clrTxt]
        nav.navigationBar.tintColor = clrGold
        win.rootViewController = nav
        win.makeKeyAndVisible()
        window = win
        return true
    }
}

// MARK: - 图片加载

final class ImageLoader {
    static let shared = ImageLoader()
    private let cache = NSCache<NSString, UIImage>()
    private let queue = DispatchQueue(label: "lucky.img", qos: .utility, attributes: .concurrent)

    func load(_ urlStr: String, into iv: UIImageView, tag: Int) {
        guard let url = URL(string: urlStr), !urlStr.isEmpty else { return }
        if let img = cache.object(forKey: urlStr as NSString) {
            iv.image = img
            return
        }
        queue.async {
            guard let d = try? Data(contentsOf: url), let img = UIImage(data: d) else { return }
            self.cache.setObject(img, forKey: urlStr as NSString)
            DispatchQueue.main.async {
                if iv.tag == tag { iv.image = img }
            }
        }
    }
}

// MARK: - 列表页

final class MallViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let cookieView = UITextView()
    private let fetchBtn = UIButton(type: .system)
    private let againBtn = UIButton(type: .system)
    private let seg = UISegmentedControl(items: ["可兑换 0", "星不够 0"])
    private let table = UITableView(frame: .zero, style: .plain)
    private let statusLabel = UILabel()
    private let balance = UILabel()

    private var all: [MallItem] = []
    private var shown: [MallItem] = []
    private var tab = 0
    private var api: Api?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = clrBG
        title = "幸运星 · 兑换商城"

        balance.font = .boldSystemFont(ofSize: 13)
        balance.textColor = clrGold
        balance.text = "幸运星 —"
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: balance)

        cookieView.backgroundColor = clrCard
        cookieView.layer.cornerRadius = 10
        cookieView.layer.borderWidth = 1
        cookieView.layer.borderColor = clrLine.cgColor
        cookieView.textColor = clrTxt
        cookieView.font = .systemFont(ofSize: 12)
        cookieView.textContainerInset = UIEdgeInsets(top: 8, left: 6, bottom: 8, right: 6)
        cookieView.keyboardType = .asciiCapable
        cookieView.autocorrectionType = .no
        cookieView.autocapitalizationType = .none
        cookieView.text = UserDefaults.standard.string(forKey: "ck") ?? ""
        view.addSubview(cookieView)

        styleButton(fetchBtn, "获取商品列表", clrGold, color(0x20180A))
        fetchBtn.addTarget(self, action: #selector(onFetch), for: .touchUpInside)
        view.addSubview(fetchBtn)

        styleButton(againBtn, "再读一次", clrCard, clrTxt)
        againBtn.layer.borderWidth = 1
        againBtn.layer.borderColor = clrLine.cgColor
        againBtn.addTarget(self, action: #selector(onFetch), for: .touchUpInside)
        view.addSubview(againBtn)

        seg.selectedSegmentIndex = 0
        seg.selectedSegmentTintColor = clrGold
        seg.setTitleTextAttributes([.foregroundColor: color(0x20180A)], for: .selected)
        seg.setTitleTextAttributes([.foregroundColor: clrSub], for: .normal)
        seg.addTarget(self, action: #selector(onTab), for: .valueChanged)
        view.addSubview(seg)

        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.dataSource = self
        table.delegate = self
        table.register(MallCell.self, forCellReuseIdentifier: "cell")
        table.rowHeight = 90
        table.keyboardDismissMode = .onDrag
        view.addSubview(table)

        statusLabel.textColor = clrSub
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.numberOfLines = 2
        statusLabel.text = "填 Cookie → 获取商品列表。点卡片可设定时抢兑。"
        view.addSubview(statusLabel)

        let tap = UITapGestureRecognizer(target: self, action: #selector(onTapBlank))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width
        let pad: CGFloat = 14
        let top = view.safeAreaInsets.top + 8
        cookieView.frame = CGRect(x: pad, y: top, width: w - pad * 2, height: 66)
        var y = cookieView.frame.maxY + 8
        let fw = (w - pad * 2 - 8) * 0.68
        fetchBtn.frame = CGRect(x: pad, y: y, width: fw, height: 42)
        againBtn.frame = CGRect(x: pad + fw + 8, y: y, width: w - pad * 2 - fw - 8, height: 42)
        y += 50
        seg.frame = CGRect(x: pad, y: y, width: w - pad * 2, height: 32)
        y += 40
        let statusH: CGFloat = 32
        let bottom = view.safeAreaInsets.bottom
        table.frame = CGRect(x: 0, y: y, width: w, height: max(120, view.bounds.height - y - statusH - bottom))
        statusLabel.frame = CGRect(x: pad, y: table.frame.maxY + 2, width: w - pad * 2, height: statusH)
    }

    @objc private func onTapBlank() {
        view.endEditing(true)
    }

    @objc private func onTab() {
        tab = seg.selectedSegmentIndex
        rebuild()
    }

    @objc private func onFetch() {
        loadList()
    }

    private func status(_ s: String) {
        statusLabel.text = s
    }

    private func loadList() {
        view.endEditing(true)
        let ck = (cookieView.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if ck.isEmpty {
            status("先粘贴 Cookie")
            return
        }
        UserDefaults.standard.set(ck, forKey: "ck")
        status("正在读取商城…")
        let a = Api(cookie: ck)
        api = a
        DispatchQueue.global().async {
            a.ensureToken()
            var got: [MallItem] = []
            var err: String?
            var star = -1
            for page in 1...5 {
                let d: [String: Any] = [
                    "bizScene": Api.BIZ_SCENE,
                    "version": Api.PAGE_VERSION,
                    "latitude": a.lat,
                    "longitude": a.lng,
                    "propertyBizType": "STAR",
                    "pageNo": page,
                    "pageSize": 20
                ]
                let r = a.call(Api.MALL_LIST, d, retry: 2)
                let ret = Api.ret(r)
                if !ret.hasPrefix("SUCCESS") { err = ret; break }
                var data = r["data"] as? [String: Any]
                if let inner = data?["data"] as? [String: Any] { data = inner }
                guard let dd = data else { break }
                if let pi = dd["propertyInfo"] as? [String: Any], pi["remainAmount"] != nil {
                    star = asInt(pi["remainAmount"])
                }
                guard let list = dd["list"] as? [[String: Any]] else { break }
                for o in list { got.append(MallItem.from(o)) }
                let more = (dd["hasMore"] as? Bool) ?? false
                if !more || list.isEmpty { break }
                Thread.sleep(forTimeInterval: 0.3)
            }
            DispatchQueue.main.async {
                if let e = err, got.isEmpty {
                    self.status("❌ " + e)
                    return
                }
                self.all = got
                if star >= 0 { self.balance.text = "幸运星 \(star)" }
                self.rebuild()
                self.status("共 \(got.count) 件商品" + (err.map { "　读取中断：" + $0 } ?? ""))
            }
        }
    }

    private func rebuild() {
        shown = all.filter { tab == 0 ? $0.affordable : !$0.affordable }
        shown.sort { rank($0) < rank($1) }
        table.reloadData()
        let aff = all.filter { $0.affordable }.count
        seg.setTitle("可兑换 \(aff)", forSegmentAt: 0)
        seg.setTitle("星不够 \(all.count - aff)", forSegmentAt: 1)
    }

    private func rank(_ m: MallItem) -> Int {
        if m.status == "OVER_LIMIT" { return 4 }
        if m.buyableNow { return 0 }
        if m.status == "EXCHANGE_NOT_STARTED" { return 1 }
        return 2
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return shown.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath) as! MallCell
        cell.bind(shown[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let item = shown[indexPath.row]
        var a = api
        if a == nil {
            let ck = (cookieView.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if ck.isEmpty {
                status("先粘贴 Cookie 并获取列表")
                return
            }
            a = Api(cookie: ck)
            api = a
        }
        let vc = GrabViewController(api: a!, item: item)
        present(vc, animated: true, completion: nil)
    }
}

// MARK: - 商品单元格

final class MallCell: UITableViewCell {
    private let card = UIView()
    private let icon = UIImageView()
    private let nameLabel = UILabel()
    private let priceLabel = UILabel()
    private let subLabel = UILabel()
    private let badge = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        card.backgroundColor = clrCard
        card.layer.cornerRadius = 14
        card.layer.borderWidth = 1
        card.layer.borderColor = clrLine.cgColor
        contentView.addSubview(card)

        icon.backgroundColor = clrBG
        icon.layer.cornerRadius = 10
        icon.clipsToBounds = true
        icon.contentMode = .scaleAspectFill
        card.addSubview(icon)

        nameLabel.textColor = clrTxt
        nameLabel.font = .boldSystemFont(ofSize: 13)
        nameLabel.numberOfLines = 2
        card.addSubview(nameLabel)

        priceLabel.font = .boldSystemFont(ofSize: 13)
        card.addSubview(priceLabel)

        subLabel.textColor = clrSub
        subLabel.font = .systemFont(ofSize: 11)
        subLabel.numberOfLines = 1
        card.addSubview(subLabel)

        badge.font = .boldSystemFont(ofSize: 11)
        badge.textAlignment = .center
        badge.layer.cornerRadius = 8
        badge.clipsToBounds = true
        card.addSubview(badge)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        card.frame = CGRect(x: 12, y: 4, width: w - 24, height: contentView.bounds.height - 8)
        icon.frame = CGRect(x: 10, y: 10, width: 58, height: 58)
        let left = icon.frame.maxX + 10
        let badgeW: CGFloat = 58
        nameLabel.frame = CGRect(x: left, y: 6, width: card.bounds.width - left - badgeW - 14, height: 34)
        priceLabel.frame = CGRect(x: left, y: 40, width: card.bounds.width - left - 12, height: 18)
        subLabel.frame = CGRect(x: left, y: 60, width: card.bounds.width - left - 12, height: 16)
        badge.frame = CGRect(x: card.bounds.width - badgeW - 10, y: 10, width: badgeW, height: 20)
    }

    func bind(_ m: MallItem) {
        nameLabel.text = m.name
        var price = "\(m.cost) 星"
        if m.origin > m.cost { price += "　原价 \(m.origin)" }
        if m.gap > 0 { price += "　还差 \(m.gap)" }
        priceLabel.text = price
        priceLabel.textColor = m.affordable ? clrGold : clrRed
        var t = m.timeText
        if !m.mark.isEmpty { t = m.mark + " · " + t }
        subLabel.text = t
        badge.text = m.statusText
        let c = statusColor(m.status)
        badge.backgroundColor = c.withAlphaComponent(0.18)
        badge.textColor = c
        icon.tag = m.pic.hashValue
        icon.image = nil
        ImageLoader.shared.load(m.pic, into: icon, tag: icon.tag)
    }

    private func statusColor(_ s: String) -> UIColor {
        switch s {
        case "AVAILABLE": return clrGreen
        case "EXCHANGE_NOT_STARTED": return clrBlue
        case "OVER_LIMIT": return color(0x8A94A0)
        case "PROPERTY_NOT_ENOUGH": return clrRed
        default: return clrGold
        }
    }
}

// MARK: - 抢兑页

final class GrabViewController: UIViewController, UITextFieldDelegate {
    private let api: Api
    private let item: MallItem
    private let scroll = UIScrollView()
    private let nameLabel = UILabel()
    private let metaLabel = UILabel()
    private let summary = UILabel()
    private let chipRow = UIStackView()
    private let picker = UIDatePicker()
    private let secLabel = UILabel()
    private let concField = UITextField()
    private let earlyField = UITextField()
    private let durField = UITextField()
    private let logView = UITextView()
    private let startBtn = UIButton(type: .system)
    private let stopBtn = UIButton(type: .system)
    private let closeBtn = UIButton(type: .system)

    private var seconds = 0
    private var chips: [UIButton] = []
    private var saleDate: Date?
    private var grabber: Grabber?

    init(api: Api, item: MallItem) {
        self.api = api
        self.item = item
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = clrBG
        scroll.backgroundColor = clrBG
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .onDrag

        saleDate = item.saleAt
        let startDate = saleDate ?? Date().addingTimeInterval(3)
        seconds = Calendar.current.component(.second, from: startDate)

        nameLabel.text = item.name
        nameLabel.textColor = clrTxt
        nameLabel.font = .boldSystemFont(ofSize: 16)
        nameLabel.numberOfLines = 2

        metaLabel.text = "需 \(item.cost) 星　原价 \(item.origin) 星　状态 \(item.statusText)\n" + item.timeText
        metaLabel.textColor = clrSub
        metaLabel.font = .systemFont(ofSize: 12)
        metaLabel.numberOfLines = 3

        let timeHead = UILabel()
        timeHead.text = "开抢时间"
        timeHead.textColor = clrSub
        timeHead.font = .boldSystemFont(ofSize: 12)
        summary.textColor = clrGold
        summary.font = .boldSystemFont(ofSize: 13)
        summary.textAlignment = .right
        let timeRow = UIStackView(arrangedSubviews: [timeHead, summary])
        timeRow.axis = .horizontal
        timeRow.alignment = .center

        chipRow.axis = .horizontal
        chipRow.spacing = 6
        chipRow.distribution = .fillEqually
        chipRow.heightAnchor.constraint(equalToConstant: 34).isActive = true
        addChip("现在") { self.setNow() }
        addChip("今天") { self.setDay(0) }
        addChip("明天") { self.setDay(1) }
        if let s = saleDate {
            let df = DateFormatter()
            df.dateFormat = "MM-dd"
            addChip(df.string(from: s)) { self.setSale() }
        }

        picker.datePickerMode = .dateAndTime
        picker.preferredDatePickerStyle = .wheels
        picker.minuteInterval = 1
        picker.locale = Locale(identifier: "zh_CN")
        picker.date = startDate
        picker.overrideUserInterfaceStyle = .dark
        picker.addTarget(self, action: #selector(onPicker), for: .valueChanged)
        picker.heightAnchor.constraint(equalToConstant: 170).isActive = true

        let minus = UIButton(type: .system)
        styleButton(minus, "－", clrCard, clrGold)
        minus.layer.borderWidth = 1
        minus.layer.borderColor = clrLine.cgColor
        minus.addTarget(self, action: #selector(onSecMinus), for: .touchUpInside)
        let plus = UIButton(type: .system)
        styleButton(plus, "＋", clrCard, clrGold)
        plus.layer.borderWidth = 1
        plus.layer.borderColor = clrLine.cgColor
        plus.addTarget(self, action: #selector(onSecPlus), for: .touchUpInside)
        let secHead = UILabel()
        secHead.text = "秒"
        secHead.textColor = clrSub
        secHead.font = .boldSystemFont(ofSize: 12)
        secLabel.textColor = clrTxt
        secLabel.font = .boldSystemFont(ofSize: 15)
        secLabel.textAlignment = .center
        let secRow = UIStackView(arrangedSubviews: [secHead, minus, secLabel, plus])
        secRow.axis = .horizontal
        secRow.spacing = 8
        secRow.alignment = .center
        secRow.heightAnchor.constraint(equalToConstant: 36).isActive = true
        minus.widthAnchor.constraint(equalToConstant: 52).isActive = true
        plus.widthAnchor.constraint(equalToConstant: 52).isActive = true
        secLabel.widthAnchor.constraint(equalToConstant: 44).isActive = true

        let paramRow = UIStackView(arrangedSubviews: [
            labeledField("并发数（同时请求）", concField, "4"),
            labeledField("提前（毫秒）", earlyField, "200"),
            labeledField("最长（秒）", durField, "120")
        ])
        paramRow.axis = .horizontal
        paramRow.spacing = 8
        paramRow.distribution = .fillEqually

        logView.backgroundColor = clrCard
        logView.layer.cornerRadius = 10
        logView.layer.borderWidth = 1
        logView.layer.borderColor = clrLine.cgColor
        logView.textColor = clrSub
        logView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        logView.isEditable = false
        logView.textContainerInset = UIEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        logView.heightAnchor.constraint(equalToConstant: 120).isActive = true

        styleButton(stopBtn, "停止", clrCard, clrTxt)
        stopBtn.layer.borderWidth = 1
        stopBtn.layer.borderColor = clrLine.cgColor
        stopBtn.addTarget(self, action: #selector(onStop), for: .touchUpInside)
        styleButton(closeBtn, "关闭", clrCard, clrTxt)
        closeBtn.layer.borderWidth = 1
        closeBtn.layer.borderColor = clrLine.cgColor
        closeBtn.addTarget(self, action: #selector(onClose), for: .touchUpInside)
        styleButton(startBtn, "开始抢购", clrGold, color(0x20180A))
        startBtn.addTarget(self, action: #selector(onStart), for: .touchUpInside)
        let btnRow = UIStackView(arrangedSubviews: [stopBtn, closeBtn, startBtn])
        btnRow.axis = .horizontal
        btnRow.spacing = 10
        btnRow.distribution = .fillEqually
        btnRow.heightAnchor.constraint(equalToConstant: 46).isActive = true

        let stack = UIStackView(arrangedSubviews: [nameLabel, metaLabel, timeRow, chipRow, picker, secRow, paramRow, logView, btnRow])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -18),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])

        refresh()
    }

    private func addChip(_ title: String, action: @escaping () -> Void) {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.setTitleColor(clrSub, for: .normal)
        b.titleLabel?.font = .boldSystemFont(ofSize: 12)
        b.backgroundColor = clrCard
        b.layer.cornerRadius = 9
        b.layer.borderWidth = 1
        b.layer.borderColor = clrLine.cgColor
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        chips.append(b)
        chipRow.addArrangedSubview(b)
    }

    private func labeledField(_ title: String, _ field: UITextField, _ value: String) -> UIView {
        let box = UIStackView()
        box.axis = .vertical
        box.spacing = 3
        let l = UILabel()
        l.text = title
        l.textColor = clrSub
        l.font = .systemFont(ofSize: 10)
        l.adjustsFontSizeToFitWidth = true
        l.minimumScaleFactor = 0.7
        field.text = value
        field.textColor = clrTxt
        field.font = .systemFont(ofSize: 13)
        field.textAlignment = .center
        field.keyboardType = .numberPad
        field.backgroundColor = clrCard
        field.layer.cornerRadius = 10
        field.layer.borderWidth = 1
        field.layer.borderColor = clrLine.cgColor
        field.delegate = self
        field.heightAnchor.constraint(equalToConstant: 36).isActive = true
        box.addArrangedSubview(l)
        box.addArrangedSubview(field)
        return box
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    private func chosen() -> Date {
        let cal = Calendar.current
        var c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: picker.date)
        c.second = seconds
        return cal.date(from: c) ?? picker.date
    }

    private func refresh() {
        let d = chosen()
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "MM-dd HH:mm:ss"
        summary.text = df.string(from: d) + (d <= Date() ? "（已过→现在抢）" : "")
        secLabel.text = String(format: "%02d", seconds)
        highlight()
    }

    private func highlight() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let day = cal.startOfDay(for: picker.date)
        for (i, b) in chips.enumerated() {
            var on = false
            if i == 1 { on = day == today }
            if i == 2 { on = day == cal.date(byAdding: .day, value: 1, to: today) }
            if i == 3, let s = saleDate {
                on = day == cal.startOfDay(for: s) && !(day == today) && !(day == cal.date(byAdding: .day, value: 1, to: today))
            }
            b.backgroundColor = on ? clrGold : clrCard
            b.setTitleColor(on ? color(0x20180A) : clrSub, for: .normal)
        }
    }

    @objc private func onPicker() {
        refresh()
    }

    private func setNow() {
        let d = Date().addingTimeInterval(3)
        picker.date = d
        seconds = Calendar.current.component(.second, from: d)
        refresh()
    }

    private func setDay(_ offset: Int) {
        let cal = Calendar.current
        let target = cal.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        var c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: picker.date)
        let tc = cal.dateComponents([.year, .month, .day], from: target)
        c.year = tc.year
        c.month = tc.month
        c.day = tc.day
        if let d = cal.date(from: c) { picker.date = d }
        refresh()
    }

    private func setSale() {
        guard let s = saleDate else { return }
        picker.date = s
        seconds = Calendar.current.component(.second, from: s)
        refresh()
    }

    @objc private func onSecMinus() {
        seconds = (seconds + 59) % 60
        refresh()
    }

    @objc private func onSecPlus() {
        seconds = (seconds + 1) % 60
        refresh()
    }

    private func append(_ line: String) {
        logView.text += line + "\n"
        if logView.text.count > 8000 {
            logView.text = String(logView.text.suffix(6000))
        }
        let end = NSRange(location: logView.text.count, length: 0)
        logView.scrollRangeToVisible(end)
    }

    @objc private func onStart() {
        if grabber != nil { return }
        let n = Int(concField.text ?? "") ?? 4
        let e = Int(earlyField.text ?? "") ?? 200
        let dur = Int(durField.text ?? "") ?? 120
        let now = Date()
        var start = chosen()
        if start <= now { start = now }
        start = start.addingTimeInterval(-Double(min(e, 5000)) / 1000.0)
        let deadline = max(start, now).addingTimeInterval(Double(max(5, dur)))
        let g = Grabber(api: api, item: item, threads: n, startAt: start, deadline: deadline)
        grabber = g
        logView.text = ""
        startBtn.isEnabled = false
        startBtn.alpha = 0.5
        g.onLog = { [weak self] line in
            DispatchQueue.main.async { self?.append(line) }
        }
        g.onFinish = { [weak self] ok, reason in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.append((ok ? "✅ " : "⚠ ") + reason)
                self.startBtn.isEnabled = true
                self.startBtn.alpha = 1
                self.grabber = nil
            }
        }
        g.start()
    }

    @objc private func onStop() {
        grabber?.stop()
        append("— 已停止 —")
        startBtn.isEnabled = true
        startBtn.alpha = 1
        grabber = nil
    }

    @objc private func onClose() {
        grabber?.stop()
        dismiss(animated: true, completion: nil)
    }
}
