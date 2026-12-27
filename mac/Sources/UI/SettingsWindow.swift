import AppKit
import Carbon.HIToolbox
import SwiftUI

// 설정 창: 왼쪽 메뉴(일반·라이브 줌·하이라이트·드로잉·녹화·위젯·단축키) + 오른쪽 카드. 움직이면 바로 화면에 반영되고,
// "저장"을 눌러야 다음 실행에도 남는다 (Windows 판과 같음).
// 칸은 SettingsLayout 표에서 만든다 — 항목표(SettingsSchema)의 모든 키가 여기에 칸이 있는지 자체 점검이 확인한다.

enum SettingsLayout {
    struct Field {
        let id: String          // 항목표의 "절.키"
        let label: String
        var suffix = ""
        var step: Double = 1    // 슬라이더 간격 (직접 입력한 숫자는 따르지 않는다)
    }
    struct Panel {
        let title: String
        var toggle: String? = nil   // 켬·끔 키: 상자 제목에 두고, 끄면 안쪽을 흐리게
        var note: String? = nil
        let fields: [Field]
    }
    struct KeyRow { let label: String; let color: String; let opacity: String; var step: String? = nil }

    static let focus: [Panel] = [
        Panel(title: "커서 원", fields: [
            Field(id: "Highlight.Color", label: "색상"),
            Field(id: "Highlight.Size", label: "크기", suffix: "px", step: 5),
            Field(id: "Highlight.Opacity", label: "투명도", suffix: "%", step: 5)]),
        Panel(title: "왼쪽 클릭 효과", toggle: "Highlight.ClickEffect", fields: [
            Field(id: "Highlight.ClickColor", label: "색상"),
            Field(id: "Highlight.RingThickness", label: "테두리 굵기"),
            Field(id: "Highlight.ClickOpacity", label: "투명도", suffix: "%", step: 5),
            Field(id: "Highlight.ClickSpeed", label: "빠르기")]),
        Panel(title: "오른쪽 클릭 효과", toggle: "Highlight.RClickEffect", fields: [
            Field(id: "Highlight.RClickColor", label: "색상"),
            Field(id: "Highlight.RClickThickness", label: "테두리 굵기"),
            Field(id: "Highlight.RClickOpacity", label: "투명도", suffix: "%", step: 5),
            Field(id: "Highlight.RClickSpeed", label: "빠르기")]),
    ]

    static let draw = Panel(title: "드로잉", fields: [
        Field(id: "Draw.Color", label: "기본 색상"),
        Field(id: "Draw.ThicknessStep", label: "드로잉 굵기", suffix: "단계"),
        Field(id: "Draw.Opacity", label: "드로잉 진하기", suffix: "%", step: 5),
        Field(id: "Draw.EraserStep", label: "지우개 크기", suffix: "단계"),
        Field(id: "Draw.LaserHold", label: "레이저 유지됨", suffix: "ms", step: 100),
        Field(id: "Draw.LaserFade", label: "레이저 사라짐", suffix: "ms", step: 100),
        Field(id: "Draw.LaserGlow", label: "레이저 빛 번짐", suffix: "%", step: 10)])

    static let drawKeys: [KeyRow] =
        (1...9).map { KeyRow(label: "\($0)", color: "DrawKeys.Color\($0)", opacity: "DrawKeys.Opacity\($0)", step: "DrawKeys.Step\($0)") }
        + ["W", "E", "R"].map { KeyRow(label: "\($0) 칠판", color: "Boards.Color\($0)", opacity: "Boards.Opacity\($0)") }

    static let widget = Panel(title: "위젯", toggle: nil, fields: [
        Field(id: "Common.WidgetScale", label: "크기", suffix: "%", step: 10),
        Field(id: "Common.WidgetColor", label: "배경색"),
        Field(id: "Common.WidgetOpacity", label: "진하기", suffix: "%", step: 5)])
    // 라이브 줌·녹화 (ClassZoom)
    static let zoom = Panel(title: "단계별 배율", fields: [
        Field(id: "Zoom.Level1", label: "1단계", suffix: "%", step: 25),
        Field(id: "Zoom.Level2", label: "2단계", suffix: "%", step: 25),
        Field(id: "Zoom.Level3", label: "3단계", suffix: "%", step: 25)])
    static let zoomSmooth = "Zoom.Smooth"
    static let record = Panel(title: "화면 녹화", fields: [
        Field(id: "Record.Fps", label: "초당 화면", suffix: "장", step: 5)])
    static let recMic = "Record.Mic"
    static let recSys = "Record.System"
    static let widgetShow = "Common.ShowWidget"
    static let trayShow = "Common.ShowTrayIcons"
    static let widgetOnTop = "Common.WidgetOnTop"

    // 칸이 있는 모든 키 (자체 점검: 표의 키와 같아야 한다)
    static var allIDs: Set<String> {
        var ids = Set<String>()
        for g in focus { ids.formUnion(g.fields.map(\.id)); if let t = g.toggle { ids.insert(t) } }
        ids.formUnion(draw.fields.map(\.id))
        for r in drawKeys { ids.insert(r.color); ids.insert(r.opacity); if let s = r.step { ids.insert(s) } }
        ids.formUnion(widget.fields.map(\.id)); ids.insert(widgetShow); ids.insert(trayShow); ids.insert(widgetOnTop)
        ids.formUnion(zoom.fields.map(\.id)); ids.insert(zoomSmooth)
        ids.formUnion(record.fields.map(\.id)); ids.insert(recMic); ids.insert(recSys); ids.insert("Record.Quality"); ids.insert("Record.AskQuality"); ids.insert("Draw.RightOptionHold")
        return ids
    }
}

// ---------- 칸 하나하나 ----------

private let settingKeys: [String: SettingKey] = Dictionary(uniqueKeysWithValues: SettingsSchema.keys.map { ($0.id, $0) })

func valueBinding(_ id: String) -> Binding<Double> {
    let k = settingKeys[id]!
    return Binding(get: { k.read(Settings.shared) },
                   set: { v in
                       // 색은 16진 글자가 아니라 숫자 그대로 자른다 (글자로 바꿔 읽으면 못 읽어 기본값으로 돌아간다)
                       let w: Double
                       switch k.kind {
                       case .int(let r): w = max(r.lowerBound, min(r.upperBound, v.rounded()))
                       case .flag: w = v >= 1 ? 1 : 0
                       case .color: w = max(0, min(16_777_215, v.rounded()))
                       }
                       k.write(Settings.shared, w) // 일반 값은 Settings의 @Published가 알린다
                       // 배열에 든 값(숫자키 색 등)은 @Published가 모르므로 바뀐 뒤 한 번만 알린다
                       if k.section == "DrawKeys" || k.section == "Boards" { DispatchQueue.main.async { Settings.shared.objectWillChange.send() } }
                   })
}

private func flagBinding(_ id: String) -> Binding<Bool> {
    let b = valueBinding(id)
    return Binding(get: { b.wrappedValue >= 1 }, set: { b.wrappedValue = $0 ? 1 : 0 })
}

// 슬라이더 + −/+ + 숫자 입력. 입력은 Enter나 칸을 떠날 때 적용되고 스키마 범위로 잘린다.
private extension Double {
    func clamped(to r: ClosedRange<Double>) -> Double { Swift.max(r.lowerBound, Swift.min(r.upperBound, self)) }
}

// SwiftUI의 Slider는 Form 안에서 −와 + 사이를 채우지 않고 가운데로 쪼그라들어서, 맥 기본 슬라이더(NSSlider)를 직접 쓴다
private struct SliderBar: NSViewRepresentable {
    @Binding var value: Double
    let range: ClosedRange<Double>

    final class Coordinator: NSObject {
        var parent: SliderBar
        init(_ p: SliderBar) { parent = p }
        @objc func changed(_ s: NSSlider) { parent.value = s.doubleValue }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSSlider {
        let s = NSSlider(value: value, minValue: range.lowerBound, maxValue: range.upperBound,
                         target: context.coordinator, action: #selector(Coordinator.changed(_:)))
        s.isContinuous = true
        s.setContentHuggingPriority(.defaultLow, for: .horizontal)
        s.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return s
    }
    func updateNSView(_ s: NSSlider, context: Context) {
        context.coordinator.parent = self
        if s.doubleValue != value { s.doubleValue = value }
    }
}

struct NumberRow: View {
    let f: SettingsLayout.Field
    var labelWidth: CGFloat = 96
    @ObservedObject private var settings = Settings.shared // 값이 바뀌면 이 칸을 다시 그린다 (슬라이더·−/+·숫자 칸이 서로 따라가게)
    @Binding var value: Double
    let range: ClosedRange<Double>

    init(_ f: SettingsLayout.Field, labelWidth: CGFloat = 96) {
        self.f = f
        self.labelWidth = labelWidth
        _value = valueBinding(f.id)
        if case .int(let r) = settingKeys[f.id]!.kind { range = r } else { range = 0...100 }
    }

    var body: some View {
        // 이름·−·슬라이더·+·숫자·단위를 한 줄에. 간격과 안쪽 여백은 4의 배수(4·8·16)로 맞춘다.
        HStack(spacing: 8) {
            if !f.label.isEmpty { Text(f.label).frame(width: labelWidth, alignment: .leading) }
            // −/+는 1씩, 시간(ms)은 1ms로는 차이를 느낄 수 없어 슬라이더 간격(100ms)씩
            let tick: Double = f.suffix == "ms" ? f.step : 1
            StepButton(symbol: "−") { value = max(range.lowerBound, value - tick) }
            SliderBar(value: Binding(get: { value },
                                     set: { value = (f.step > 1 ? ($0 / f.step).rounded() * f.step : $0).clamped(to: range) }),
                      range: range)
            StepButton(symbol: "+") { value = min(range.upperBound, value + tick) }
            NumberBox(value: $value)
                .frame(width: 60, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.4)))
            Text(f.suffix).frame(width: 32, alignment: .leading).foregroundStyle(.secondary)
        }
    }
}

// 숫자키 굵기 칸: 숫자 + 위아래 화살표 (Windows 판과 같은 모양). 슬라이더 줄 오른쪽에 붙는다.
private struct StepBox: View {
    static let width: CGFloat = 44 + 8 + 16 // 숫자 칸 + 간격 + 화살표
    let id: String
    @ObservedObject private var settings = Settings.shared
    var body: some View {
        let value = valueBinding(id)
        HStack(spacing: 8) {
            NumberBox(value: value)
                .frame(width: 44, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.4)))
            Stepper("", value: value, in: 1...Double(STEP_MAX), step: 1).labelsHidden()
        }
        .help("이 숫자키를 누르면 바뀌는 굵기 단계")
    }
}

// 숫자 입력칸: 가운데 정렬. Enter를 누르거나 칸을 떠날 때 값이 적용된다 (범위로 자르는 일은 바인딩이 한다).
// SwiftUI TextField는 맥에서 가운데 정렬이 먹지 않아 NSTextField를 쓴다.
private struct NumberBox: NSViewRepresentable {
    @Binding var value: Double

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NumberBox
        init(_ p: NumberBox) { parent = p }
        func controlTextDidEndEditing(_ n: Notification) {
            guard let f = n.object as? NSTextField else { return }
            if let v = Double(f.stringValue.trimmingCharacters(in: .whitespaces)), v.isFinite { parent.value = v.rounded() }
            f.stringValue = String(Int(parent.value.rounded())) // 못 읽는 글자는 원래 값으로 되돌린다
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField(string: String(Int(value.rounded())))
        f.alignment = .center
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        f.delegate = context.coordinator
        return f
    }
    func updateNSView(_ f: NSTextField, context: Context) {
        context.coordinator.parent = self
        let text = String(Int(value.rounded()))
        if f.currentEditor() == nil, f.stringValue != text { f.stringValue = text } // 입력 중에는 건드리지 않는다
    }
}

// 단축키 녹화 칸: 눌러서 초점을 주면 "키를 누르세요"가 되고, 다음에 누른 조합을 알려 준다.
// 글자가 아니라 키 자리 번호로 읽으므로 한글 입력 상태와 상관없다. 보조 키만 누른 것은 무시하고, 키를 누르고 있어 되풀이되는 것도 무시한다.
// ⌘ 조합이 메뉴(⌘W 등)로 새지 않도록 performKeyEquivalent에서 먼저 받는다.
final class HotkeyCaptureView: NSView {
    var display = ""
    var onCapture: (HotkeyNotation.Combo) -> Void = { _ in }
    private(set) var recording = false
    static var onRecording: (Bool) -> Void = { _ in } // 녹화 시작·끝 (앱 단축키를 내리고 올리는 데 쓴다)

    // 눌렀을 때만 초점을 받는다 (창이 열릴 때 첫 칸이 저절로 "키를 누르세요" 상태가 되지 않게)
    private var armed = false
    override var acceptsFirstResponder: Bool { armed }
    override var intrinsicContentSize: NSSize { NSSize(width: 160, height: 28) }
    override func mouseDown(with event: NSEvent) { armed = true; window?.makeFirstResponder(self) }
    override func becomeFirstResponder() -> Bool { recording = true; needsDisplay = true; Self.onRecording(true); return true }
    override func resignFirstResponder() -> Bool {
        if recording { Self.onRecording(false) }
        recording = false; armed = false; needsDisplay = true
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool { recording ? handle(event) : false }
    override func keyDown(with event: NSEvent) { if !handle(event) { super.keyDown(with: event) } }

    private func handle(_ e: NSEvent) -> Bool {
        guard recording else { return false }
        if e.isARepeat { return true }
        let f = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if e.keyCode == 53 && f.intersection([.command, .control, .option, .shift]).isEmpty { // Esc만: 취소
            window?.makeFirstResponder(nil)
            return true
        }
        var mods = 0
        if f.contains(.command) { mods |= cmdKey }
        if f.contains(.control) { mods |= controlKey }
        if f.contains(.option) { mods |= optionKey }
        if f.contains(.shift) { mods |= shiftKey }
        window?.makeFirstResponder(nil)
        onCapture(HotkeyNotation.Combo(code: Int(e.keyCode), mods: mods))
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        effectiveAppearance.performAsCurrentDrawingAppearance { self.drawCap() }
    }

    private func drawCap() {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        NSColor.textBackgroundColor.setFill(); path.fill()
        (recording ? NSColor.controlAccentColor : NSColor.secondaryLabelColor.withAlphaComponent(0.5)).setStroke()
        path.lineWidth = recording ? 2 : 1
        path.stroke()
        let text = recording ? "키를 누르세요 (Esc: 취소)" : display
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: recording ? 11 : 13, weight: .regular),
            .foregroundColor: recording ? NSColor.secondaryLabelColor : NSColor.labelColor,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let sz = str.size()
        str.draw(at: NSPoint(x: bounds.midX - sz.width / 2, y: bounds.midY - sz.height / 2))
    }
}

private struct HotkeyField: NSViewRepresentable {
    let display: String
    let onCapture: (HotkeyNotation.Combo) -> Void
    func makeNSView(context: Context) -> HotkeyCaptureView { HotkeyCaptureView() }
    func updateNSView(_ v: HotkeyCaptureView, context: Context) {
        v.display = display
        v.onCapture = onCapture
        v.needsDisplay = true
    }
}

// −/+ 단추: 안쪽 여백 4, 글자 칸 16, 모서리 8
private struct StepButton: View {
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(symbol).frame(width: 16, height: 16).padding(4)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .windowBackgroundColor))) // 설정 배경과 같은 색
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.4)))
        }
        .buttonStyle(.plain)
    }
}

// 색 칸: 맥 기본 색 칸(NSColorWell). 설정에는 8비트 색만 있으므로, 밖에서 바뀐 값(초기화 등)만 따라가고
// 같은 색이면 되읽지 않는다 (되읽으면 고른 색이 조금씩 튄다). 이름 바로 옆에 왼쪽 정렬.
private struct ColorWell: NSViewRepresentable {
    @Binding var value: Double

    final class Coordinator: NSObject {
        var parent: ColorWell
        init(_ p: ColorWell) { parent = p }
        @objc func changed(_ w: NSColorWell) {
            let rgb = Double(rgbOf(w.color))
            if rgb != parent.value { parent.value = rgb }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSColorWell {
        let w = NSColorWell(frame: .zero)
        w.colorWellStyle = .default
        w.color = color(UInt32(value))
        w.target = context.coordinator
        w.action = #selector(Coordinator.changed(_:))
        return w
    }
    func updateNSView(_ w: NSColorWell, context: Context) {
        context.coordinator.parent = self
        if Double(rgbOf(w.color)) != value { w.color = color(UInt32(value)) }
    }
}

private struct ColorField: View {
    let label: String
    let id: String
    var labelWidth: CGFloat = 96
    var compact = false // 목록 줄 안에서는 남는 자리를 먹지 않는다
    @ObservedObject private var settings = Settings.shared

    init(_ label: String, id: String, compact: Bool = false) { self.label = label; self.id = id; self.compact = compact }

    var body: some View {
        HStack(spacing: 8) {
            if !label.isEmpty { Text(label).frame(width: labelWidth, alignment: .leading) }
            ColorWell(value: valueBinding(id)).frame(width: 48, height: 28)
            if !compact { Spacer(minLength: 0) }
        }
    }
}

private struct FieldView: View {
    let f: SettingsLayout.Field
    @ObservedObject private var settings = Settings.shared
    var body: some View {
        if case .color = settingKeys[f.id]!.kind { ColorField(f.label, id: f.id) } else { NumberRow(f) }
    }
}

// 묶음 하나 = 상자 하나. 안쪽 여백 12, 줄 사이 8 (4의 배수)
private struct Card<Content: View>: View {
    var title: String? = nil
    var toggle: Binding<Bool>? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let t = toggle, let title {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    Toggle("", isOn: t).labelsHidden().toggleStyle(.switch)
                }
            } else if let title {
                Text(title).font(.headline)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor))) // 밝은 화면에서는 흰 카드, 어두운 화면에서는 어두운 카드
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.10)))
    }
}

private struct Page<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView { VStack(spacing: 12) { content }.padding(12) }
            .toggleStyle(.switch) // 켜고 끄는 칸은 모두 스위치로
    }
}

// 왼쪽 메뉴 그림: 앱에 든 컬러 아이콘, 없으면 같은 이름의 맥 기본 그림
private struct MenuIcon: View {
    let name: String
    var body: some View {
        if let url = Bundle.main.url(forResource: name, withExtension: "png"), let img = NSImage(contentsOf: url) {
            Image(nsImage: img).resizable().interpolation(.high)
        } else {
            Image(systemName: name).foregroundStyle(.secondary)
        }
    }
}

private struct GroupBoxView: View {
    let g: SettingsLayout.Panel
    @ObservedObject private var settings = Settings.shared
    var body: some View {
        let on = g.toggle.map { flagBinding($0).wrappedValue } ?? true
        Card(title: g.title, toggle: g.toggle.map(flagBinding)) {
            VStack(alignment: .leading, spacing: 8) { ForEach(g.fields, id: \.id) { FieldView(f: $0) } }
                .disabled(!on).opacity(on ? 1 : 0.45)
            if let n = g.note { Text(n).font(.callout).foregroundStyle(.secondary) }
        }
    }
}

// ---------- 창 ----------

struct SettingsView: View {
    @ObservedObject var s = Settings.shared
    var onSave: () -> Bool
    var onResetWidget: () -> Void
    var onResetAll: () -> Void
    var onClose: () -> Void
    var onQuit: () -> Void
    var onShowKeyboard: () -> Void = {}
    var onShowGuide: () -> Void = {}
    var onHotkey: (String, HotkeyNotation.Combo?) -> String? = { _, _ in nil } // 이름, 새 조합(nil = 기본값) → 거절 이유(없으면 nil)
    var startTab = 0 // 자체 점검이 탭마다 그림을 뽑으려고
    @State private var tab = -1
    @State private var hotkeyMessage: [String: String] = [:]
    @State private var hotkeyCaution: [String: String] = [:] // 쓸 수는 있지만 다른 앱과 겹친다는 안내
    @State private var saved = false
    @State private var login = LoginItem.state()
    @ObservedObject private var update = UpdateCheck.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                sidebar
                Divider()
                page.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            // 왼쪽 끝은 종료, 오른쪽 끝은 가장 자주 누르는 저장 (Windows 판과 같은 자리)
            HStack(spacing: 8) {
                Button("프로그램 종료", action: onQuit)
                Spacer()
                Button("닫기", action: onClose).keyboardShortcut(.cancelAction)
                Button(saved ? "저장됨" : "저장") { saved = onSave() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(Self.accent)
            }
            .padding(12)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onReceive(s.objectWillChange) { _ in saved = false }
    }

    // ---- 왼쪽 메뉴 ---- 순서는 기본 단축키 순서(F7 → F10)를 따른다. 화면 캡처는 정할 것이 없어 쪽이 없다.
    static let size = NSSize(width: 700, height: 620)
    static let accent = Color(red: 0x25 / 255, green: 0x63 / 255, blue: 0xEB / 255)
    static let pages: [(title: String, icon: String)] = [
        ("일반", "icon_settings_color"), ("라이브 줌", "icon_zoom_color"), ("하이라이트", "icon_spotlight_color"), ("드로잉", "icon_draw_color"),
        ("녹화", "icon_record_color"), ("위젯", "menubar.dock.rectangle"), ("단축키", "keyboard")] // 뒤의 둘은 맥 기본 그림(SF Symbols)
    private var current: Int { tab < 0 ? startTab : tab }

    private var sidebar: some View {
        VStack(spacing: 4) {
            ForEach(Self.pages.indices, id: \.self) { i in
                Button { tab = i } label: {
                    HStack(spacing: 8) {
                        MenuIcon(name: Self.pages[i].icon).frame(width: 20, height: 20)
                        Text(Self.pages[i].title).fontWeight(i == current ? .semibold : .regular)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 8).fill(i == current ? Self.accent.opacity(0.16) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(i == current ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(width: 148)
    }

    @ViewBuilder private var page: some View {
        switch current {
        case 1: zoom
        case 2: focus
        case 3: drawing
        case 4: record
        case 5: widget
        case 6: keys
        default: general
        }
    }

    // ---- 일반 ----
    private var general: some View {
        Page {
            Card(title: "시작") {
                Toggle("로그인할 때 자동으로 실행", isOn: Binding(get: { login == .on || login == .needsApproval }, set: setLogin))
                if login == .needsApproval {
                    Text("시스템 설정 › 일반 › 로그인 항목에서 허용해야 켜집니다.").font(.callout).foregroundStyle(.secondary)
                }
            }
            Card(title: "설정 파일") {
                Text(Settings.path.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                HStack {
                    Button("설정 폴더 열기") { Notice.revealSettingsFolder() }
                    Text("다른 맥으로 옮기려면 이 폴더의 settings.ini를 복사하세요.").font(.callout).foregroundStyle(.secondary)
                }
                Button("모든 설정 초기화...", action: onResetAll)
            }
            Card(title: "도움말") {
                HStack {
                    Button("사용 방법 보기", action: onShowGuide)
                    Text("위젯 버튼과 단축키를 한눈에 봅니다.").font(.callout).foregroundStyle(.secondary)
                }
            }
            Card(title: "정보") {
                Text("ClassZoom")
                HStack {
                    Text("현재 \(AppInfo.displayVersion) · ") + updateText
                    Spacer()
                    Button("받으러 가기") { NSWorkspace.shared.open(update.downloadURL) }
                }
                Divider()
                Text("만든 사람").font(.caption).foregroundStyle(.secondary)
                Text(Maker.name).font(.system(size: 15, weight: .bold))
                Text(Maker.role).font(.callout).foregroundStyle(.secondary)
                Text(Maker.slogan).font(.callout.weight(.semibold)).foregroundColor(Color(red: 0x25 / 255, green: 0x63 / 255, blue: 0xEB / 255))
                HStack(spacing: 6) {
                    Text("\(Maker.copyright) · MIT 라이선스").foregroundStyle(.secondary)
                    Link("songpro.app", destination: UpdateCheck.authorURL)
                    Button("이용 약관") { Notice.show(Notice.terms()) }.buttonStyle(.link)
                }.font(.callout)
            }
        }
        .onAppear { login = LoginItem.state() }
    }

    // 설정 창을 열 때 읽은 최신 버전 (UpdateCheck)
    private var updateText: Text {
        switch update.status {
        case .idle: return Text("최신 버전 확인 전").foregroundColor(.secondary)
        case .checking: return Text("최신 버전 확인 중…").foregroundColor(.secondary)
        case .latest(let v): return Text("최신 \(v) — 최신 버전입니다").foregroundColor(.secondary)
        case .newer(let v, _): return Text("최신 \(v) — 새 버전이 있습니다").foregroundColor(.orange)
        case .failed: return Text("최신 버전을 확인하지 못했습니다").foregroundColor(.secondary)
        }
    }

    private func setLogin(_ on: Bool) {
        if on && !LoginItem.isInstalledLocation() && LoginItem.allowed {
            Notice.show(Notice.loginNeedsInstall())
            login = .off
            return
        }
        let r = LoginItem.set(on)
        login = r.state
        if let e = r.error { Notice.show(Notice.loginFailed(e)) }
        else if on && r.state == .needsApproval { Notice.show(Notice.loginNeedsApproval()) }
    }

    // ---- 하이라이트 ----
    private var focus: some View {
        Page {
            ForEach(SettingsLayout.focus, id: \.title) { GroupBoxView(g: $0) }
            Text("하이라이트 중에는 마우스 화살표를 숨기고, 원 한가운데에 작은 십자를 보여 줍니다.")
                .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // ---- 드로잉 ----
    private var drawing: some View {
        Page {
            Card(title: "오른쪽 ⌥를 누르는 동안 드로잉", toggle: flagBinding("Draw.RightOptionHold")) {
                Text("F9 없이 오른쪽 ⌥(option)를 누른 채 끌면 바로 그립니다. 떼면 드로잉이 꺼지고 그린 것은 화면에 남습니다. 오른쪽 ⌥ + V 끌기 = 강조 화살표, 지우기 = 오른쪽 ⌥ + delete. 왼쪽 ⌥는 그대로 지우개입니다.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            GroupBoxView(g: SettingsLayout.draw)
            Card(title: "숫자키 · 칠판 (색, 진하기 5~100%, 숫자키 굵기 1~\(STEP_MAX)단계)") {
                VStack(spacing: 8) {
                    ForEach(SettingsLayout.drawKeys, id: \.color) { r in
                        if r.color == "Boards.ColorW" { Divider() } // 숫자키와 칠판 사이
                        HStack(spacing: 8) {
                            Text(r.label).frame(width: 48, alignment: .leading)
                            ColorField("", id: r.color, compact: true)
                            NumberRow(SettingsLayout.Field(id: r.opacity, label: "", suffix: "%", step: 5))
                            if let s = r.step { StepBox(id: s) } else { Color.clear.frame(width: StepBox.width, height: 1) } // 칠판 줄도 칸을 맞춘다
                        }
                    }
                }
                Text("드로잉을 켜거나 숫자키를 누르면 \"드로잉 진하기 × 색별 진하기\"로 시작합니다(예: 50%에 3번 키 40%이면 20%). 그린 뒤 마우스 휠로 바꾸는 숫자가 실제 진하기입니다(100%면 불투명).")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    // ---- 라이브 줌 ----
    private var zoom: some View {
        Page {
            GroupBoxView(g: SettingsLayout.zoom)
            Card(title: "부드럽게 확대·축소", toggle: flagBinding(SettingsLayout.zoomSmooth)) {
                Text("끄면 단계가 바로 바뀝니다. 확대 중 ⌃ + 휠로 단계를 오르내리고 esc로 끕니다. 화면은 고정되고 커서를 가장자리 쪽으로 가져가면 그쪽으로 이동합니다.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    // ---- 녹화 ----
    private var record: some View {
        Page {
            GroupBoxView(g: SettingsLayout.record)
            Card(title: "화질") {
                Picker("", selection: valueBinding("Record.Quality")) {
                    Text("1080p (기본)").tag(1.0)
                    Text("720p").tag(0.0)
                    Text("원본 해상도").tag(2.0)
                }
                .labelsHidden().pickerStyle(.segmented)
                Toggle("녹화를 시작할 때마다 화질 묻기", isOn: flagBinding("Record.AskQuality"))
                Text("1080p는 선명하고 파일 크기도 알맞습니다. 720p는 파일이 작고 원본은 화면 그대로라 가장 선명합니다.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Card(title: "녹음") {
                Toggle("마이크 소리(목소리) 함께 녹음", isOn: flagBinding(SettingsLayout.recMic))
                Toggle("컴퓨터 소리(영상·효과음) 함께 녹음", isOn: flagBinding(SettingsLayout.recSys))
                Text("녹화한 영상은 동영상 › ClassZoom 폴더에 MP4로 저장됩니다. 카운트다운과 녹화 표시창은 영상에 찍히지 않습니다. 처음 쓸 때 화면 기록·마이크 권한을 묻습니다.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    // ---- 위젯 ----
    private var widget: some View {
        Page {
            Card(title: "위젯 표시", toggle: flagBinding(SettingsLayout.widgetShow)) {
                ForEach(SettingsLayout.widget.fields, id: \.id) { FieldView(f: $0) }
                Button("처음 자리로 되돌리기", action: onResetWidget)
            }
            Card(title: "항상 다른 창 위에 표시", toggle: flagBinding(SettingsLayout.widgetOnTop)) {
                Text("끄면 위젯이 다른 창 뒤로 갈 수 있습니다. 드로잉·라이브 줌·녹화 중에는 끄기 쉽도록 계속 위에 보입니다.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Card(title: "메뉴 막대 아이콘을 위젯처럼 표시", toggle: flagBinding(SettingsLayout.trayShow)) {
                Text("켜면 메뉴 막대에 위젯처럼 하이라이트 · 드로잉 · 설정이 테두리로 묶여 보입니다. 하이라이트·드로잉은 누를 때마다 켜고 끄고(켜진 것은 파랑) 설정을 누르면 메뉴가 열립니다.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    // ---- 단축키 ----
    private var keys: some View {
        Page {
            Card(title: "켜고 끄기 (칸을 누른 뒤 바꿀 키를 누르세요)") {
                ForEach(hotkeysInKeyOrder, id: \.name) { h in hotkeyRow(h.name, def: h.def) }
                Text("맥북 키보드에서는 F6~F10을 fn 키와 함께 누르세요. fn 없이 누르면 방해 금지·음악 재생 같은 기능이 먼저 동작합니다. fn이 불편하면 ⌃⌥1~5 대체 키를 쓰세요.")
                    .font(.callout).foregroundStyle(.secondary)
                Text("글자·숫자는 ⌃(Control)를 함께 눌러야 합니다. 다른 기능과 같은 키, 드로잉 중에 쓰는 키, macOS가 쓰는 조합은 쓸 수 없습니다. 다른 앱에서도 쓰는 키로 바꾸면 겹친다고 주황색 글로 알려 드립니다.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack { Button("드로잉 모드 단축키 보기", action: onShowKeyboard); Spacer(minLength: 0) }
        }
    }

    // 기본 키 순서(F6 캡처 → F7 라이브 줌 → F8 하이라이트 → F9 드로잉 → F10 녹화)로 보여 준다. 저장 순서(SettingsSchema)는 그대로 둔다.
    private static let keyOrder = ["Capture", "CaptureAlt", "CaptureScreen", "CaptureArea", "CaptureScroll", "Zoom", "ZoomAlt", "Spotlight", "SpotlightAlt", "Draw", "DrawAlt", "Record", "RecordAlt", "RecordPause", "RecordArea"]
    private var hotkeysInKeyOrder: [(name: String, def: String, macOnly: Bool)] {
        SettingsSchema.hotkeys.sorted { (Self.keyOrder.firstIndex(of: $0.name) ?? 99) < (Self.keyOrder.firstIndex(of: $1.name) ?? 99) }
    }

    private func hotkeyRow(_ name: String, def: String) -> some View {
        let current = s.hotkeys[name] ?? def
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(HotkeyRules.label(name)).frame(width: 168, alignment: .leading)
                HotkeyField(display: HotkeyDisplay.symbols(current)) { combo in
                    let why = onHotkey(name, combo)
                    hotkeyMessage[name] = why
                    hotkeyCaution[name] = why == nil ? HotkeyRules.caution(combo) : nil // 받아들였지만 다른 앱과 겹치는 키
                }
                .frame(width: 160, height: 28)
                Button("기본값") { hotkeyMessage[name] = onHotkey(name, nil); hotkeyCaution[name] = nil }.disabled(current == def)
                Spacer(minLength: 0)
            }
            if let m = hotkeyMessage[name] {
                Text(m).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            } else if let m = hotkeyCaution[name] {
                Text(m).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// settings.ini의 AHK 표기("^!1")를 맥 기호("⌃⌥1")로 보여 준다
enum HotkeyDisplay {
    static func symbols(_ ahk: String) -> String {
        if ahk.isEmpty { return "없음" } // 다른 기능과 겹쳐 비워 둔 단축키
        var mods = Set<Character>(), rest = Substring(ahk)
        while let c = rest.first, "^!+#".contains(c) { mods.insert(c); rest.removeFirst() }
        let order: [(Character, String)] = [("^", "⌃"), ("!", "⌥"), ("+", "⇧"), ("#", "⌘")]
        return order.filter { mods.contains($0.0) }.map(\.1).joined() + rest.uppercased()
    }
}

@MainActor final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var previousApp: NSRunningApplication?
    var onSave: () -> Bool = { true }
    var onResetWidget: () -> Void = {}
    var onResetAll: () -> Void = {}
    var onHotkey: (String, HotkeyNotation.Combo?) -> String? = { _, _ in nil }
    var onQuit: () -> Void = {}
    var onShowKeyboard: () -> Void = {}
    var onShowGuide: () -> Void = {}

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsView.size),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "ClassZoom 설정"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView: SettingsView(onSave: { self.onSave() },
                                                                 onResetWidget: { self.onResetWidget() },
                                                                 onResetAll: { self.onResetAll() },
                                                                 onClose: { [weak self] in self?.window?.performClose(nil) },
                                                                 onQuit: { self.onQuit() },
                                                                 onShowKeyboard: { self.onShowKeyboard() },
                                                                 onShowGuide: { self.onShowGuide() },
                                                                 onHotkey: { self.onHotkey($0, $1) }))
            w.center()
            window = w
        }
        // 닫을 때 돌아갈 앞 앱을 기억한다 (이미 열려 있으면 처음 것을 그대로)
        if window?.isVisible != true {
            UpdateCheck.shared.refresh() // 창을 열 때만 최신 버전을 읽는다 (docs/update-check.md)
            let front = NSWorkspace.shared.frontmostApplication
            previousApp = front?.processIdentifier == getpid() ? nil : front
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // 창이 키를 잃거나(다른 앱으로 감) 닫히면 녹화 중이던 칸을 풀어 앱 단축키를 되살린다
    func windowDidResignKey(_ notification: Notification) { window?.makeFirstResponder(nil) }

    // 닫으면 색 패널도 함께 닫고, 앞 앱으로 초점을 돌려준다 (발표 앱에서 바로 이어 쓰도록)
    func windowWillClose(_ notification: Notification) {
        NSColorPanel.shared.orderOut(nil)
        colorPanelHidden = false
        if let p = previousApp, !p.isTerminated { p.activate(options: []) }
        previousApp = nil
    }

    // 드로잉 판이 설정 창을 덮는 동안 창을 치워 둔다. 보이던 창이었으면 true.
    // 색 고르는 패널도 함께 치운다 — 판 아래에 갇혀 눌리지 않기 때문이다.
    private var colorPanelHidden = false
    func hideForDraw() -> Bool {
        if NSColorPanel.shared.isVisible { colorPanelHidden = true; NSColorPanel.shared.orderOut(nil) }
        var hid = colorPanelHidden
        if let w = window, w.isVisible { w.orderOut(nil); hid = true }
        return hid
    }

    // 드로잉이 끝나면 앱을 앞으로 부르지 않고 창만 되돌린다
    func restoreAfterDraw() {
        window?.orderFront(nil)
        if colorPanelHidden { NSColorPanel.shared.orderFront(nil); colorPanelHidden = false }
    }
}
