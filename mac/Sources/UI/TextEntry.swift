import AppKit

// ================= 글자 쓰기 입력칸 (드로잉 중 T) =================
// 판(InkPanel)은 키 창이 되지 않아 한글 입력을 받을 수 없다. 그래서 누른 자리에 키 창이 될 수 있는 작은 패널을 따로 띄운다.
// 비활성 패널이라 앱을 앞으로 부르지 않는다 — 발표 앱이 앞에 그대로 있다 (캡처 구역 고르기의 KeyPanel과 같은 방식).
//   return = 확정 · ⇧return(또는 ⌥return) = 줄 바꿈 · esc = 취소 · 판을 누르면 확정 (DrawController.down)
// 입력칸이 떠 있는 동안 드로잉 키는 풀려 있다 (DrawSession.textEditing) — 글자·숫자·esc가 입력칸으로 오게.
// 글꼴과 크기 재기는 판과 같은 것(Render/Renderer.swift inkTextFont·inkTextSize)을 써서 쓴 그대로 남는다.

final class TextEntryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor final class TextEntry: NSObject, NSTextFieldDelegate {
    static let frameWidth: CGFloat = 2   // 테두리 (입력 중이라는 표시)
    static let margin: CGFloat = 4       // 테두리 안쪽, 글자 왼쪽·오른쪽 여백

    private var panel: TextEntryPanel?
    private var field: NSTextField?
    private var done: ((String?, CGPoint) -> Void)?
    private var resignObserver: NSObjectProtocol?
    private var fontSize: CGFloat = 0
    private(set) var topLeft: CGPoint = .zero // 글자 첫 줄의 왼쪽 위 (전역 pt, 왼쪽 아래 원점)

    var isOpen: Bool { panel != nil }
    var windowNumbers: [Int] { panel.map { [$0.windowNumber] } ?? [] }
    func contains(_ p: CGPoint) -> Bool { panel?.frame.contains(p) ?? false }

    // p = 첫 줄의 왼쪽 끝, 세로 가운데. done(글자 또는 nil, 글자 왼쪽 위)은 닫힐 때 한 번 불린다.
    func begin(at p: CGPoint, fontSize: CGFloat, rgb: UInt32, done: @escaping (String?, CGPoint) -> Void) {
        finish(commit: true)
        self.fontSize = fontSize
        self.done = done
        topLeft = CGPoint(x: p.x, y: p.y + inkTextSize("가", size: fontSize).height / 2)

        let f = NSTextField(string: "")
        f.font = inkTextFont(fontSize)
        f.textColor = color(rgb)
        f.isBordered = false
        f.isBezeled = false
        f.focusRingType = .none
        f.drawsBackground = true
        f.backgroundColor = TextEntry.isDark(rgb) ? .white : NSColor(white: 0.17, alpha: 1) // 밝은 글자색(노랑·흰색)은 어두운 바탕에서
        f.usesSingleLineMode = false
        f.lineBreakMode = .byClipping
        f.cell?.wraps = false
        f.cell?.isScrollable = false
        f.delegate = self

        let w = TextEntryPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // 위젯과 같은 층: 판보다 위, 라이브 줌 창(ZOOM_LEVEL)보다 아래 — 확대 중에는 판처럼 확대 화면 안에 보이고 누른 자리가 맞는다
        w.level = WIDGET_LEVEL
        w.collectionBehavior = EVERYWHERE
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.becomesKeyOnlyIfNeeded = false
        w.backgroundColor = NSColor(srgbRed: 0.04, green: 0.52, blue: 1, alpha: 1)
        w.hasShadow = true
        w.contentView = NSView()
        w.contentView?.addSubview(f)
        panel = w
        field = f
        layout()
        w.orderFrontRegardless()
        w.makeKey()
        w.makeFirstResponder(f)
        // 다른 앱을 누르는 등으로 입력칸이 키 창에서 내려오면 쓴 데까지 확정한다
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish(commit: true) }
        }
        Log.log("DRAW", "text entry open size=\(Int(fontSize))")
    }

    // 입력칸을 닫는다. commit이면 쓴 글자(뒤 공백·빈 줄은 뺀다)를, 아니면 nil을 넘긴다.
    func finish(commit: Bool) {
        guard let w = panel else { return }
        var text: String? = nil
        if commit {
            let raw = (field?.currentEditor() as? NSTextView)?.string ?? field?.stringValue ?? ""
            var s = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            while let last = s.last, last == " " || last == "\n" || last == "\t" { s.removeLast() }
            text = s.isEmpty ? nil : s
        }
        if let o = resignObserver { NotificationCenter.default.removeObserver(o) }
        resignObserver = nil
        field?.delegate = nil
        panel = nil
        field = nil
        w.orderOut(nil)
        w.close()
        let cb = done
        done = nil
        cb?(text, topLeft)
    }

    // 글자에 맞춰 크기를 바꾼다 (오른쪽·아래로 자란다)
    private func layout() {
        guard let w = panel, let f = field else { return }
        var s = (f.currentEditor() as? NSTextView)?.string ?? f.stringValue
        if s.isEmpty || s.hasSuffix("\n") { s += "가" } // 빈 칸·새 줄도 한 줄 높이를 차지하게
        let sz = inkTextSize(s, size: fontSize)
        let fw = TextEntry.frameWidth, m = TextEntry.margin
        let tw = max(sz.width, fontSize * 2) + fontSize / 2 // 커서가 설 자리까지
        let th = sz.height
        // 글상자 칸은 글자 앞에 2pt 안쪽 여백이 있어, 그만큼 왼쪽으로 당겨 글자가 topLeft.x에서 시작하게 한다
        f.frame = NSRect(x: fw + m - 2, y: fw, width: tw + 4, height: th)
        let pw = fw * 2 + m * 2 + tw, ph = fw * 2 + th
        w.setFrame(NSRect(x: topLeft.x - fw - m, y: topLeft.y + fw - ph, width: pw, height: ph), display: true)
    }

    nonisolated static func isDark(_ rgb: UInt32) -> Bool {
        let r = Double((rgb >> 16) & 0xFF), g = Double((rgb >> 8) & 0xFF), b = Double(rgb & 0xFF)
        let luma: Double = (r * 299 + g * 587 + b * 114) / 1000
        return luma < 128
    }

    // ---- NSTextFieldDelegate ----
    func controlTextDidChange(_ obj: Notification) { layout() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.insertNewline(_:)):
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                textView.insertNewlineIgnoringFieldEditor(nil)
                layout()
            } else {
                DispatchQueue.main.async { [weak self] in self?.finish(commit: true) } // 입력 처리가 끝난 뒤에 닫는다
            }
            return true
        case #selector(NSResponder.insertLineBreak(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
            textView.insertNewlineIgnoringFieldEditor(nil)
            layout()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            DispatchQueue.main.async { [weak self] in self?.finish(commit: false) }
            return true
        default:
            return false
        }
    }
}
