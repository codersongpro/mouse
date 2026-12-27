; ##########################################################################
; ## 프로그램별 단축키 규칙 (classzoom.ahk가 #Include로 불러 쓴다)          ##
; ##########################################################################
;
; 무엇을 하나
;   ClassZoom 단축키(F6~F10 등)는 다른 프로그램도 쓰는 키라서, 앞에 떠 있는 프로그램에 따라 누가 그 키를
;   가질지 정한다. 프로그램(실행 파일 이름)마다 셋 중 하나를 고른다.
;     zoom = ClassZoom만 동작 (프로그램에는 키가 가지 않는다)   예) 브라우저: Edge F9 몰입형 리더가 끼어들지 않게
;     app  = 그 프로그램만 동작 (ClassZoom은 쉰다)               예) 한글: F6 스타일·F8 맞춤법을 그대로 쓰게
;     both = 둘 다 동작 (프로그램에도 키를 넘긴다)
;   목록에 없는 프로그램은 예전 그대로다: F7·F8·F9는 둘 다, 캡처·녹화 키(HOTKEY_NO_PASS)는 ClassZoom만.
;
; 탈출구
;   - "그 프로그램만"으로 정해도 위젯 버튼은 언제나 동작한다.
;   - **이미 켜 둔 기능은 단축키로 끌 수 있다.** 한글 앞에서 드로잉을 위젯으로 켰는데 F9로 못 끄면 갇힌다.
;   - 키를 양보한 순간 그 프로그램마다 한 번 알림으로 알려 준다("고장 났다"로 오해하지 않게).
;
; 어떻게 하나 — AutoHotkey 단축키 변형(HotIf)
;   단축키 하나에 변형을 여럿 둔다. 조건 있는 변형이 맞으면 그것이, 아니면 조건 없는(전역) 변형이 동작한다.
;     전역        : 예전 그대로 (~ 넘김 또는 삼킴)
;     AppRuleZoom : 삼키고 동작            (전역이 ~인 키에만)
;     AppRuleBoth : ~ 넘기고 동작          (전역이 삼키는 키에만)
;     AppRuleApp  : ~ 넘기고 아무것도 안 함 (모든 키)
;   **전역 변형을 반드시 먼저 만든다.** 조건 있는 변형을 먼저 만들면 조건이 안 맞을 때도 키를 삼켰다
;   (2026-10-30 브라우저 변형을 넣을 때 확인). 빌드 서버가 test-apprules.ahk로 키를 실제로 보내 확인한다.
;
; 저장: settings.ini [Hotkeys] AppRules=hwp.exe:app,hcell.exe:app,...
;   항목이 아예 없으면 기본 목록(APP_RULE_DEFAULTS)을 쓴다. 사용자가 고치면 그때부터 적힌 그대로 쓴다.

APP_RULE_DEFAULTS := [
    ["msedge.exe", "zoom"], ["chrome.exe", "zoom"], ["firefox.exe", "zoom"], ["whale.exe", "zoom"],
    ["hwp.exe", "app"], ["hcell.exe", "app"],
    ["hshow.exe", "zoom"], ["powerpnt.exe", "zoom"]]
; 실행 파일 이름 → 보여 줄 이름 (모르는 프로그램은 실행 파일 이름을 그대로 보인다)
APP_RULE_NAMES := Map("msedge.exe", "Edge", "chrome.exe", "Chrome", "firefox.exe", "Firefox", "whale.exe", "웨일",
    "hwp.exe", "한글", "hcell.exe", "한셀", "hshow.exe", "한쇼", "powerpnt.exe", "PowerPoint",
    "excel.exe", "Excel", "winword.exe", "Word", "notepad.exe", "메모장", "explorer.exe", "파일 탐색기")
APP_RULE_MODES := ["zoom", "app", "both"]
APP_RULE_TEXT := Map("zoom", "ClassZoom만 동작", "app", "그 프로그램만 동작", "both", "둘 다 동작")
APP_RULE_MAX := 100

appRules := Map()          ; 실행 파일 이름(소문자) → "zoom" | "app" | "both"
appRuleHotkeys := Map()    ; 등록한 조합(소문자, ~ 없이) → 기능 이름 (양보 알림·켜짐 확인용)
appRuleNoticed := Map()    ; 이번 실행에서 이미 양보를 알린 프로그램
appRuleLastHwnd := 0, appRuleLastExe := ""
; 아래 둘은 classzoom.ahk가 채운다 (시험 스크립트는 기본값 그대로 쓴다)
appRuleIsOn := (name) => false     ; 그 기능이 지금 켜져 있는가 (켜져 있으면 단축키로 끌 수 있게)
appRuleLabel := (name) => name     ; 기능 이름 → 사람이 읽는 이름
appRuleKeyText := (key) => key     ; 조합 → 사람이 읽는 키 이름 (^F6 → Ctrl+F6)

; ---------------- 불러오기·저장 ----------------
AppRulesLoad(path) {
    global appRules, APP_RULE_DEFAULTS
    raw := IniRead(path, "Hotkeys", "AppRules", Chr(1))
    rules := Map()
    if (raw = Chr(1)) {
        for pair in APP_RULE_DEFAULTS
            rules[pair[1]] := pair[2]
    } else
        rules := AppRulesParse(raw)
    appRules := rules
    AppRuleForget()
}

; "hwp.exe:app,chrome.exe:zoom" → Map. 이상한 항목은 건너뛴다(손으로 고친 ini에도 멈추지 않게).
AppRulesParse(raw) {
    global APP_RULE_MAX
    rules := Map()
    for item in StrSplit(raw, ",") {
        parts := StrSplit(Trim(item), ":")
        if (parts.Length != 2)
            continue
        exe := StrLower(Trim(parts[1])), mode := StrLower(Trim(parts[2]))
        if AppRuleValid(exe, mode) && rules.Count < APP_RULE_MAX
            rules[exe] := mode
    }
    return rules
}

AppRuleValid(exe, mode) {
    return RegExMatch(exe, "i)^[^\\/:*?`"<>|,]{1,100}\.exe$") && (mode = "zoom" || mode = "app" || mode = "both")
}

AppRulesSerialize(rules) {
    s := ""
    for exe, mode in rules
        s .= (s = "" ? "" : ",") exe ":" mode
    return s
}

AppRulesSave(path) {
    global appRules
    try {
        IniWrite(AppRulesSerialize(appRules), path, "Hotkeys", "AppRules")
        return true
    }
    return false
}

AppRuleDisplayName(exe) {
    global APP_RULE_NAMES
    return APP_RULE_NAMES.Has(exe) ? APP_RULE_NAMES[exe] : exe
}

; ---------------- 앞 프로그램의 규칙 ----------------
AppRuleForget() {
    global appRuleLastHwnd, appRuleLastExe
    appRuleLastHwnd := 0, appRuleLastExe := ""
}

AppRuleActiveExe() {
    global appRuleLastHwnd, appRuleLastExe
    hwnd := 0
    try hwnd := WinExist("A")
    if !hwnd
        return ""
    if (hwnd != appRuleLastHwnd) { ; 키를 누를 때마다 부르므로 같은 창이면 다시 묻지 않는다
        exe := ""
        try exe := StrLower(WinGetProcessName(hwnd))
        appRuleLastHwnd := hwnd, appRuleLastExe := exe
    }
    return appRuleLastExe
}

AppRuleActive() {
    global appRules
    exe := AppRuleActiveExe()
    return (exe != "" && appRules.Has(exe)) ? appRules[exe] : ""
}

AppRuleKeyName(hk) => StrLower(RegExReplace(hk, "^[~$*]+"))

AppRuleFeature(hk) {
    global appRuleHotkeys
    k := AppRuleKeyName(hk)
    return appRuleHotkeys.Has(k) ? appRuleHotkeys[k] : ""
}

; HotIf 조건들 (키를 누를 때마다 불리므로 가볍게)
AppRuleZoom(hk) => AppRuleActive() = "zoom"
AppRuleBoth(hk) => AppRuleActive() = "both"
AppRuleApp(hk) {
    global appRuleIsOn
    if (AppRuleActive() != "app")
        return false
    name := AppRuleFeature(hk)
    on := false
    try on := appRuleIsOn(name)
    return !on ; 이미 켜진 기능은 양보하지 않는다 → 전역 변형이 받아서 끈다
}

; 양보했을 때: 키는 이미 프로그램에 넘어갔다(~). 프로그램마다 한 번만 알려 준다.
AppRuleYield(hk) {
    global appRuleNoticed, appRuleLabel, appRuleKeyText
    exe := AppRuleActiveExe()
    if (exe = "" || appRuleNoticed.Has(exe))
        return
    appRuleNoticed[exe] := true
    app := AppRuleDisplayName(exe), label := AppRuleFeature(hk), key := AppRuleKeyName(hk)
    try label := appRuleLabel(label)
    try key := appRuleKeyText(key)
    try TrayTip(app " 앞에서는 " key " 키를 " app "에 넘깁니다.`n" label AppRuleJosa(label, "은", "는")
        . " 위젯 버튼으로 켜 주세요. (설정 → 단축키 → 프로그램별 단축키)", "ClassZoom", "Iconi")
}

; 받침이 있으면 a, 없으면 b (한글로 끝나지 않으면 b)
AppRuleJosa(word, a, b) {
    c := Ord(SubStr(word, -1))
    return (c >= 0xAC00 && c <= 0xD7A3 && Mod(c - 0xAC00, 28)) ? a : b
}

; ---------------- 등록·해제 ----------------
; combo(~ 없이)를 action으로 등록한다. noPass면 전역 변형이 키를 삼킨다. 실패하면 예외를 낸다.
AppRuleRegister(name, combo, action, noPass) {
    global appRuleHotkeys
    HotIf()
    try {
        if noPass
            Hotkey(combo, action, "On")          ; 전역: 삼킨다 (반드시 먼저 — 위 설명)
        else
            Hotkey("~" combo, action, "On")      ; 전역: 넘긴다 (반드시 먼저)
        if noPass {
            HotIf(AppRuleBoth)
            Hotkey("~" combo, action, "On")
        } else {
            HotIf(AppRuleZoom)
            Hotkey(combo, action, "On")
        }
        HotIf(AppRuleApp)
        Hotkey("~" combo, AppRuleYield, "On")
    } catch as err {
        HotIf()
        AppRuleUnregister(combo)
        throw err
    }
    HotIf()
    appRuleHotkeys[StrLower(combo)] := name
}

AppRuleUnregister(combo) {
    global appRuleHotkeys
    for crit in [0, AppRuleZoom, AppRuleBoth, AppRuleApp] {
        if IsObject(crit)
            HotIf(crit)
        else
            HotIf()
        try Hotkey("~" combo, , "Off")
        try Hotkey(combo, , "Off")
    }
    HotIf()
    if appRuleHotkeys.Has(StrLower(combo))
        appRuleHotkeys.Delete(StrLower(combo))
}

; ---------------- 설정 창 ----------------
appRuleGui := "", appRuleList := "", appRuleMode := "", appRuleBusy := false

ShowAppRules(owner := 0, *) {
    global appRuleGui, appRuleList, appRuleMode, APP_RULE_MODES, APP_RULE_TEXT
    if IsObject(appRuleGui) {
        appRuleGui.Show()
        return
    }
    g := Gui("+ToolWindow" (owner ? " +Owner" owner : ""), "ClassZoom — 프로그램별 단축키")
    g.BackColor := "FFFFFF"
    g.SetFont("s10 c1E293B", "Malgun Gothic")
    g.MarginX := 16, g.MarginY := 14
    help := g.AddText("w470", "앞에 띄운 프로그램에 따라 ClassZoom 단축키를 누가 쓸지 정합니다.`n목록에 없는 프로그램에서는 지금처럼 동작합니다.")
    lv := g.AddListView("w470 h220 -Multi NoSortHdr", ["프로그램", "실행 파일", "단축키를 누르면"])
    lv.OnEvent("ItemSelect", (*) => AppRuleSyncMode())
    g.AddText("w120 Section", "고른 프로그램:")
    labels := []
    for m in APP_RULE_MODES
        labels.Push(APP_RULE_TEXT[m])
    dd := g.AddDropDownList("ys-3 w220", labels)
    dd.OnEvent("Change", (*) => AppRuleSetSelected())
    btnAdd := UiButton(g.AddButton("xm w200 h30", "열린 프로그램에서 추가…"))
    btnAdd.OnEvent("Click", (ctrl, *) => AppRuleAddMenu(ctrl))
    btnDel := UiButton(g.AddButton("x+8 w80 h30", "빼기"))
    btnDel.OnEvent("Click", (*) => AppRuleRemoveSelected())
    btnDef := UiButton(g.AddButton("x+8 w110 h30", "처음 목록으로"))
    btnDef.OnEvent("Click", (*) => AppRuleResetDefaults())
    note := g.AddText("xm w470", "'그 프로그램만 동작'으로 정해도 위젯 버튼은 그대로 쓸 수 있고, 이미 켜 둔 기능은 단축키로 끌 수 있습니다.")
    note.SetFont("s9 c475569")
    btnClose := UiButton(g.AddButton("xm+380 w90 h30", "닫기"))
    btnClose.OnEvent("Click", (*) => g.Hide())
    g.OnEvent("Close", (*) => g.Hide())
    g.OnEvent("Escape", (*) => g.Hide())
    appRuleGui := g, appRuleList := lv, appRuleMode := dd
    AppRuleFill()
    UiHideFocus(g)
    g.Show()
}

AppRuleFill(select := "") {
    global appRules, appRuleList, APP_RULE_TEXT
    lv := appRuleList
    lv.Opt("-Redraw")
    lv.Delete()
    row := 0
    for exe, mode in appRules {
        r := lv.Add("", AppRuleDisplayName(exe), exe, APP_RULE_TEXT[mode])
        if (exe = select)
            row := r
    }
    lv.ModifyCol(1, 130), lv.ModifyCol(2, 150), lv.ModifyCol(3, 170)
    lv.Opt("+Redraw")
    if (row || lv.GetCount()) {
        lv.Modify(row ? row : 1, "Select Focus Vis")
    }
    AppRuleSyncMode()
}

AppRuleSelectedExe() {
    global appRuleList
    row := appRuleList.GetNext()
    return row ? appRuleList.GetText(row, 2) : ""
}

AppRuleSyncMode() {
    global appRules, appRuleMode, APP_RULE_MODES, appRuleBusy
    exe := AppRuleSelectedExe()
    appRuleBusy := true
    appRuleMode.Enabled := exe != ""
    if (exe != "")
        for i, m in APP_RULE_MODES
            if (appRules[exe] = m)
                appRuleMode.Value := i
    appRuleBusy := false
}

AppRuleChanged(select := "") {
    global SETTINGS_PATH
    if !AppRulesSave(SETTINGS_PATH)
        MsgBox("설정 파일에 저장하지 못했습니다.`n`n" SETTINGS_PATH, "ClassZoom — 프로그램별 단축키", "Icon!")
    AppRuleForget()
    AppRuleFill(select)
}

AppRuleSetSelected() {
    global appRules, appRuleMode, APP_RULE_MODES, appRuleBusy
    exe := AppRuleSelectedExe()
    if (appRuleBusy || exe = "")
        return
    appRules[exe] := APP_RULE_MODES[appRuleMode.Value]
    AppRuleChanged(exe)
}

AppRuleRemoveSelected() {
    global appRules
    exe := AppRuleSelectedExe()
    if (exe = "")
        return
    appRules.Delete(exe)
    AppRuleChanged()
}

AppRuleResetDefaults() {
    global appRules, APP_RULE_DEFAULTS
    if (MsgBox("목록을 처음 상태(브라우저 · 한글 · 한셀 · 한쇼 · PowerPoint)로 되돌릴까요?", "ClassZoom — 프로그램별 단축키", "YesNo Icon? Default2") != "Yes")
        return
    appRules := Map()
    for pair in APP_RULE_DEFAULTS
        appRules[pair[1]] := pair[2]
    AppRuleChanged()
}

; 지금 열려 있는 창들의 프로그램을 메뉴로 보여 준다 — 실행 파일 이름을 몰라도 고를 수 있게
AppRuleAddMenu(ctrl) {
    global appRules, APP_RULE_MAX
    seen := Map(), m := Menu(), n := 0
    self := StrLower(WinGetProcessName("ahk_id " ctrl.Gui.Hwnd))
    for hwnd in WinGetList() {
        try {
            if !(WinGetStyle(hwnd) & 0x10000000) || (WinGetExStyle(hwnd) & 0x80) ; 보이는 창만, 도구 창 빼고
                continue
            title := WinGetTitle(hwnd)
            exe := StrLower(WinGetProcessName(hwnd))
        } catch
            continue
        if (title = "" || exe = "" || exe = self || seen.Has(exe) || !AppRuleValid(exe, "app"))
            continue
        seen[exe] := true
        if (StrLen(title) > 40)
            title := SubStr(title, 1, 40) "…"
        text := AppRuleDisplayName(exe) (AppRuleDisplayName(exe) = exe ? "" : " (" exe ")") "  —  " title
        m.Add(StrReplace(text, "&", "&&"), AppRuleAdd.Bind(exe))
        if appRules.Has(exe)
            m.Disable(StrReplace(text, "&", "&&"))
        if (++n >= 30)
            break
    }
    if !n {
        MsgBox("추가할 수 있는 열린 프로그램이 없습니다.`n먼저 그 프로그램을 열어 두세요.", "ClassZoom — 프로그램별 단축키", "Iconi")
        return
    }
    ctrl.GetPos(&x, &y, , &h)
    m.Show(x, y + h)
}

AppRuleAdd(exe, *) {
    global appRules, APP_RULE_MAX
    if (appRules.Count >= APP_RULE_MAX) {
        MsgBox("프로그램은 " APP_RULE_MAX "개까지 넣을 수 있습니다.", "ClassZoom — 프로그램별 단축키", "Icon!")
        return
    }
    appRules[exe] := "app"
    AppRuleChanged(exe)
}
