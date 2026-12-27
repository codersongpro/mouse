; 프로그램별 단축키 규칙 시험 (빌드 서버가 돌린다: .github/workflows/build-windows.yml)
; apprules.ahk와 똑같은 방법으로 단축키를 등록하고, 시험 창을 앞에 띄운 채 키를 실제로 보내서
;   ① ClassZoom 동작이 불렸는지  ② 키가 시험 창(= 앞 프로그램)에 들어갔는지
; 를 규칙마다 확인한다. 시험 창의 실행 파일(AutoHotkey64.exe 등)을 "앞 프로그램"으로 삼는다.
; 끝 코드: 0 = 모두 통과, 1 = 틀린 것이 있음, 3 = 창을 앞에 띄우지 못함(화면 없는 서버)
#Requires AutoHotkey v2.0
#SingleInstance Off
#Include %A_ScriptDir%\ui.ahk
#Include %A_ScriptDir%\apprules.ahk

; 실행 중 오류가 나면 창을 띄우지 말고(빌드 서버가 멈춘다) 적고 끝낸다
OnError((e, *) => (FileAppend("ERROR: " e.Message " (" e.What ", line " e.Line ")`n", "*"), ExitApp(2)))

SETTINGS_PATH := A_Temp "\classzoom-apprules-test.ini"
hits := Map(), got := Map(), featureOn := false
appRuleIsOn := (name) => featureOn

Act(name, *) {
    global hits
    hits[name] := (hits.Has(name) ? hits[name] : 0) + 1
}
OnKey(wParam, lParam, msg, *) {
    global got
    got[wParam] := true
    if (msg = 0x104)
        return 0 ; F10을 시험 창의 메뉴 모드로 넘기지 않는다 (메뉴 고리에 갇혀 시험이 멈춘다)
}
OnMessage(0x100, OnKey) ; WM_KEYDOWN
OnMessage(0x104, OnKey) ; WM_SYSKEYDOWN (F10은 이것으로 온다)
OnMessage(0x105, (*) => 0) ; WM_SYSKEYUP도 메뉴 모드로 넘기지 않는다

g := Gui("+AlwaysOnTop", "ClassZoom apprules test")
ed := g.AddEdit("w300 h80")
g.Show()
WinActivate(g)
if !WinWaitActive(g, , 3) {
    FileAppend("SKIP: 시험 창을 앞에 띄우지 못했습니다`n", "*")
    ExitApp(3)
}
ed.Focus()
FileAppend("start`n", "*")
self := StrLower(WinGetProcessName(g))

; 이름, 조합, 삼킴 여부(HOTKEY_NO_PASS), 보낼 키, 가상 키 코드
keys := [["Spotlight", "F8", false, "{F8}", 0x77]
    , ["Record", "F10", true, "{F10}", 0x79]
    , ["CaptureScroll", "^F6", true, "^{F6}", 0x75]]
for k in keys
    AppRuleRegister(k[1], k[2], Act.Bind(k[1]), k[3])

; [규칙, 켜짐, 삼킴 여부별 기대값: [동작함, 키가 넘어감]]
cases := [["", false, [1, 1], [1, 0]]
    , ["zoom", false, [1, 0], [1, 0]]
    , ["app", false, [0, 1], [0, 1]]
    , ["both", false, [1, 1], [1, 1]]
    , ["app", true, [1, 1], [1, 0]]]  ; 이미 켜진 기능은 양보하지 않는다 → 전역 변형

fail := 0
SendLevel(1) ; 이 스크립트가 보낸 키도 단축키가 받게
for c in cases {
    appRules := Map()
    if (c[1] != "")
        appRules[self] := c[1]
    AppRuleForget()
    featureOn := c[2]
    appRuleNoticed[self] := true ; 시험 중에는 알림을 띄우지 않는다
    for k in keys {
        hits := Map(), got := Map()
        WinActivate(g), ed.Focus()
        Sleep(50)
        SendEvent(k[4])
        Sleep(200)
        want := k[3] ? c[4] : c[3]
        acted := hits.Has(k[1]) ? 1 : 0, passed := got.Has(k[5]) ? 1 : 0
        ok := acted = want[1] && passed = want[2]
        fail += !ok
        FileAppend((ok ? "ok   " : "FAIL ") "rule=" (c[1] = "" ? "none" : c[1]) (c[2] ? "(on)" : "") " key=" k[2]
            . " acted=" acted "/" want[1] " passed=" passed "/" want[2] "`n", "*")
    }
}
FileAppend(fail ? "FAILED " fail "`n" : "ALL PASSED`n", "*")
ExitApp(fail ? 1 : 0)
