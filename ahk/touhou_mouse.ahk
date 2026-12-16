#Requires AutoHotkey v2.0
#SingleInstance Force

; --- Prevent Cursor Jump ---
; Per-monitor DPI awareness so coordinates are physical pixels on every monitor
DllCall("SetThreadDpiAwarenessContext", "ptr", -4, "ptr")
CoordMode("Mouse", "Screen")
SendMode("Event")
SetMouseDelay(0)

; --- Configuration ---
NormalSpeed      := 18   ; Cursor pixels moved per tick (Normal)
SlowSpeed        := 5    ; Max cursor pixels moved per tick (When holding L)
SlowStartSpeed   := 1    ; Initial pixel speed when tapping from a stop while holding L
SlowRampTicks    := 8    ; Ticks (~120ms) to accelerate from SlowStartSpeed to SlowSpeed
TickRate        := 15   ; Update interval in milliseconds

NormalScrollTick := 3    ; Scroll every 3 ticks (~45ms) in Normal mode
SlowScrollTick   := 10   ; Scroll every 10 ticks (~150ms) when holding L

RefWidth         := 1920 ; Monitor width (px) at which speeds above apply 1:1; others scale proportionally

MouseMinMove     := 30  ; Pixels physical mouse/trackpad must move within 300ms to exit
BumpWindowMs     := 300  ; Time window (ms) before small accidental bumps reset

MouseMode     := false
SlowMoveTicks := 0
WasMovingFast := false
ScrollCount  := 0
LastX        := 0
LastY        := 0
BumpAccumX   := 0
BumpAccumY   := 0
LastBumpTime := 0

; Set initial tray icon
TraySetIcon("shell32.dll", 44) ; Star icon for Normal Mode

; Helper function to cleanly switch modes
SetMouseMode(state) {
    global MouseMode, LastX, LastY, ScrollCount, BumpAccumX, BumpAccumY, LastBumpTime, SlowMoveTicks, WasMovingFast
    if (MouseMode = state)
        return

    MouseMode     := state
    SlowMoveTicks := 0
    WasMovingFast := false
    ScrollCount  := 0
    BumpAccumX   := 0
    BumpAccumY   := 0
    LastBumpTime := 0

    if (MouseMode) {
        MouseGetPos(&LastX, &LastY)
        SetTimer(MoveCursor, TickRate)
        TraySetIcon("shell32.dll", 138) ; Pointer/Arrow icon for Mouse Mode
        ToolTip("Mouse Mode: ON")
    } else {
        SetTimer(MoveCursor, 0)
        TraySetIcon("shell32.dll", 44)  ; Star icon for Normal Mode
        ToolTip("Mouse Mode: OFF")
    }
    SetTimer(() => ToolTip(), -1500)
}

; Speed multiplier based on the width of the monitor containing (x, y)
GetScreenScale(x, y) {
    global RefWidth
    Loop MonitorGetCount() {
        MonitorGet(A_Index, &L, &T, &R, &B)
        if (x >= L && x < R && y >= T && y < B)
            return (R - L) / RefWidth
    }
    return 1
}

; Dedicated ON shortcut: Ctrl + Shift + J
^+j::SetMouseMode(true)

; Dedicated OFF shortcut: Ctrl + Shift + K
^+k::SetMouseMode(false)

MoveCursor() {
    global ScrollCount, LastX, LastY, BumpAccumX, BumpAccumY, LastBumpTime, SlowMoveTicks, WasMovingFast
    if (!MouseMode)
        return

    ; --- Check for Deliberate Physical Mouse/Trackpad Movement ---
    MouseGetPos(&currX, &currY)
    diffX := currX - LastX
    diffY := currY - LastY

    if (diffX != 0 || diffY != 0) {
        now := A_TickCount
        ; Reset bump accumulator if pointer was idle longer than BumpWindowMs
        if (now - LastBumpTime > BumpWindowMs) {
            BumpAccumX := 0
            BumpAccumY := 0
        }
        LastBumpTime := now

        BumpAccumX += diffX
        BumpAccumY += diffY
        LastX := currX
        LastY := currY

        ; Exit only if cumulative movement exceeds MouseMinMove threshold
        if (Sqrt(BumpAccumX**2 + BumpAccumY**2) >= MouseMinMove) {
            SetMouseMode(false)
            return
        }
    }

    isSlow := GetKeyState("l", "P")

    ; --- Cursor Movement ---
    dx := 0
    dy := 0

    if GetKeyState("w", "P")
        dy -= 1
    if GetKeyState("s", "P")
        dy += 1
    if GetKeyState("a", "P")
        dx -= 1
    if GetKeyState("d", "P")
        dx += 1

    if (dx != 0 || dy != 0) {
        if (isSlow) {
            ; Jump straight to max slow speed if transitioning from normal movement
            if (WasMovingFast)
                SlowMoveTicks := SlowRampTicks
            progress := Min(1.0, SlowMoveTicks / SlowRampTicks)
            speed := SlowStartSpeed + (SlowSpeed - SlowStartSpeed) * progress
            SlowMoveTicks++
            WasMovingFast := false
        } else {
            speed := NormalSpeed
            SlowMoveTicks := 0
            WasMovingFast := true
        }

        MouseGetPos(&sx, &sy)
        speed := Max(1, speed * GetScreenScale(sx, sy))

        if (dx != 0 && dy != 0) {
            dx := Round(dx * speed / 1.41421356)
            dy := Round(dy * speed / 1.41421356)
        } else {
            dx := Round(dx * speed)
            dy := Round(dy * speed)
        }
        ; Absolute move via SetCursorPos: unaffected by pointer acceleration and
        ; by DPI/size differences between monitors (relative moves are not).
        MouseGetPos(&px, &py)
        DllCall("SetCursorPos", "int", px + dx, "int", py + dy)
        MouseGetPos(&LastX, &LastY) ; Read back actual position (Windows may clamp at monitor edges)
    } else {
        SlowMoveTicks := 0
        WasMovingFast := false
    }

    ; --- Scroll Wheel (E = Down, Q = Up) ---
    scrollDown := GetKeyState("e", "P")
    scrollUp   := GetKeyState("q", "P")

    if (scrollDown || scrollUp) {
        scrollInterval := isSlow ? SlowScrollTick : NormalScrollTick
        if (Mod(ScrollCount, scrollInterval) = 0) {
            if (scrollDown)
                Click("WheelDown")
            if (scrollUp)
                Click("WheelUp")
        }
        ScrollCount++
    } else {
        ScrollCount := 0
    }
}

; Hotkeys active ONLY when Mouse Mode is ON
#HotIf MouseMode

*w::return
*a::return
*s::return
*d::return
*q::return
*e::return
*l::return

*j:: {
    Click("Down")
    KeyWait("j")
    Click("Up")
}

*k:: {
    Click("Right Down")
    KeyWait("k")
    Click("Right Up")
}

; Exit Mouse Mode if physical mouse buttons are clicked
~*LButton:: {
    if !GetKeyState("j", "P")
        SetMouseMode(false)
}

~*RButton:: {
    if !GetKeyState("k", "P")
        SetMouseMode(false)
}

~*MButton::SetMouseMode(false)

#HotIf
