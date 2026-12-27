; ##########################################################################
; ## 화면 부품 (모든 창이 같이 쓰는 색·버튼·스위치·슬라이더·카드)         ##
; ##########################################################################
;
; 창마다 색과 버튼 모양이 따로 놀지 않게 여기 한 곳에서 정한다. 색을 바꾸려면 UI_*만 고친다.
; 버튼·체크박스·슬라이더는 **Windows 기본 컨트롤 그대로** 두고 그리는 일만 대신한다(NM_CUSTOMDRAW).
; 그래서 Tab·Space·Enter 같은 키보드 조작과 화면 낭독은 예전처럼 된다. 그리기 알림이 오지 않는 드문
; 순간에는 Windows 기본 모양으로 보일 뿐 눌러 쓰는 데는 문제가 없다.

UI_INK := 0x1E293B      ; 본문 글자
UI_MUTED := 0x475569    ; 설명 글자 (흰 바탕 7.6:1, 회색 바탕 6.9:1)
UI_PAGE := 0xF1F5F9     ; 창 바탕
UI_CARD := 0xFFFFFF     ; 카드 바탕
UI_LINE := 0xCBD5E1     ; 카드 테두리
UI_EDGE := 0x94A3B8     ; 버튼 테두리
UI_ACCENT := 0x2563EB   ; 강조 (주 버튼, 켜짐)
UI_ACCENT_SOFT := 0xDBEAFE ; 고른 것의 바탕
UI_ACCENT_INK := 0x1E3A8A  ; 고른 것의 글자
UI_DANGER := 0xDC2626   ; 정지·전부 지우기

; ---------------- 색 바꾸기 ----------------
; ================= 색상 변환 (RGB -> COLORREF/BGR) =================
ToBGR(rgb) {
    r := (rgb >> 16) & 0xFF
    g := (rgb >> 8) & 0xFF
    b := rgb & 0xFF
    return (b << 16) | (g << 8) | r
}
HexColor(rgb) => Format("{:06X}", rgb)

; ---------------- GDI+ 도형 ----------------
UiArgb(rgb, a := 255) => (a << 24) | (rgb & 0xFFFFFF)

UiRoundPath(x, y, w, h, r) {
    path := 0, d := Max(1, Min(r * 2, w, h))
    DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &path)
    DllCall("gdiplus\GdipAddPathArc", "ptr", path, "float", x, "float", y, "float", d, "float", d, "float", 180, "float", 90)
    DllCall("gdiplus\GdipAddPathArc", "ptr", path, "float", x + w - d, "float", y, "float", d, "float", d, "float", 270, "float", 90)
    DllCall("gdiplus\GdipAddPathArc", "ptr", path, "float", x + w - d, "float", y + h - d, "float", d, "float", d, "float", 0, "float", 90)
    DllCall("gdiplus\GdipAddPathArc", "ptr", path, "float", x, "float", y + h - d, "float", d, "float", d, "float", 90, "float", 90)
    DllCall("gdiplus\GdipClosePathFigure", "ptr", path)
    return path
}

; 둥근 사각형. border = -1이면 테두리 없음. 테두리는 바깥으로 삐져나오지 않게 안쪽에 그린다.
UiRound(G, x, y, w, h, r, fill, border := -1, bw := 1) {
    if (fill >= 0 && border >= 0) { ; 테두리색으로 채운 위에 안쪽을 채운다 (선으로 그리면 끝 픽셀이 잘리는 PC가 있다)
        UiRound(G, x, y, w, h, r, border)
        UiRound(G, x + bw, y + bw, w - bw * 2, h - bw * 2, Max(1, r - bw), fill)
        return
    }
    if (fill >= 0) {
        path := UiRoundPath(x, y, w, h, r), br := 0
        DllCall("gdiplus\GdipCreateSolidFill", "uint", UiArgb(fill), "ptr*", &br)
        DllCall("gdiplus\GdipFillPath", "ptr", G, "ptr", br, "ptr", path)
        DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
        DllCall("gdiplus\GdipDeletePath", "ptr", path)
    }
    if (border >= 0) {
        path := UiRoundPath(x + bw / 2, y + bw / 2, w - bw, h - bw, Max(1, r - bw / 2)), pen := 0
        DllCall("gdiplus\GdipCreatePen1", "uint", UiArgb(border), "float", bw, "int", 2, "ptr*", &pen)
        DllCall("gdiplus\GdipDrawPath", "ptr", G, "ptr", pen, "ptr", path)
        DllCall("gdiplus\GdipDeletePen", "ptr", pen)
        DllCall("gdiplus\GdipDeletePath", "ptr", path)
    }
}

UiGraphics(hdc) {
    G := 0
    DllCall("gdiplus\GdipCreateFromHDC", "ptr", hdc, "ptr*", &G)
    DllCall("gdiplus\GdipSetSmoothingMode", "ptr", G, "int", 4)     ; 부드러운 가장자리
    DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", G, "int", 4)
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", G, "int", 7)
    return G
}

UiFill(hdc, l, t, r, b, color) {
    rc := Buffer(16)
    NumPut("int", l, "int", t, "int", r, "int", b, rc)
    br := DllCall("CreateSolidBrush", "uint", ToBGR(color), "ptr")
    DllCall("FillRect", "ptr", hdc, "ptr", rc, "ptr", br)
    DllCall("DeleteObject", "ptr", br)
}

; flags: 0x1 가운데 · 0x4 세로 가운데 · 0x20 한 줄 · 0x800 &를 그대로
UiText(hdc, text, l, t, r, b, color, hFont, flags := 0x825) {
    rc := Buffer(16)
    NumPut("int", l, "int", t, "int", r, "int", b, rc)
    old := hFont ? DllCall("SelectObject", "ptr", hdc, "ptr", hFont, "ptr") : 0
    DllCall("SetBkMode", "ptr", hdc, "int", 1)
    DllCall("SetTextColor", "ptr", hdc, "uint", ToBGR(color))
    DllCall("DrawText", "ptr", hdc, "str", text, "int", -1, "ptr", rc, "uint", flags)
    if old
        DllCall("SelectObject", "ptr", hdc, "ptr", old)
}

; 그림을 쓸 크기로 한 번만 줄여 기억해 둔다 (원본이 커서 그릴 때마다 읽으면 느리다)
UiIcon(path, size) {
    static cache := Map()
    key := path "|" size
    if cache.Has(key)
        return cache[key]
    src := 0, out := 0, G := 0
    if DllCall("gdiplus\GdipLoadImageFromFile", "wstr", path, "ptr*", &src)
        return 0
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", size, "int", size, "int", 0, "int", 0x26200A, "ptr", 0, "ptr*", &out)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "ptr", out, "ptr*", &G)
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", G, "int", 7)
    DllCall("gdiplus\GdipDrawImageRectI", "ptr", G, "ptr", src, "int", 0, "int", 0, "int", size, "int", size)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", G)
    DllCall("gdiplus\GdipDisposeImage", "ptr", src)
    return cache[key] := out
}

; ---------------- 버튼·체크박스 ----------------
; o.kind: "flat" 보통 · "primary" 주 버튼 · "nav" 설정 메뉴 · "tool" 고르는 버튼(o.on) · "swatch" 색 칸(o.color, o.on)
;         "option" 제목+설명 버튼(o.desc, o.tag) · "switch" 스위치+글 · "cardswitch" 스위치+켜짐/꺼짐
; o.back: 둥근 모서리 바깥에 비치는 색
UiButton(ctrl, kind := "flat", o := "") {
    if !IsObject(o)
        o := {}
    o.kind := kind
    for k, v in Map("back", 0xFFFFFF, "on", false, "color", 0, "desc", "", "tag", "", "icon", "")
        if !o.HasOwnProp(k)
            o.%k% := v
    ctrl.ui := o
    ctrl.OnNotify(-12, UiDrawButton) ; NM_CUSTOMDRAW
    return ctrl
}

; 창을 처음 띄울 때 초점 테두리를 감춰 둔다. Tab·화살표를 누르면 Windows가 다시 켠다.
UiHideFocus(gui) {
    SendMessage(0x128, 0x10001, 0, gui) ; WM_UPDATEUISTATE · UIS_SET | UISF_HIDEFOCUS
    for hwnd, c in gui
        SendMessage(0x128, 0x10001, 0, c)
}

UiSetOn(ctrl, on) {
    if (ctrl.ui.on = on)
        return
    ctrl.ui.on := on
    ctrl.Redraw()
}

UiDrawButton(ctrl, lParam) {
    global UI_INK, UI_MUTED, UI_LINE, UI_EDGE, UI_ACCENT, UI_ACCENT_SOFT, UI_ACCENT_INK
    ; -1 = 그리는 동안 메시지를 확인하지 않는다. 그냥 Critical은 16ms마다 확인해서, 느린 PC에서는 다음 버튼 그리기가
    ; 겹겹이 끼어들고 동시 실행 한도(10개)를 넘긴 버튼은 Windows 기본 모양으로 나온다.
    Critical -1
    ; NMCUSTOMDRAW (64비트): 단계 24 · hdc 32 · 사각형 40 · 상태 64
    stage := NumGet(lParam, 24, "uint")
    if (stage != 1 && stage != 3) ; 1 CDDS_PREPAINT · 3 CDDS_PREERASE
        return 0
    hdc := NumGet(lParam, 32, "ptr")
    st := NumGet(lParam, 64, "uint")
    rc := Buffer(16)
    DllCall("GetClientRect", "ptr", ctrl.Hwnd, "ptr", rc)
    w := NumGet(rc, 8, "int"), h := NumGet(rc, 12, "int")
    o := ctrl.ui, d := A_ScreenDPI / 96, u := (v) => Round(v * d)
    dis := !DllCall("IsWindowEnabled", "ptr", ctrl.Hwnd)
    down := st & 1, hot := st & 0x40
    ; 초점 테두리는 키보드로 옮겨 다닐 때만 (0x200 CDIS_SHOWKEYBOARDCUES)
    focus := (DllCall("GetFocus", "ptr") = ctrl.Hwnd) && !(SendMessage(0x129, 0, 0, ctrl) & 1) ; WM_QUERYUISTATE · UISF_HIDEFOCUS
    font := SendMessage(0x31, 0, 0, ctrl) ; WM_GETFONT
    UiFill(hdc, 0, 0, w, h, o.back)
    G := UiGraphics(hdc)
    ink := dis ? UI_EDGE : UI_INK
    texts := [] ; GDI+를 다 그린 뒤에 글자를 쓴다 (두 방식이 섞이면 순서가 뒤바뀔 수 있다)
    switch o.kind {
    case "primary":
        UiRound(G, 0, 0, w, h, u(5), dis ? UI_EDGE : down ? 0x1E40AF : hot ? 0x1D4ED8 : UI_ACCENT)
        texts.Push([ctrl.Text, 0, 0, w, h, 0xFFFFFF, 0x825])
    case "nav":
        if (o.on || hot || down)
            UiRound(G, 0, 0, w, h, u(6), o.on ? UI_ACCENT_SOFT : UI_PAGE)
        if o.on
            UiRound(G, 0, u(8), u(3), h - u(16), u(1), UI_ACCENT)
        UiDrawNavIcon(G, o.icon, u(12), (h - u(20)) // 2, u(20))
        texts.Push([ctrl.Text, u(42), 0, w, h, o.on ? UI_ACCENT_INK : UI_INK, 0x824])
    case "tool":
        UiRound(G, 0, 0, w, h, u(5), o.on ? UI_ACCENT_SOFT : (hot || down) ? 0xF8FAFC : 0xFFFFFF, o.on ? UI_ACCENT : UI_EDGE, o.on ? u(2) : u(1))
        texts.Push([ctrl.Text, 0, 0, w, h, o.on ? UI_ACCENT_INK : ink, 0x825])
    case "swatch":
        if o.on
            UiRound(G, 0, 0, w, h, u(6), -1, UI_INK, u(2))
        m := u(4)
        UiRound(G, m, m, w - m * 2, h - m * 2, u(4), o.color, 0x64748B, u(1))
    case "option":
        UiRound(G, 0, 0, w, h, u(7), (hot || down) ? 0xEFF6FF : 0xFFFFFF, (o.tag != "" || focus) ? UI_ACCENT : UI_EDGE, (o.tag != "" || focus) ? u(2) : u(1))
        texts.Push([ctrl.Text (o.tag != "" ? "   " o.tag : ""), u(16), u(7), w - u(8), u(29), o.tag != "" ? UI_ACCENT_INK : UI_INK, 0x824])
        texts.Push([o.desc, u(16), u(28), w - u(8), h - u(7), UI_MUTED, 0x824])
    case "switch", "cardswitch":
        on := SendMessage(0xF0, 0, 0, ctrl) = 1 ; BM_GETCHECK
        sw := u(34), sh := u(18), y := (h - sh) // 2, x := u(2)
        line := dis ? UI_LINE : on ? UI_ACCENT : 0x64748B
        UiRound(G, x, y, sw, sh, sh / 2, on ? line : 0xFFFFFF, line, u(2))
        k := on ? u(12) : u(10)
        UiRound(G, on ? x + sw - k - u(3) : x + u(4), y + (sh - k) / 2, k, k, k / 2, on ? 0xFFFFFF : line)
        texts.Push([o.kind = "switch" ? ctrl.Text : on ? "켜짐" : "꺼짐", x + sw + u(8), 0, w, h, ink, 0x824])
    default:
        UiRound(G, 0, 0, w, h, u(5), down ? 0xE2E8F0 : hot ? 0xF1F5F9 : 0xFFFFFF, dis ? UI_LINE : UI_EDGE, u(1))
        texts.Push([ctrl.Text, 0, 0, w, h, ink, 0x825])
    }
    if (focus && o.kind != "option") ; 키보드로 온 자리를 알 수 있게
        UiRound(G, 0, 0, w, h, u(5), -1, o.kind = "primary" ? UI_INK : UI_ACCENT, u(2))
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", G)
    for t in texts
        UiText(hdc, t[1], t[2], t[3], t[4], t[5], t[6], font, t[7])
    return 4 ; CDRF_SKIPDEFAULT
}

; 설정 메뉴 그림. 기능은 위젯과 같은 컬러 아이콘, 그림이 없는 위젯·단축키는 선으로 그린다.
UiDrawNavIcon(G, icon, x, y, s) {
    if (icon = "widget") {
        UiRound(G, x, y + s * 0.25, s, s * 0.5, s * 0.15, 0xFEF08A, 0x475569, Max(1, s / 14))
        loop 3
            UiRound(G, x + s * (0.17 + (A_Index - 1) * 0.25), y + s * 0.42, s * 0.16, s * 0.16, s * 0.05, 0x475569)
    } else if (icon = "keys") {
        UiRound(G, x, y + s * 0.18, s, s * 0.64, s * 0.12, 0xFFFFFF, 0x475569, Max(1, s / 14))
        loop 4
            UiRound(G, x + s * (0.15 + (A_Index - 1) * 0.19), y + s * 0.34, s * 0.12, s * 0.12, 1, 0x475569)
        UiRound(G, x + s * 0.25, y + s * 0.57, s * 0.5, s * 0.1, 1, 0x475569)
    } else if (p := UiIcon(icon, s))
        DllCall("gdiplus\GdipDrawImageRectI", "ptr", G, "ptr", p, "int", x, "int", y, "int", s, "int", s)
}

; ---------------- 슬라이더 ----------------
; 지나온 만큼 파랗게 채운다. 값이 바뀌면 부르는 쪽에서 Redraw해야 채운 길이가 따라온다.
UiSlider(ctrl) {
    ctrl.OnNotify(-12, UiDrawSlider)
    return ctrl
}

UiDrawSlider(ctrl, lParam) {
    global UI_LINE, UI_ACCENT, UI_EDGE
    Critical -1
    stage := NumGet(lParam, 24, "uint")
    if (stage = 1)
        return 0x20 ; CDRF_NOTIFYITEMDRAW
    if (stage != 0x10001) ; CDDS_ITEMPREPAINT
        return 0
    item := NumGet(lParam, 56, "ptr") ; 1 눈금 · 2 손잡이 · 3 홈
    if (item = 1)
        return 4
    hdc := NumGet(lParam, 32, "ptr")
    d := A_ScreenDPI / 96
    color := DllCall("IsWindowEnabled", "ptr", ctrl.Hwnd) ? UI_ACCENT : UI_EDGE
    ch := Buffer(16), th := Buffer(16)
    SendMessage(0x41A, 0, ch, ctrl) ; TBM_GETCHANNELRECT
    SendMessage(0x419, 0, th, ctrl) ; TBM_GETTHUMBRECT
    l := NumGet(ch, 0, "int"), r := NumGet(ch, 8, "int")
    tl := NumGet(th, 0, "int"), tr := NumGet(th, 8, "int")
    cx := (tl + tr) / 2, cy := (NumGet(ch, 4, "int") + NumGet(ch, 12, "int")) / 2
    G := UiGraphics(hdc)
    if (item = 3) {
        t := Round(4 * d)
        UiRound(G, l, cy - t / 2, r - l, t, t / 2, UI_LINE)
        if (cx - l > t)
            UiRound(G, l, cy - t / 2, cx - l, t, t / 2, color)
    } else {
        k := Min(Round(14 * d), NumGet(th, 12, "int") - NumGet(th, 4, "int"))
        UiRound(G, cx - k / 2, cy - k / 2, k, k, k / 2, 0xFFFFFF, color, Max(3, Round(4 * d)))
    }
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", G)
    return 4
}

; ---------------- 카드 ----------------
; 창 단위(배율 곱하기 전) 좌표로 색칠한 칸 하나. 가장자리를 실제 픽셀로 맞춰 125%·150%에서도 틈이 생기지 않는다.
UiRect(gui, x, y, w, h, color) {
    c := gui.AddText("x0 y0 w1 h1 Background" HexColor(color))
    UiPlace(c.Hwnd, x, y, w, h)
    return c
}
UiPlace(hwnd, x, y, w, h) {
    d := A_ScreenDPI / 96
    l := Round(x * d), t := Round(y * d)
    DllCall("SetWindowPos", "ptr", hwnd, "ptr", 0, "int", l, "int", t, "int", Round((x + w) * d) - l, "int", Round((y + h) * d) - t, "uint", 0x14) ; NOZORDER|NOACTIVATE
}

; 회색 바탕(area) 위에 흰 카드들. 창의 바탕색이 흰색이라 카드 안쪽은 칠하지 않고 **카드 바깥만** 칠한다.
; 칸이 서로 겹치지 않아서 다시 그릴 때 깜빡이거나 덮이지 않는다.
; area = [x, y, w, h], cards = [[y, h], …] (위에서 아래로)
UiCards(gui, area, cardX, cardW, cards) {
    global UI_PAGE, UI_LINE
    ax := area[1], ay := area[2], aw := area[3], bottom := area[2] + area[4]
    y := ay
    for c in cards {
        UiRect(gui, ax, y, aw, c[1] - y, UI_PAGE)                                   ; 카드 위 틈
        UiRect(gui, ax, c[1], cardX - ax, c[2], UI_PAGE)                            ; 왼쪽
        UiRect(gui, cardX + cardW, c[1], ax + aw - cardX - cardW, c[2], UI_PAGE)    ; 오른쪽
        UiCardFrame(gui, cardX, c[1], cardW, c[2])
        y := c[1] + c[2]
    }
    UiRect(gui, ax, y, aw, bottom - y, UI_PAGE)
}

UiCardFrame(gui, x, y, w, h) {
    global UI_LINE
    r := 8, p := 96 / A_ScreenDPI ; p = 실제 1픽셀
    UiRect(gui, x + r, y, w - r * 2, p, UI_LINE)
    UiRect(gui, x + r, y + h - p, w - r * 2, p, UI_LINE)
    UiRect(gui, x, y + r, p, h - r * 2, UI_LINE)
    UiRect(gui, x + w - p, y + r, p, h - r * 2, UI_LINE)
    for i, q in [[x, y], [x + w - r, y], [x, y + h - r], [x + w - r, y + h - r]] {
        c := gui.AddPicture("x0 y0 w" r " h" r, "HBITMAP:" UiCornerBitmap(Round(r * A_ScreenDPI / 96), i))
        UiPlace(c.Hwnd, q[1], q[2], r, r)
    }
}

; 24비트(투명도 없음)로 만든다. 32비트는 그림 컨트롤이 투명한 그림으로 보고 바탕을 비워 두는 PC가 있다.
UiNewBitmap(w, h, &hdc, &old) {
    scr := DllCall("GetDC", "ptr", 0, "ptr")
    hdc := DllCall("CreateCompatibleDC", "ptr", scr, "ptr")
    bi := Buffer(40, 0), bits := 0
    NumPut("uint", 40, "int", w, "int", -h, "ushort", 1, "ushort", 24, bi)
    bmp := DllCall("CreateDIBSection", "ptr", scr, "ptr", bi, "uint", 0, "ptr*", &bits, "ptr", 0, "uint", 0, "ptr")
    DllCall("ReleaseDC", "ptr", 0, "ptr", scr)
    old := DllCall("SelectObject", "ptr", hdc, "ptr", bmp, "ptr")
    return bmp
}
UiEndBitmap(hdc, old) {
    DllCall("SelectObject", "ptr", hdc, "ptr", old)
    DllCall("DeleteDC", "ptr", hdc)
}

; 카드 모서리 (1 왼위 · 2 오른위 · 3 왼아래 · 4 오른아래)
UiCornerBitmap(n, which) {
    global UI_PAGE, UI_CARD, UI_LINE
    bmp := UiNewBitmap(n, n, &hdc, &old)
    UiFill(hdc, 0, 0, n, n, UI_PAGE)
    G := UiGraphics(hdc)
    UiRound(G, (which = 1 || which = 3) ? 0 : -n * 2, which <= 2 ? 0 : -n * 2, n * 3, n * 3, n, UI_CARD, UI_LINE, 1)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", G)
    UiEndBitmap(hdc, old)
    return bmp
}

; 글자나 색이 든 둥근 칸 그림 (전자칠판 막대·팔레트). lines = 한 줄 또는 두 줄
; ring이 있으면 고른 표시로 테두리를 두른다.
UiLabelBitmap(size, corner, bg, fill, lines, ink, px, ring := -1) {
    bmp := UiNewBitmap(size, size, &hdc, &old)
    UiFill(hdc, 0, 0, size, size, bg)
    G := UiGraphics(hdc)
    b := Max(2, Round(size / 16))
    if (ring >= 0) {
        UiRound(G, 0, 0, size, size, corner, ring)
        UiRound(G, b, b, size - b * 2, size - b * 2, Max(1, corner - b), 0xFFFFFF)
        UiRound(G, b * 2, b * 2, size - b * 4, size - b * 4, Max(1, corner - b * 2), fill)
    } else
        UiRound(G, 0, 0, size, size, corner, fill)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", G)
    font := DllCall("CreateFont", "int", -px, "int", 0, "int", 0, "int", 0, "int", 700, "uint", 0, "uint", 0, "uint", 0
        , "uint", 1, "uint", 0, "uint", 0, "uint", 4, "uint", 0, "str", "Malgun Gothic", "ptr")
    lh := Round(px * 1.25), y := (size - lh * lines.Length) // 2
    for t in lines
        UiText(hdc, t, 0, y + (A_Index - 1) * lh, size, y + A_Index * lh, ink, font)
    DllCall("DeleteObject", "ptr", font)
    UiEndBitmap(hdc, old)
    return bmp
}
