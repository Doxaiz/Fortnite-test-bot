#Requires AutoHotkey v2.0
#NoTrayIcon
#Include ../fortnite_bot.ahk
#SingleInstance Off

; GUI integration only. No Init(), global hotkeys or game ticks. Explicit capture uses a synthetic window.
if (A_Args.Length = 2 && (A_Args[1] = "--window-fixture" || A_Args[1] = "--capture-fixture")) {
    fixture := Gui("-DPIScale", A_Args[2])
    if (A_Args[1] = "--capture-fixture") {
        ; More than 24 distinct colors, so the production blank-frame filter accepts the fixture.
        Loop 35 {
            x := 6 + Mod(A_Index - 1, 7) * 66, y := 6 + ((A_Index - 1) // 7) * 61
            fixture.AddText("x" x " y" y " w64 h59 +Background" Format("{:06X}", 0x284880 + A_Index * 0x030101), "")
        }
    }
    fixture.Show("NA x14 y26 w480 h320")
    SetTimer(ExitApp, -20000)
    return
}
ExitApp(RunPanelTests())

RunPanelTests() {
    global CFG, ST, UI
    folder := A_Temp "\forma-panel-test-" ProcessExist() "-" A_TickCount
    code := 0
    try {
        PanelCheck(!UI.gui && !ST.running && !UI.hkKeys.Length, "#Include не запускает FORMA")
        DirCreate(folder)
        CFG.iniFile := folder "\forma.ini", CFG.logFile := folder "\run.log"
        CFG.tokenFile := folder "\ЖЕТОН_НАЙДЕН.txt", CFG.macroFile := folder "\macro.txt"
        CFG.winTitle := "ahk_class FORMA_NoSuchWindow_ForPanelTest"
        CFG.winExe := "ahk_exe FORMA_NoSuchProcess_ForPanelTest.exe"
        CFG.hideFromCapture := false, CFG.cloudGaming := false, CFG.keepAwake := false
        CFG.webhookUrl := "", CFG.audioAlert := false
        CFG.webhookToken := false, CFG.webhookStop := false, CFG.webhookRound := false
        ; Старый INI без [ui] должен открываться с тёмной темой, не теряя параметры.
        IniWrite("queue", CFG.iniFile, "mode", "botMode")
        IniWrite(1, CFG.iniFile, "mode", "dryRun")
        IniWrite(1, CFG.iniFile, "mode", "teamSafe")
        IniWrite(1, CFG.iniFile, "mode", "squadAutoLeave")
        IniWrite(1, CFG.iniFile, "mode", "bg")
        IniWrite(1, CFG.iniFile, "mode", "smartRestore")
        IniWrite(1600, CFG.iniFile, "coords", "coordRefW")
        IniWrite(900, CFG.iniFile, "coords", "coordRefH")
        IniWrite("0.13753", CFG.iniFile, "coords", "playNormX")
        IniWrite("не менять", CFG.iniFile, "legacy", "keep")
        IniWrite(17, CFG.iniFile, "afk", "matchMaxMin")
        IniWrite(25, CFG.iniFile, "afk", "lobbyDelaySec")
        IniWrite(75.5, CFG.iniFile, "afk", "stopAfterMin")
        IniWrite(7, CFG.iniFile, "afk", "maxRounds")
        IniWrite(43, CFG.iniFile, "afk", "squadGraceSec")
        IniWrite("hold_lmb", CFG.iniFile, "xp", "xpAction")
        IniWrite(41, CFG.iniFile, "xp", "xpActionSec")
        IniWrite("2.75", CFG.iniFile, "xp", "coinRemindMin")
        IniWrite("F10", CFG.iniFile, "keys", "start")
        IniWrite("^F9", CFG.iniFile, "keys", "dry")
        IniWrite("^F1", CFG.iniFile, "keys", "menu")
        LoadSettings()
        SetDpiAware()
        SetWinDelay(0)
        BuildTrayMenu()
        BuildGui()
        ShowGui()
        FileAppend("DPI: " A_ScreenDPI " · scale: " UI.panel.scale "`n", "*", "UTF-8-RAW")
        TestPanelWindows(folder)
        FileAppend("OK: TestPanelWindows`n", "*", "UTF-8-RAW")
        for test in [TestPanelNavigation, TestPanelJournal, TestPanelJournalReview, TestPanelTheme, TestPanelSettings, TestPanelSettingFinder, TestPanelAfkIsolation, TestPanelCoordinates
            , TestPanelLiveCoords, TestPanelCoordEditor, TestPanelExtraXp, TestPanelExtraRoute, TestPanelExtraDiscord, TestPanelShortcuts
            , TestPanelClock, TestPanelAutoStop, TestPanelFinds, TestPanelFindingSearch, TestPanelActions, TestPanelStartupReport, TestPanelStartupProbe
            , TestPanelFallback, TestPanelShortcutRegistrations] {
            test()
            FileAppend("OK: " test.Name "`n", "*", "UTF-8-RAW")
        }
        PanelCheck(!ST.running && !ST.held.Count && !UI.hkKeys.Length && !ST.hwnd && ST.captureSeq = 1
            , "только явная проба захватила кадр; ввод и рабочие таймеры не активировались")
    } catch as e {
        FileAppend("FAIL: " e.Message " (line " e.Line ")`n" e.Stack "`n", "**", "UTF-8-RAW")
        code := 1
    } finally {
        try PanelRelease()
        for prop in ["afkGui", "keyGui", "extGui", "gui"] {
            try {
                if UI.%prop%
                    UI.%prop%.Destroy()
            }
        }
        try DirDelete(folder, true)
    }
    return code
}

PanelCheck(ok, description) {
    if !ok
        throw Error(description, -1)
}

PanelIsVisible(control) {
    return DllCall("user32\IsWindowVisible", "Ptr", control.Hwnd, "Int") != 0
}

PanelClick(control) {
    WinActivate("ahk_id " control.Gui.Hwnd)
    SendMessage(0xF5, 0, 0, control) ; BM_CLICK: только наш HWND
    Sleep(40)
}

PanelSelectView(name) {
    global UI
    PanelClick(UI.panel.nav[name])
    PanelCheck(UI.panel.view = name, "открыт раздел " name)
}

PanelPress(control, key) {
    WinActivate("ahk_id " control.Gui.Hwnd)
    control.Focus()
    SendMessage(0x100, key, 1, control)
    SendMessage(0x101, key, 0xC0000001, control)
    Sleep(40)
}

PanelType(control, value) {
    text := String(value)
    SendMessage(0xC, 0, StrPtr(text), control) ; WM_SETTEXT вызывает EN_CHANGE
    Sleep(40)
}

PanelChooseCombo(control, value) {
    control.Value := value
    id := DllCall("user32\GetDlgCtrlID", "Ptr", control.Hwnd, "Int")
    ; Choose/Value не генерирует событие. Шлём CBN_SELCHANGE, как при выборе.
    parent := DllCall("user32\GetParent", "Ptr", control.Hwnd, "Ptr")
    DllCall("user32\SendMessageW", "Ptr", parent, "UInt", 0x111, "UPtr", 0x10000 | id
        , "Ptr", control.Hwnd, "Ptr")
    Sleep(40)
}

PanelSelectAdvanced() {
    global UI
    PanelSelectView("settings")
    PanelClick(UI.panel.advancedLink)
    PanelCheck(UI.panel.view = "advanced" && PanelIsVisible(UI.panel.backSettings), "открыт дополнительный раздел")
}

PanelSelectCoords() {
    global UI
    PanelSelectAdvanced()
    PanelClick(UI.btnCoords)
    PanelCheck(UI.panel.view = "coords" && PanelIsVisible(UI.panel.coordPick), "открыт предпросмотр координат")
}

TestPanelWindows(folder) {
    global CFG, ST, UI
    ; Проверяем настоящее имя процесса, не завися от языка заголовка лаунчера.
    launcherExe := folder "\EpicGamesLauncher.exe"
    FileCopy(A_AhkPath, launcherExe)
    launcherPid := 0, gamePid := 0, title := "Панель — тест окна " ProcessExist()
    prevTitle := CFG.winTitle, prevExe := CFG.winExe, dry := CFG.dryRun, bg := CFG.bgMode, smart := CFG.smartRestore
    cloud := ST.cloudTarget, epoch := ST.inputEpoch
    try {
        Run('"' launcherExe '" /ErrorStdOut=UTF-8 "' A_ScriptFullPath '" --window-fixture "' title ' L"', , , &launcherPid)
        launcher := WinWait("ahk_class AutoHotkeyGUI ahk_pid " launcherPid, , 5)
        PanelCheck(launcher, "запущено отдельное окно-имитация Epic Games Launcher")
        CFG.winTitle := "ahk_id " launcher
        UI.panel.windowAt := 0
        UpdateUiStatus()
        PanelCheck(GameWindowCount() = 0 && !FindGameWindowCandidate().hwnd && !GetGameWindow()
            && UI.panel.windowTitle.Value = "Ожидаю Fortnite" && !UI.btnStart.Enabled && PanelIsVisible(UI.panel.homeCheck)
            , "лаунчер не считается Fortnite, запуск не предложен")

        Run('"' A_AhkPath '" /ErrorStdOut=UTF-8 "' A_ScriptFullPath '" --window-fixture "' title ' F"', , , &gamePid)
        game := WinWait("ahk_class AutoHotkeyGUI ahk_pid " gamePid, , 5)
        PanelCheck(game, "запущено запасное окно-имитация игры")
        CFG.winExe := "ahk_id " game
        PanelCheck(GameWindowCount() = 1 && GetGameWindow() = game, "если первый поиск видит только лаунчер, берётся запасное окно")
        ST.cloudTarget := "предыдущая цель цикла"
        WinActivate("ahk_id " UI.gui.Hwnd)
        PanelCheck(WinWaitActive("ahk_id " UI.gui.Hwnd, , 2), "фокус у панели")
        UI.panel.windowAt := 0
        UpdateUiStatus()
        WinGetClientPos(, , &width, &height, "ahk_id " game)
        PanelCheck(InStr(UI.panel.windowTitle.Value, "вне фокуса") && InStr(UI.panel.windowHint.Value, "Для DryRun")
            && InStr(BuildStartupReport(), "найдено, " width " × " height " · вне фокуса"), "DryRun не путает чужой фокус с отсутствием окна")
        PanelCheck(UI.btnStart.Enabled && UI.btnStart.Text = "Начать проверку" && !PanelIsVisible(UI.panel.homeCheck)
            , "вне фокуса найденного окна можно начать DryRun")
        ; За время кеша выбран другой HWND. Клик не запускает рабочие таймеры.
        UI.panel.actionHwnd := launcher
        PanelClick(UI.btnStart)
        PanelCheck(!ST.running && !ST.hwnd && UI.panel.actionHwnd = game, "запуск по устаревшей цели отклонён")
        CFG.dryRun := false, CFG.bgMode := false, CFG.smartRestore := false
        UpdateUiStatus()
        PanelCheck(InStr(UI.panel.windowHint.Value, "затем переключитесь в Fortnite") && UI.btnStart.Text = "Запустить сеанс"
            , "с обычным вводом предупреждает о фокусе, не активируя игру")
        CFG.bgMode := true
        UpdateUiStatus()
        PanelCheck(InStr(UI.panel.windowHint.Value, "Клавиши могут работать в фоне") && InStr(UI.panel.windowHint.Value, "мыши"), "фон не обещает управление мышью")
        CFG.bgMode := false, CFG.smartRestore := true
        UpdateUiStatus()
        PanelCheck(InStr(UI.panel.windowHint.Value, "Для клика в меню"), "умный фон не обещает управление в матче")
        WinActivate("ahk_id " game)
        PanelCheck(WinWaitActive("ahk_id " game, , 2), "фокус у тестового окна")
        UpdateUiStatus()
        PanelCheck(InStr(UI.panel.windowTitle.Value, "в фокусе"), "возврат фокуса отображается без пересъёмки")
        CheckPanelCaptureHint(game)
        WinMinimize("ahk_id " game)
        minimizeDeadline := A_TickCount + 1000
        while (WinGetMinMax("ahk_id " game) != -1 && A_TickCount < minimizeDeadline)
            Sleep(20)
        UpdateUiStatus()
        PanelCheck(InStr(UI.panel.windowTitle.Value, "свёрнуто") && InStr(BuildStartupReport(), "Окно Fortnite: свёрнуто")
            && !PanelClientPreview() && UI.btnStart.Text = "Разверните Fortnite" && !UI.btnStart.Enabled
            , "у свёрнутого окна свой следующий шаг, а не запуск")
        PanelCheck(ST.cloudTarget = "предыдущая цель цикла" && ST.inputEpoch = epoch && !ST.hwnd && !ST.captureSeq && !ST.held.Count
            , "отображение состояния и сводка не меняют цель, захват или ввод")
    } finally {
        for pid in [gamePid, launcherPid] {
            if pid
                try ProcessClose(pid)
        }
        CFG.winTitle := prevTitle, CFG.winExe := prevExe, CFG.dryRun := dry, CFG.bgMode := bg, CFG.smartRestore := smart
        ST.cloudTarget := cloud
        UI.panel.windowAt := 0
        UpdateUiStatus()
    }
}

CheckPanelCaptureHint(game) {
    global CFG, ST, UI
    p := UI.panel, started := ST.startedAt
    try {
        now := A_TickCount
        ST.running := true, ST.hwnd := game, ST.startedAt := now - 5000
        ST.gameHungAt := now
        UpdateUiStatus()
        PanelCheck(InStr(p.windowTitle.Value, "нет ответа") && UI.btnStart.Text = "Пауза" && PanelIsVisible(p.homeCheck)
            , "ожидание ответа не скрывает остановку или паузу")
        ST.gameHungAt := 0
        ST.tickProfile := {at:now, totalMs:0, outcome:"кадр недоступен"
            , captureContext:{hwnd:game, focused:true, dry:CFG.dryRun, mode:CFG.botMode}}
        UpdateUiStatus()
        PanelCheck(InStr(p.windowTitle.Value, "Не получен кадр") && PanelIsVisible(p.homeCheck)
            , "свежая ошибка кадра показана отдельно от фокуса")
        ST.tickProfile.captureContext.dry := !CFG.dryRun
        UpdateUiStatus()
        PanelCheck(!PanelIsVisible(p.homeCheck), "замер другого режима не показывается")
        ST.tickProfile.captureContext.dry := CFG.dryRun
        ST.tickProfile.at := now - 2500
        UpdateUiStatus()
        PanelCheck(!PanelIsVisible(p.homeCheck) && InStr(p.windowTitle.Value, "в фокусе"), "старая ошибка кадра не выдаётся за текущую")
    } finally {
        ST.running := false, ST.hwnd := 0, ST.startedAt := started, ST.gameHungAt := 0, ST.tickProfile := 0
        UpdateUiStatus()
    }
}

CheckPanelPageBounds() {
    global UI
    p := UI.panel
    WinGetClientPos(, , &w, &h, "ahk_id " UI.gui.Hwnd)
    for control in p.views[p.view] {
        if !PanelIsVisible(control)
            continue
        control.GetPos(&x, &y, &cw, &ch)
        PanelCheck(x >= Round(180 * p.scale) && y >= 0 && x + cw <= w && y + ch <= h
            , "элемент помещается в рабочей области раздела " p.view ": " control.Type)
    }
}

TestPanelNavigation() {
    global CFG, ST, UI
    p := UI.panel
    PanelCheck(UI.visible && p.view = "home" && p.heading.Value = "Сеанс" && PanelIsVisible(UI.ddMode), "главный экран сеанса")
    PanelCheck(UI.ddMode.Value = 2 && UI.cbDry.Value && CFG.teamSafe && InStr(p.startKey.Value, "F10")
        , "режим, проверка, защита команды и переназначенная клавиша из старого INI")
    for control in [UI.logEdit, UI.findingsEdit, p.startupAction, p.coordPick, p.themeChoice, p.resetFinds, UI.btnBypass]
        PanelCheck(!PanelIsVisible(control), "на первом экране нет вторичных действий и настроек")
    PanelCheck(PanelIsVisible(UI.btnStart) && PanelIsVisible(UI.btnEmergency) && UI.btnStart.Text = "Жду окно Fortnite"
        && !UI.btnStart.Enabled && InStr(p.inputLabel.Value, "не отправляются"), "один следующий шаг и явный DryRun")
    WinGetClientPos(, , &w, &h, "ahk_id " UI.gui.Hwnd)
    PanelCheck(Abs(w - Round(p.w * p.scale)) <= 1 && Abs(h - Round(p.h * p.scale)) <= 1, "размер клиента соответствует DPI")
    WinGetPos(, , &outerW, &outerH, "ahk_id " UI.gui.Hwnd)
    MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
    PanelCheck(outerW <= r-l && outerH <= b-t, "панель помещается на рабочем столе")
    CheckPanelPageBounds()
    ini := FileRead(CFG.iniFile), logBefore := FileExist(CFG.logFile) ? FileRead(CFG.logFile) : ""
    PanelClick(p.homeCheck)
    PanelCheck(p.view = "startup" && PanelIsVisible(p.startupAction) && !PanelIsVisible(p.homeCheck)
        && !PanelIsVisible(p.startupReport) && !p.startupAction.Enabled && !ST.running && !ST.hwnd && !ST.captureSeq
        && !ST.held.Count && FileRead(CFG.iniFile) == ini && (FileExist(CFG.logFile) ? FileRead(CFG.logFile) : "") == logBefore
        , "переход к проверке не раскрывает сводку и не запускает сеанс, ввод или захват")
    CheckPanelPageBounds()
    PanelSelectView("home")
    Log("пробная запись панели")
    UpdateUiStatus()
    PanelCheck(UI.logEdit.Value = "" && !PanelIsVisible(UI.logEdit), "скрытый журнал не рисуется")
    PanelPress(p.nav["settings"], 0x20)
    PanelCheck(p.view = "settings" && !PanelIsVisible(UI.ddMode) && PanelIsVisible(p.themeChoice)
        && PanelIsVisible(UI.btnEmergency) && !PanelIsVisible(p.coordPick) && InStr(p.stopChoice.Text, "75.5 мин")
        , "клавиатурный переход в настройки: готовые варианты и сохранённый свой лимит")
    CheckPanelPageBounds()
    PanelClick(p.advancedLink)
    PanelCheck(p.view = "advanced" && p.backSettings.Focused && PanelIsVisible(UI.btnCoords)
        && !PanelIsVisible(p.coordPick) && !PanelIsVisible(p.coordSize) && !PanelIsVisible(p.editCoords)
        && !PanelIsVisible(p.stopChoice) && !PanelIsVisible(p.themeChoice), "дополнительный раздел показывает задачи, не поля")
    CheckPanelPageBounds()
    PanelPress(UI.btnCoords, 0x20)
    PanelCheck(p.view = "coords" && p.heading.Value = "Координаты кнопок" && PanelNavView(p.view) = "settings"
        && p.backAdvanced.Focused && PanelIsVisible(p.coordPick) && !PanelIsVisible(p.coordSize) && !PanelIsVisible(p.coordSizeLabel)
        && PanelIsVisible(UI.btnEmergency) && !PanelIsVisible(UI.btnCoords), "отдельная страница, фокус возврата и видимый стоп")
    CheckPanelPageBounds()
    PanelPress(p.backAdvanced, 0x20)
    PanelCheck(p.view = "advanced" && UI.btnCoords.Focused && !PanelIsVisible(p.coordPick), "возврат фокусирует исходную задачу")
    PanelClick(UI.btnAfk)
    PanelCheck(PanelIsVisible(UI.afkGui) && UI.afkTabs.Value = 1 && PanelIsVisible(UI.edMatchMin)
        && !PanelIsVisible(UI.ddPerf) && !PanelIsVisible(UI.edPlayX), "отдельный вход в лимиты")
    HideAfkSettings()
    PanelClick(UI.btnWindow)
    PanelCheck(PanelIsVisible(UI.afkGui) && UI.afkTabs.Value = 2 && PanelIsVisible(UI.ddPerf) && !PanelIsVisible(UI.edMatchMin)
        , "отдельный вход в окно и ЦП")
    HideAfkSettings()
    PanelClick(UI.btnExt)
    PanelCheck(UI.extGui && PanelIsVisible(UI.extGui), "открываются инструменты XP, маршрута и Discord")
    HideExtraSettings()
    PanelClick(UI.btnKeys)
    PanelCheck(UI.keyGui && PanelIsVisible(UI.keyGui), "открываются горячие клавиши")
    HideKeySettings()
    PanelCheck(Number(UI.edMatchMin.Value) = CFG.matchMaxMin && UI.cbTeam.Value && UI.cbSquad.Value
        && UI.keyEditor.edit.Value = CFG.hkStart, "диалоги читают текущую конфигурацию, в том числе отряд")
    PanelClick(p.backSettings)
    PanelCheck(p.view = "settings", "возврат к основным настройкам")
    PanelSelectView("startup")
    ShowPanelStatus()
    PanelCheck(UI.detailOpen && PanelIsVisible(UI.detailGui) && InStr(UI.status.Value, "СЕССИЯ"), "подробная сводка доступна")
    HidePanelStatus()
    PanelSelectView("log")
    PanelCheck(PanelIsVisible(UI.logEdit) && PanelIsVisible(UI.btnEmergency) && InStr(UI.logEdit.Value, "пробная запись панели")
        , "отдельный журнал показывает события и оставляет доступ к стопу")
    CheckPanelPageBounds()
    Log("новое событие в открытом журнале")
    UpdateUiStatus()
    PanelCheck(InStr(UI.logEdit.Value, "новое событие"), "видимый журнал обновляется")
    PanelCheck(WinGetStyle("ahk_id " UI.logEdit.Hwnd) & 0x800, "журнал нельзя редактировать")
    disk := FileRead(CFG.logFile, "UTF-8")
    PanelClick(UI.gui["ClearView"])
    PanelCheck(InStr(UI.logEdit.Value, "Новых событий пока нет") && FileRead(CFG.logFile, "UTF-8") == disk
        , "очищается только экран, не run.log")
    Log("событие после очистки")
    UpdateUiStatus()
    PanelCheck(InStr(UI.logEdit.Value, "событие после очистки") && !InStr(UI.logEdit.Value, "пробная запись")
        , "после очистки новые события продолжают поступать")
}

TestPanelJournal() {
    global CFG, ST, UI, LogBuf
    PanelSelectView("log")
    p := UI.panel, ini := FileRead(CFG.iniFile)
    PanelClick(UI.gui["ClearView"])
    PanelCheck(p.logLive.Value && !p.logReset.Enabled && p.logScope.Value = "Показано: 0 из 0"
        && UI.logEdit.Value = "Новых событий пока нет.", "журнал открывается с живым обновлением и без фильтра")
    Log("[input] Ожидание окна`nПодробности [ПРОВЕРКА+1]")
    Log("[perf] Время захвата")
    UpdateUiStatus()
    first := LogBuf[1], disk := FileRead(CFG.logFile, "UTF-8")
    PanelType(p.logSearch, SubStr(first, 1, 8))
    PanelCheck(InStr(UI.logEdit.Value, first), "поиск находит отображаемое время события")
    PanelType(p.logSearch, "  [проверка+1]  ")
    PanelCheck(p.logScope.Value = "Показано: 1 из 2" && p.logReset.Enabled
        , "поиск не зависит от регистра кириллицы и пробелов по краям: " p.logScope.Value)
    PanelCheck(UI.logEdit.Value == first "`n", "поиск сохраняет многострочное событие целиком")
    PanelType(p.logSearch, ".*")
    PanelCheck(UI.logEdit.Value = "По запросу ничего не найдено." && p.logScope.Value = "Показано: 0 из 2"
        && FileRead(CFG.logFile, "UTF-8") == disk && LogBuf.Length = 2, "запрос буквальный, фильтр ничего не записывает")

    PanelType(p.logSearch, "проверка+1")
    SendMessage(0xB1, 2, 11, UI.logEdit) ; EM_SETSEL
    Log("[perf] Новое событие без совпадения")
    UpdateUiStatus()
    PanelCheck(UI.logEdit.Value == first "`n" && p.logScope.Value = "Показано: 1 из 3"
        && SendMessage(0xB0, 0, 0, UI.logEdit) = (11 << 16 | 2), "несовпадающая запись не сбрасывает выделение")
    SendMessage(0xB1, -1, 0, UI.logEdit) ; Снимаем выделение перед проверкой живого списка.
    Log("[input] Живое совпадение: проверка+1")
    UpdateUiStatus()
    PanelCheck(InStr(UI.logEdit.Value, "Живое совпадение") && p.logScope.Value = "Показано: 2 из 4"
        , "новые совпадения появляются в открытом фильтре")

    PanelPress(p.logLive, 0x20)
    frozen := UI.logEdit.Value
    Log("[input] После фиксации: проверка+1")
    UpdateUiStatus()
    disk := FileRead(CFG.logFile, "UTF-8")
    PanelCheck(!p.logLive.Value && UI.logEdit.Value == frozen && InStr(p.logScope.Value, "2 из 4")
        && InStr(p.logScope.Value, "Просмотр зафиксирован") && InStr(p.logScope.Value, "Новых: 1") && InStr(disk, "После фиксации")
        , "пауза с клавиатуры удерживает список и не останавливает журнал на диске")
    PanelSelectView("home")
    PanelCheck(!PanelIsVisible(UI.logEdit) && InStr(FileRead(CFG.logFile, "UTF-8"), "После фиксации")
        , "журнал скрыт на первом экране, но события продолжают записываться")
    PanelSelectView("log")
    HideGui()
    ShowGui()
    PanelCheck(!p.logLive.Value && p.logSearch.Value = "проверка+1" && UI.logEdit.Value == frozen
        && PanelIsVisible(UI.btnEmergency), "пауза и запрос сохраняются при переходах между разделами и скрытии окна")
    PanelClick(p.logReset)
    PanelCheck(p.logSearch.Focused && p.logSearch.Value = "" && !p.logReset.Enabled
        && InStr(UI.logEdit.Value, "Время захвата") && !InStr(UI.logEdit.Value, "После фиксации")
        && InStr(p.logScope.Value, "4 из 4"), "сброс только запроса показывает весь зафиксированный список")
    PanelClick(p.logLive)
    PanelCheck(p.logLive.Value && InStr(UI.logEdit.Value, "После фиксации") && p.logScope.Value = "Показано: 5 из 5"
        && FileRead(CFG.logFile, "UTF-8") == disk && FileRead(CFG.iniFile) == ini && !ST.running && !ST.paused
        , "возврат к живому списку не меняет профиль, журнал или состояние сеанса")

    Loop 300
        Log("Тест предела журнала " A_Index)
    UpdateUiStatus()
    PanelType(p.logSearch, "После фиксации")
    PanelCheck(p.logScope.Value = "Показано: 0 из 300" && LogBuf.Length = 300
        && InStr(FileRead(CFG.logFile, "UTF-8"), "После фиксации"), "поиск ограничен буфером, а не файлом run.log")
    PanelClick(p.logLive)
    disk := FileRead(CFG.logFile, "UTF-8")
    PanelClick(UI.gui["ClearView"])
    PanelCheck(!p.logLive.Value && p.logSearch.Value = "После фиксации" && UI.logEdit.Value = "Новых событий пока нет."
        && InStr(p.logScope.Value, "0 из 0") && !LogBuf.Length && FileRead(CFG.logFile, "UTF-8") == disk
        , "очистка экрана очищает и зафиксированный список, но не запрос и не файл")
    PanelClick(p.logReset)
    PanelClick(p.logLive)
    Log("Событие после очистки зафиксированного списка")
    UpdateUiStatus()
    PanelCheck(p.logScope.Value = "Показано: 1 из 1" && InStr(UI.logEdit.Value, "Событие после очистки зафиксированного списка")
        , "после очистки новые записи снова видны")
}

TestPanelJournalReview() {
    global CFG, ST, UI, LogBuf
    PanelSelectView("log")
    p := UI.panel, ini := FileRead(CFG.iniFile), clipboard := ClipboardAll(), epoch := ST.inputEpoch
    try {
        PanelClick(p.logClear)
        PanelCheck(!p.logCopy.Enabled && !p.logLatest.Enabled && p.logKind.Value = 1, "пустой список нельзя скопировать")
        Log("[i] Контроль: обычное описание`n[!] Метка внутри пояснения")
        Log("[!] Контроль профиля`nВторая строка события")
        Log("[!!] Сбой диагностики")
        UpdateUiStatus()
        warning := LogBuf[2], failure := LogBuf[3]
        disk := FileRead(CFG.logFile, "UTF-8")
        PanelChooseCombo(p.logKind, 2)
        PanelCheck(UI.logEdit.Value == warning "`n" failure "`n" && p.logScope.Value = "Показано: 2 из 3"
            && p.logCopy.Enabled, "фильтр учитывает обе метки только в начале события")
        PanelType(p.logSearch, "КОНТРОЛЬ")
        PanelCheck(UI.logEdit.Value == warning "`n" && p.logScope.Value = "Показано: 1 из 3"
            && FileRead(CFG.logFile, "UTF-8") == disk, "поиск пересекается с выбором уровня и не меняет файл")
        SendMessage(0xB1, 2, 11, UI.logEdit)
        Log("[!] Новый контроль профиля")
        UpdateUiStatus()
        PanelCheck(p.logLive.Value && UI.logEdit.Value == warning "`n" && PanelLogHasSelection(UI.logEdit)
            && InStr(p.logScope.Value, "Выделение сохранено") && InStr(p.logScope.Value, "Новых: 1")
            , "живое совпадение не подменяет выделенный текст")
        disk := FileRead(CFG.logFile, "UTF-8")
        PanelClick(p.logCopy)
        PanelCheck(StrReplace(A_Clipboard, "`r") == warning "`n" && InStr(p.logNote.Value, "Скопировано событий: 1")
            && InStr(p.logNote.Value, "личные данные") && FileRead(CFG.logFile, "UTF-8") == disk
            && PanelLogHasSelection(UI.logEdit), "копия включает весь видимый результат, но не накопившееся событие")
        SendMessage(0xB1, -1, 0, UI.logEdit)
        UpdateUiStatus()
        PanelCheck(InStr(UI.logEdit.Value, "Новый контроль") && p.logScope.Value = "Показано: 2 из 4"
            , "снятие выделения возвращает живой список")

        shown := UI.logEdit.Value
        Log("[!] Контроль — ещё не показан")
        PanelClick(p.logLive)
        PanelCheck(!p.logLive.Value && UI.logEdit.Value == shown && InStr(p.logScope.Value, "Новых: 1")
            , "пауза фиксирует увиденный список, даже если есть ещё не отрисованное событие")
        Loop 302
            Log("[i] Строка для проверки предела " A_Index)
        Log("[!] Контроль — последнее событие")
        UpdateUiStatus()
        PanelCheck(!p.logLive.Value && UI.logEdit.Value == shown && LogBuf.Length = 300
            && InStr(p.logScope.Value, "Новых: 304"), "за паузу считаются все новые события, даже вытесненные из буфера")
        PanelType(p.logSearch, "сбой")
        PanelCheck(UI.logEdit.Value == failure "`n" && InStr(p.logScope.Value, "Новых: 304"), "поиск внутри паузы не открывает свежий буфер")
        PanelType(p.logSearch, "контроль")
        PanelClick(p.logLatest)
        PanelCheck(p.logLive.Value && p.logKind.Value = 2 && p.logSearch.Value == "контроль"
            && InStr(UI.logEdit.Value, "последнее событие") && !InStr(UI.logEdit.Value, "Вторая строка")
            && p.logScope.Value = "Показано: 1 из 300", "«К новым» возвращает live, не сбрасывая фильтры")
        copied := A_Clipboard, disk := FileRead(CFG.logFile, "UTF-8")
        PanelType(p.logSearch, "несуществующая строка")
        PanelCheck(!p.logCopy.Enabled && !PanelCopyLogView() && A_Clipboard == copied, "пустой поиск не затирает буфер подсказкой")
        PanelClick(p.logClear)
        PanelCheck(p.logKind.Value = 2 && p.logSearch.Value == "несуществующая строка" && !p.logCopy.Enabled
            && InStr(p.logNote.Value, "run.log остался") && FileRead(CFG.logFile, "UTF-8") == disk
            && FileRead(CFG.iniFile) == ini && !ST.running && ST.inputEpoch = epoch
            , "просмотр и копирование не меняют файл, профиль или состояние ввода")
        PanelClick(p.logReset)
        PanelChooseCombo(p.logKind, 1)
    } finally A_Clipboard := clipboard
}

TestPanelTheme() {
    global CFG, ST, UI
    PanelSelectView("settings")
    p := UI.panel
    PanelCheck(CFG.panelTheme = "dark" && UI.gui.BackColor = PanelPalette("dark").canvas, "без [ui] по умолчанию тёмная тема")
    ini := CFG.iniFile, mode := IniRead(ini, "mode"), keys := IniRead(ini, "keys"), afk := IniRead(ini, "afk")
    before := CFG.Clone(), state := ST.Clone(), window := UI.gui.Hwnd
    for item in [[2, "gray"], [3, "light"], [1, "dark"], [2, "gray"]] {
        theme := item[2]
        PanelChooseCombo(p.themeChoice, item[1])
        PanelCheck(CFG.panelTheme = theme && IniRead(ini, "ui", "theme") = theme
            && UI.gui.BackColor = PanelPalette(theme).canvas && UI.gui.Hwnd = window && p.view = "settings"
            , "тема меняется в текущем окне и сохраняется: " theme)
    }
    for key, value in before.OwnProps() {
        if (key != "panelTheme")
            PanelCheck(CFG.%key% = value, "тема не меняет CFG." key)
    }
    for key, value in state.OwnProps()
        PanelCheck(ST.%key% = value, "тема не меняет ST." key)
    PanelCheck(IniRead(ini, "mode") = mode && IniRead(ini, "keys") = keys && IniRead(ini, "afk") = afk
        , "сохраняется только оформление")
    CFG.iniFile := ini "\несуществующая папка\forma.ini"
    PanelChooseCombo(p.themeChoice, 3)
    PanelCheck(CFG.panelTheme = "light" && InStr(UI.foot.Value, "не записалась")
        && IniRead(ini, "ui", "theme") = "gray", "при ошибке записи тема применяется, но не считается сохранённой")
    CFG.iniFile := ini
    PanelChooseCombo(p.themeChoice, 3)
    PanelCheck(IniRead(ini, "ui", "theme") = "light" && !p.themeWarning, "выбор той же темы повторяет запись")
    UI.gui.Destroy()
    LoadSettings()
    BuildGui()
    ShowGui()
    PanelCheck(UI.gui.BackColor = PanelPalette("light").canvas, "новое окно читает сохранённую тему")
    IniWrite("invalid-theme", ini, "ui", "theme")
    LoadSettings()
    PanelCheck(CFG.panelTheme = "dark" && CFG.dryRun && CFG.botMode = "queue", "неизвестная тема не ломает старый INI")
    PanelSelectView("settings")
    PanelChooseCombo(UI.panel.themeChoice, 2)
}

TestPanelSettings() {
    global CFG, ST, UI
    PanelSelectView("settings")
    p := UI.panel, ini := CFG.iniFile, configText := FileRead(ini)
    combos := 0
    for control in p.views["settings"] {
        if !PanelIsVisible(control)
            continue
        if (control.Type = "DDL" || control.Type = "DropDownList")
            combos += 1
        PanelCheck(control.Type != "CheckBox" && control.Type != "Edit", "в обычных настройках нет переключателей и числовых полей")
    }
    PanelCheck(combos = 3 && p.backgroundChoice.Value = 4 && p.stopChoice.Text = "Свой лимит: 75.5 мин"
        && FileRead(ini) == configText, "три списка не переписывают сохранённый профиль при открытии")
    keys := IniRead(ini, "keys"), mode := IniRead(ini, "mode"), afk := IniRead(ini, "afk"), theme := IniRead(ini, "ui")
    for i in [1, 2, 3, 4, 1] {
        PanelChooseCombo(p.backgroundChoice, i)
        PanelCheck(PanelBackgroundChoice() = i && Number(IniRead(ini, "mode", "bg")) = !!((i - 1) & 1)
            && Number(IniRead(ini, "mode", "smartRestore")) = !!((i - 1) & 2), "обе старые опции отображаются без потерь: " i)
    }
    PanelCheck(IniRead(ini, "mode", "teamSafe") = 1 && IniRead(ini, "mode", "squadAutoLeave") = 1
        && IniRead(ini, "mode", "botMode") = "queue" && IniRead(ini, "afk") == afk, "настройка фона не меняет режим, отряд или лимит")
    mode := IniRead(ini, "mode")
    ST.running := true
    try {
        UpdateUiStatus()
        PanelCheck(!p.backgroundChoice.Enabled && !p.stopChoice.Enabled && p.themeChoice.Enabled && InStr(p.settingsNote.Value, "Остановите сеанс")
            , "во время сеанса меняется только тема")
        before := FileRead(ini)
        PanelChooseCombo(p.stopChoice, 3)
        PanelChooseCombo(p.backgroundChoice, 4)
        SetStopTimerPreset(240) ; Тот же обработчик использует трей.
        PanelCheck(FileRead(ini) == before && !CFG.bgMode && !CFG.smartRestore && CFG.stopAfterMin = 75.5
            && p.stopChoice.Text = "Свой лимит: 75.5 мин" && p.backgroundChoice.Value = 1, "защита от запоздалых событий и изменения из трея")
    } finally {
        ST.running := false
        UpdateUiStatus()
    }
    CFG.iniFile := ini "\несуществующая папка\forma.ini"
    try {
        PanelChooseCombo(p.stopChoice, 2)
        PanelCheck(CFG.stopAfterMin = 30 && InStr(UI.foot.Value, "не полностью сохранена") && IniRead(ini, "afk", "stopAfterMin") = "75.5"
            , "ошибка записи не выдаётся за сохранение")
    } finally CFG.iniFile := ini
    PanelChooseCombo(p.stopChoice, 3)
    PanelCheck(CFG.stopAfterMin = 60 && IniRead(ini, "afk", "stopAfterMin") = "60" && !p.settingsWarning
        && IniRead(ini, "mode") == mode && IniRead(ini, "keys") == keys && IniRead(ini, "ui") == theme
        && IniRead(ini, "afk", "matchMaxMin") = 17 && IniRead(ini, "afk", "maxRounds") = 7 && IniRead(ini, "afk", "squadGraceSec") = 43
        , "пресет пишет только свой ключ и не трогает другие лимиты")

    PanelSelectAdvanced()
    PanelClick(UI.btnAfk)
    d := UI.afk
    PanelCheck(d.tabs.Value = 1 && UI.edStopMin.Value = 60 && UI.cbTeam.Value && UI.cbSquad.Value
        && PanelIsVisible(d.save[1]) && !PanelIsVisible(d.save[2]) && !PanelIsVisible(d.save[3])
        && PanelIsVisible(UI.edMatchMin) && !PanelIsVisible(UI.ddPerf) && !PanelIsVisible(UI.edPlayX), "у каждой вкладки своя кнопка сохранения")
    PanelSwitchAfk(2)
    PanelCheck(PanelIsVisible(UI.ddPerf) && !PanelIsVisible(UI.edMatchMin) && PanelIsVisible(d.save[2]), "отдельная вкладка окна и ЦП")
    PanelChooseCombo(UI.ddPerf, 3)
    PanelSwitchAfk(3)
    PanelCheck(PanelIsVisible(UI.edPlayX) && !PanelIsVisible(UI.ddPerf) && UI.ddResPreset.Value = 5
        && UI.edPlayX.Value = Round(0.13753 * 1600), "нештатная база координат не подменяется Full HD")
    PanelType(UI.edPlayX, "?") ; Ошибочный скрытый черновик не мешает сохранению другой вкладки.
    PanelSwitchAfk(1)
    before := FileRead(ini), coords := IniRead(ini, "coords"), prof := CFG.perfProfile
    UI.edLobbySec.Value := "46", UI.edMatchMin.Value := "?"
    PanelClick(d.save[1])
    PanelCheck(CFG.matchMaxMin = 17 && CFG.lobbyDelaySec = 25 && FileRead(ini) == before && InStr(d.notice[1].Value, "число")
        , "нечисловой лимит оставляет профиль неизменным")
    UI.edMatchMin.Value := "17,25", UI.edStopMin.Value := "99.5", UI.edMaxRounds.Value := "999"
    UI.edMmRec.Value := "?"
    PanelClick(d.save[1])
    PanelCheck(FileRead(ini) == before && InStr(d.notice[1].Value, "ошибки очереди"), "ошибочный таймер восстановления не заменяется нулём")
    UI.edMmRec.Value := "45"
    PanelClick(UI.cbTeam)
    PanelClick(UI.cbSquad)
    PanelCheck(CFG.teamSafe && CFG.squadAutoLeave && FileRead(ini) == before, "флаги отряда применяются только при сохранении")
    ST.running := true
    try {
        UpdateUiStatus()
        PanelCheck(!OnSaveAfkSettings(1) && !d.save[1].Enabled && !UI.edStopMin.Enabled && FileRead(ini) == before
            && InStr(d.notice[1].Value, "Остановите сеанс"), "подробные настройки защищены во время сеанса")
    } finally {
        ST.running := false
        UpdateUiStatus()
    }
    PanelClick(d.save[1])
    PanelCheck(InStr(d.notice[1].Value, "сохранены") && !CFG.teamSafe && !CFG.squadAutoLeave
        && IniRead(ini, "mode", "teamSafe") = 0 && IniRead(ini, "mode", "squadAutoLeave") = 0
        , "настройки матчей сохранены в прежних разделах [mode] и [afk]")
    for i, key in ["matchMaxMin", "lobbyDelaySec", "stopAfterMin", "maxRounds", "mmRecoverSec"] {
        value := [17.25, 46, 99.5, 500, 90][i]
        PanelCheck(CFG.%key% = value && Number(IniRead(ini, "afk", key)) = value, "сохранён лимит " key)
    }
    PanelCheck(CFG.coordRefW = 1600 && CFG.coordRefH = 900 && CFG.playNormX = 0.13753 && IniRead(ini, "coords") == coords
        && UI.edPlayX.Value = "?" && CFG.perfProfile = prof && UI.ddPerf.Value = 3
        && IniRead(ini, "legacy", "keep") = "не менять" && IniRead(ini, "keys") == keys && IniRead(ini, "ui") == theme
        , "неактивные вкладки и их черновики не переписаны")
    HideAfkSettings()
    PanelSelectView("settings")
    PanelCheck(p.stopChoice.Text = "Свой лимит: 99.5 мин", "точный лимит из диалога отображается на обычной странице")
}

TestPanelSettingFinder() {
    global CFG, ST, UI
    PanelSelectView("settings")
    p := UI.panel, d := p.settingFinder, ini := FileRead(CFG.iniFile)
    epoch := ST.inputEpoch, capture := ST.captureSeq, log := FileRead(CFG.logFile, "UTF-8")
    PanelPress(p.settingsFind, 0x20)
    PanelCheck(p.view = "settingSearch" && p.heading.Value = "Поиск настроек" && d.query.Focused
        && d.matches.Length = 10 && d.list.Value = 1 && !d.reset.Enabled && PanelIsVisible(UI.btnEmergency)
        && !PanelIsVisible(p.themeChoice) && !PanelIsVisible(p.advancedLink), "пустой поиск показывает только каталог и сохраняет аварийный стоп")
    CheckPanelPageBounds()
    openId := DllCall("user32\GetDlgCtrlID", "Ptr", d.open.Hwnd, "Int")
    PanelCheck(SendMessage(0x400, 0, 0, , "ahk_id " UI.gui.Hwnd) = (0x534B << 16 | openId), "Enter привязан к открытию только на странице поиска")
    PanelType(d.query, "Ctrl+Alt+Q")
    PanelCheck(!d.matches.Length && !d.list.Value && !d.open.Enabled && d.count.Value = "Ничего не найдено"
        && InStr(d.hint.Value, "Попробуйте"), "запрос не является командой или хоткеем")
    PanelClick(d.reset)
    PanelCheck(d.query.Value == "" && d.query.Focused && d.matches.Length = 10 && d.open.Enabled, "сброс выводит все разделы")
    PanelPress(d.list, 0x28) ; VK_DOWN в нативном списке
    PanelCheck(d.list.Value = 2 && InStr(d.hint.Value, "интервалы"), "стрелки выбирают результат и показывают его описание")
    PanelType(d.query, " `tАВТОСТОП  ")
    PanelCheck(d.matches.Length = 2 && d.matches[1].id = "stop" && d.matches[2].id = "match" && d.list.Value = 1
        , "совпадение в названии выше совпадения в пояснении; пробелы и регистр не мешают")
    d.query.Focus()
    PostMessage(0x100, 0x0D, 0x1C0001, d.query) ; Enter через диспетчер диалога, без глобального нажатия.
    PostMessage(0x101, 0x0D, 0xC01C0001, d.query)
    Sleep(90)
    PanelCheck(p.view = "settings", "Enter открывает выбранную настройку, сейчас: " p.view)
    PanelCheck(p.stopChoice.Focused, "Enter фокусирует список автостопа")
    ; AHK при -Default возвращает IDOK. Это не кнопка поиска и не действие FORMA.
    PanelCheck((SendMessage(0x400, 0, 0, , "ahk_id " UI.gui.Hwnd) & 0xFFFF) != openId
        , "скрытая кнопка поиска больше не является действием Enter")
    PanelClick(p.settingsFind)
    PanelCheck(d.query.Value == " `tАВТОСТОП  " && d.query.Focused, "возврат сохраняет запрос без записи в профиль")
    PanelClick(d.back)
    PanelCheck(p.view = "settings" && p.settingsFind.Focused, "назад возвращает фокус к кнопке поиска")
    PanelClick(p.advancedLink)
    PanelClick(p.advancedFind)
    PanelClick(d.back)
    PanelCheck(p.view = "advanced" && p.advancedFind.Focused, "из дополнительных настроек возвращается туда же")
    PanelClick(p.advancedFind)
    PanelType(d.query, "ЦП   ПРОФИЛЬ")
    PanelCheck(d.matches.Length = 1 && d.matches[1].id = "window" && !UI.afk.open, "все слова ищутся в любом порядке без открытия диалога")

    ; Каждое направление открывается существующим обработчиком, не применяя настройки.
    for spec in [["фоновые клавиши", "background", 0], ["серая тема", "theme", 0]
        , ["отряд", "match", 1], ["cpu", "window", 2], ["разрешение кнопок", "coords", 0]
        , ["напоминание монетах", "xp", 1], ["повтор macro.txt", "route", 2], ["ВЕБХУК", "discord", 3]
        , ["сочетание", "keys", 0]] {
        if (p.view != "settingSearch") {
            PanelSelectView("settings")
            PanelClick(p.settingsFind)
        }
        PanelType(d.query, spec[1])
        PanelCheck(d.matches.Length && d.matches[1].id = spec[2], "найден раздел: " spec[1])
        if (spec[2] = "coords") {
            id := DllCall("user32\GetDlgCtrlID", "Ptr", d.list.Hwnd, "Int")
            PostMessage(0x111, 0x20000 | id, d.list.Hwnd, , "ahk_id " UI.gui.Hwnd) ; LBN_DBLCLK
            Sleep(60)
        } else
            PanelClick(d.open)
        switch spec[2] {
            case "background", "theme":
                target := spec[2] = "theme" ? p.themeChoice : p.backgroundChoice
                PanelCheck(p.view = "settings" && target.Focused, "переход фокусирует нужный список")
            case "match", "window":
                PanelCheck(PanelIsVisible(UI.afkGui) && UI.afk.tabs.Value = spec[3], "открывается нужная вкладка AFK: " spec[1])
                HideAfkSettings()
            case "coords":
                PanelCheck(p.view = "coords" && PanelIsVisible(p.coordPick) && !UI.afk.open, "поиск ведёт к предпросмотру, не начинает выбор точки")
            case "xp", "route", "discord":
                PanelCheck(PanelIsVisible(UI.extGui) && UI.extra.tabs.Value = spec[3], "открывается нужная вкладка инструментов: " spec[1])
                HideExtraSettings()
            case "keys":
                PanelCheck(PanelIsVisible(UI.keyGui), "сочетание ведёт к редактору клавиш")
                HideKeySettings()
        }
    }
    ST.running := true
    try {
        PanelType(d.query, "автостоп")
        PanelClick(d.open)
        PanelCheck(p.view = "settings" && !p.stopChoice.Enabled && !p.backgroundChoice.Enabled && p.themeChoice.Enabled
            && ST.running && InStr(p.settingsNote.Value, "Остановите сеанс"), "переход не обходит блокировку настроек в сеансе")
    } finally {
        ST.running := false
        UpdateUiStatus()
    }
    PanelCheck(FileRead(CFG.iniFile) == ini && FileRead(CFG.logFile, "UTF-8") == log && !ST.macroRec && !ST.macroRecordAt
        && ST.inputEpoch = epoch && ST.captureSeq = capture && !UI.hkKeys.Length, "поиск не меняет профиль, журнал, хоткеи, состояние ввода и захват")
}

PanelSwitchAfk(page) {
    global UI
    UI.afkTabs.Value := page
    OnAfkTabChange() ; Программная установка Value не посылает событие нативной вкладки.
}

TestPanelAfkIsolation() {
    global CFG, ST, UI
    ini := CFG.iniFile, original := CFG.Clone(), epoch := ST.inputEpoch
    PanelSelectAdvanced()
    PanelClick(UI.btnAfk)
    d := UI.afk, missing := "<missing>", afkBefore := Map(), sections := Map()
    for name in ["matchMaxMin", "lobbyDelaySec", "maxRounds", "endAction", "finishMatch", "mmRecoverSec", "macroInQueue"]
        afkBefore[name] := IniRead(ini, "afk", name, missing)
    for name in ["coords", "keys", "ui", "xp", "webhook", "stats", "legacy"]
        sections[name] := IniRead(ini, name, , missing)
    PanelType(UI.edMatchMin, "?")
    PanelType(UI.edLobbySec, "22")
    PanelClick(d.save[1])
    PanelCheck(InStr(d.notice[1].Value, "Введите число"), "сообщение проверки остаётся у лимитов")
    PanelClick(UI.btnWindow)
    PanelCheck(d.tabs.Value = 2 && UI.edMatchMin.Value = "?" && UI.edLobbySec.Value = "22"
        && PanelIsVisible(d.save[2]) && !PanelIsVisible(d.save[1]) && !PanelIsVisible(d.save[3])
        , "прямой вход меняет вкладку, но не перезаписывает существующие черновики")
    PanelChooseCombo(UI.ddSleepAct, 3)
    before := FileRead(ini)
    PanelCheck(!OnSaveAfkSettings(1) && FileRead(ini) == before, "запоздалая кнопка с другой вкладки ничего не пишет")
    SetPerfPreset("balanced") ; Тот же игровой профиль, что выбирается из трея, без перезаписи остальных полей.
    PanelCheck(UI.ddPerf.Value = 2 && UI.ddSleepAct.Value = 3 && UI.edMatchMin.Value = "?"
        && CFG.sleepAction = original.sleepAction && IniRead(ini, "mode", "perfProfile") = "balanced"
        && IniRead(ini, "afk", "sleepAction", missing) != "wait", "пресет ЦП меняет только свой ключ и сохраняет чужие черновики")
    PanelChooseCombo(UI.ddPerf, 3)
    before := FileRead(ini)
    ST.macroRecordAt := A_TickCount + 60000 ; Только состояние, не таймер и не запись ввода.
    try {
        UpdateUiStatus()
        PanelCheck(!d.save[2].Enabled && !UI.ddPerf.Enabled && !OnSaveAfkSettings(2) && FileRead(ini) == before
            , "нельзя применить вкладку во время отсчёта записи маршрута")
    } finally {
        ST.macroRecordAt := 0
        UpdateUiStatus()
    }
    CFG.iniFile := ini "\не существующий каталог\forma.ini"
    try {
        PanelClick(d.save[2])
        PanelCheck(CFG.perfProfile = "low_cpu" && CFG.loopMs = 150 && CFG.sleepAction = "wait"
            && InStr(d.notice[2].Value, "не полностью сохранено") && FileRead(ini) == before
            , "ошибка записи не выдаётся за сохранение и не портит прежний профиль")
    } finally CFG.iniFile := ini
    PanelClick(d.save[2])
    PanelCheck(InStr(d.notice[2].Value, "сохранены") && IniRead(ini, "mode", "perfProfile") = "low_cpu"
        && IniRead(ini, "afk", "sleepAction") = "wait" && !UI.panel.settingsWarning
        , "профиль можно дописать после восстановления доступа")
    PanelSwitchAfk(1)
    PanelCheck(UI.edMatchMin.Value = "?" && UI.edLobbySec.Value = "22" && InStr(d.notice[1].Value, "Введите число")
        , "валидная вкладка сохранилась независимо от ошибки на скрытой вкладке")
    SetStopTimerPreset(original.stopAfterMin)
    PanelCheck(UI.edMatchMin.Value = "?" && UI.edLobbySec.Value = "22" && Number(UI.edStopMin.Value) = original.stopAfterMin
        , "пресет автостопа обновляет ровно свой черновик")
    for key, value in afkBefore
        PanelCheck(IniRead(ini, "afk", key, missing) == value, "настройка окна не пишет чужой ключ [afk] " key)
    for section, value in sections
        PanelCheck(IniRead(ini, section, , missing) == value, "настройка окна не пишет раздел [" section "]")
    PanelCheck(!ST.running && !ST.pickActive && ST.inputEpoch = epoch && CFG.matchMaxMin = original.matchMaxMin
        && CFG.lobbyDelaySec = original.lobbyDelaySec && CFG.botMode = original.botMode, "сохранение окна не меняет сеанс или лимиты")
    HideAfkSettings()
    ShowAfkSettings(1)
    PanelCheck(Number(UI.edMatchMin.Value) = original.matchMaxMin && Number(UI.edLobbySec.Value) = original.lobbyDelaySec
        , "при новом открытии загружаются сохранённые поля, а не отброшенный черновик")
    HideAfkSettings()
}

CheckPanelCoordPoints(w, h) {
    global CFG, UI
    for i, point in [[CFG.playNormX, CFG.playNormY], [CFG.optNormX, CFG.optNormY], [CFG.leaveNormX, CFG.leaveNormY]]
        PanelCheck(UI.panel.coordValues[i].Value == Round(point[1] * w) "  /  " Round(point[2] * h)
            , "точка " i " для " w " × " h)
}

TestPanelCoordinates() {
    global CFG, ST, UI
    PanelSelectCoords()
    p := UI.panel, ini := FileRead(CFG.iniFile), log := FileRead(CFG.logFile, "UTF-8"), before := CFG.Clone()
    PanelCheck(p.coordPick.Value = 1 && InStr(p.coordHint.Value, "Окно Fortnite не найдено · база профиля")
        && InStr(p.coordHint.Value, "1600 × 900"), "автоматический размер с явным переходом на базу без окна")
    CheckPanelCoordPoints(1600, 900)
    for item in [[2, CFG.coordRefW, CFG.coordRefH], [3, 1920, 1080], [4, 2560, 1440], [5, 3840, 2160]
        , [6, A_ScreenWidth, A_ScreenHeight]] {
        PanelChooseCombo(p.coordPick, item[1])
        PanelCheck(InStr(p.coordHint.Value, item[2] " × " item[3]) && !PanelIsVisible(p.coordSize), "фиксированный размер " item[1])
        CheckPanelCoordPoints(item[2], item[3])
    }
    p.windowAt := 0
    UpdateUiStatus()
    PanelCheck(!p.windowAt, "фиксированный размер не ищет окно")
    PanelChooseCombo(p.coordPick, 7)
    PanelCheck(PanelIsVisible(p.coordSize) && PanelIsVisible(p.coordSizeLabel) && InStr(p.coordHint.Value, "База профиля")
        && InStr(p.coordNote.Value, "Введите"), "свой размер показывает поле и подсказку")
    CheckPanelPageBounds()
    for value in ["1280x720", " 1920 X 1080 ", "3840 × 2160", "1600 х 900"] {
        size := PanelParseCoordSize(value)
        PanelType(p.coordSize, value)
        PanelCheck(p.coordSize.Value == value && InStr(p.coordHint.Value, "Введённый размер: " size.w " × " size.h)
            && !InStr(p.coordNote.Value, "Введите"), "свой размер пересчитывается без кнопки: " value)
        CheckPanelCoordPoints(size.w, size.h)
    }
    for value in ["", "0x900", "-1x900", "1.5x900", "900", "20000x900", "1600x900 тест"] {
        PanelType(p.coordSize, value)
        PanelCheck(InStr(p.coordNote.Value, "Введите") && p.coordPick.Value = 7 && p.coordHint.Value = "Последний расчёт: 1600 × 900"
            , "неверный размер не меняет предыдущий расчёт: " value)
        CheckPanelCoordPoints(1600, 900)
    }
    PanelType(p.coordSize, "1600 × 900")
    PanelChooseCombo(p.coordPick, 6)
    PanelCheck(InStr(p.coordHint.Value, A_ScreenWidth " × " A_ScreenHeight) && !PanelIsVisible(p.coordSize), "размер основного экрана")
    PanelChooseCombo(p.coordPick, 7)
    PanelCheck(p.coordSize.Value = "1600 × 900" && InStr(p.coordHint.Value, "Введённый размер"), "свой размер остаётся в поле")
    for key, value in before.OwnProps()
        PanelCheck(CFG.%key% == value, "предпросмотр не меняет CFG." key)
    PanelCheck(FileRead(CFG.iniFile) == ini && FileRead(CFG.logFile, "UTF-8") == log && !ST.hwnd && !ST.captureSeq
        , "предпросмотр не сохраняет профиль, не захватывает игру и не пишет журнал")
    PanelChooseCombo(p.coordPick, 1)
}

WaitForCoordHint(expected) {
    global UI
    deadline := A_TickCount + 4000
    while (UI.panel.coordHint.Value != expected && A_TickCount < deadline)
        Sleep(25) ; Ждём штатное обновление, не вызываем обработчик напрямую.
    PanelCheck(UI.panel.coordHint.Value = expected, "ожидали «" expected "», получили «" UI.panel.coordHint.Value "»")
}

TestPanelLiveCoords() {
    global CFG, ST, UI
    p := UI.panel, prevTitle := CFG.winTitle, pid := 0, title := "FORMA — размер клиента (тест) " ProcessExist()
    ini := FileRead(CFG.iniFile), log := FileRead(CFG.logFile, "UTF-8"), before := ST.Clone()
    noWindow := "Окно Fortnite не найдено · база профиля: " CFG.coordRefW " × " CFG.coordRefH
    try {
        CFG.winTitle := title " ahk_class AutoHotkeyGUI"
        PanelSelectCoords()
        PanelCheck(p.coordHint.Value = noWindow, "до появления окна используется точная база INI")
        SetTimer(UpdateUiStatus, 400)
        Run('"' A_AhkPath '" /ErrorStdOut=UTF-8 "' A_ScriptFullPath '" --window-fixture "' title '"', , , &pid)
        game := WinWait("ahk_class AutoHotkeyGUI ahk_pid " pid, , 5)
        PanelCheck(game, "окно для предпросмотра запущено")
        win := "ahk_id " game, prefix := "Размер окна Fortnite: "
        WinGetClientPos(, , &w, &h, win)
        WaitForCoordHint(prefix w " × " h)
        CheckPanelCoordPoints(w, h)
        WinGetPos(, , &ow, &oh, win)
        PanelCheck(DllCall("user32\SetWindowPos", "Ptr", game, "Ptr", 0, "Int", 0, "Int", 0
            , "Int", ow + 96, "Int", oh + 72, "UInt", 0x16, "Int"), "изменили размер тестового окна без активации")
        WinGetClientPos(, , &rw, &rh, win)
        PanelCheck(rw != w && rh != h, "размер клиента действительно изменился")
        WaitForCoordHint(prefix rw " × " rh)
        CheckPanelCoordPoints(rw, rh)
        PanelCheck(!WinActive(win), "предпросмотр не активирует тестовое окно")
        WinMinimize(win)
        WaitForCoordHint("Окно свёрнуто · база профиля: " CFG.coordRefW " × " CFG.coordRefH)
        CheckPanelCoordPoints(CFG.coordRefW, CFG.coordRefH)
        DllCall("user32\ShowWindow", "Ptr", game, "Int", 4) ; SW_SHOWNOACTIVATE
        WaitForCoordHint(prefix rw " × " rh)
        CheckPanelCoordPoints(rw, rh)
        ProcessClose(pid)
        PanelCheck(!ProcessWaitClose(pid, 4), "тестовое окно закрыто")
        pid := 0
        WaitForCoordHint(noWindow)
        CheckPanelCoordPoints(CFG.coordRefW, CFG.coordRefH)
        HideGui()
        p.windowAt := 0
        UpdateUiStatus()
        PanelCheck(!p.windowAt, "скрытый предпросмотр не ищет окно")
        ShowGui()
        PanelCheck(p.view = "coords" && p.windowAt && p.coordHint.Value = noWindow, "возврат на страницу обновляет размер")
        PanelClick(p.backAdvanced)
        p.windowAt := 0
        UpdateUiStatus()
        PanelCheck(!p.windowAt && !PanelIsVisible(p.coordPick), "страница задач не обновляет скрытый предпросмотр")
        for key in ["hwnd", "cloudTarget", "captureSeq", "lastShot", "capHistory", "capSlowN", "capNoPrintT", "dryPair", "inputEpoch", "startGeneration"]
            PanelCheck(ST.%key% == before.%key%, "автоматический размер не меняет ST." key)
        PanelCheck(!ST.running && !ST.held.Count && FileRead(CFG.iniFile) == ini && FileRead(CFG.logFile, "UTF-8") == log
            , "автоматический размер не захватывает кадры, не пишет журнал и не меняет профиль или ввод")
    } finally {
        SetTimer(UpdateUiStatus, 0)
        CFG.winTitle := prevTitle, p.windowAt := 0
        if pid
            try ProcessClose(pid)
        if !UI.visible
            ShowGui()
        UpdateUiStatus()
    }
}

TestPanelCoordEditor() {
    global CFG, ST, UI
    PanelSelectCoords()
    p := UI.panel, ini := FileRead(CFG.iniFile), point := CFG.playNormX, w := CFG.coordRefW, h := CFG.coordRefH
    PanelChooseCombo(p.coordPick, 2)
    ST.running := true
    try {
        UpdateUiStatus()
        PanelCheck(!p.editCoords.Enabled && PanelIsVisible(p.coordValues[1]) && InStr(p.coordEditHint.Value, "остановите сеанс")
            , "при работающем сеансе предпросмотр остаётся, редактор заблокирован")
    } finally {
        ST.running := false
        UpdateUiStatus()
    }
    PanelClick(p.editCoords)
    d := UI.afk
    PanelCheck(PanelIsVisible(UI.afkGui) && UI.afkTabs.Value = 3 && PanelIsVisible(UI.edPlayX) && !PanelIsVisible(UI.edMatchMin)
        && UI.ddResPreset.Value = 5 && Number(UI.edPlayX.Value) = Round(point * w), "редактор открыт на точной базе профиля")
    PanelCheck(d.coordSize.Value = "База черновика: " w " × " h, "точный размер виден в редакторе")
    PanelType(UI.edPlayX, "?")
    PanelChooseCombo(UI.ddResPreset, 2)
    PanelCheck(UI.ddResPreset.Value = 5 && UI.edPlayX.Value = "?" && !OnSaveAfkSettings(3) && FileRead(CFG.iniFile) == ini
        && InStr(d.notice[3].Value, "число"), "при ошибке не меняются черновик, база расчёта и настройки")
    PanelType(UI.edPlayX, Round(point * w))
    PanelChooseCombo(UI.ddResPreset, 4)
    PanelCheck(InStr(d.notice[3].Value, "Используется база профиля") && ReadAfkCoordDraft().w = w
        , "размер отсутствующего окна не подменяет базу молча")
    StartCoordPick("play")
    pick := d.pick
    PanelCheck(ST.pickActive && pick && !d.save[3].Enabled && PanelIsVisible(d.cancelPick), "отсчёт можно отменить, сохранение временно недоступно")
    PanelSwitchAfk(1)
    CoordPickTick(pick) ; Запоздалый таймер не читает мышь после смены вкладки.
    PanelCheck(!ST.pickActive && !d.pick && !pick.timer && FileRead(CFG.iniFile) == ini, "смена вкладки отменяет выбор точки")
    PanelSwitchAfk(3)
    PanelCheck(ReadAfkCoordDraft().playNormX = point && d.save[3].Enabled && !PanelIsVisible(d.cancelPick), "отмена сохраняет прежний черновик")
    PanelChooseCombo(UI.ddResPreset, 2)
    PanelCheck(Number(UI.edPlayX.Value) = Round(point * 2560) && ReadAfkCoordDraft().playNormX = point && CFG.coordRefW = w
        , "смена базы не округляет нормированную точку и не применяется сразу")
    OnResetCoords()
    UpdateUiStatus()
    PanelCheck(Number(UI.edPlayX.Value) = Round(0.1365 * 2560) && FileRead(CFG.iniFile) == ini && CFG.playNormX = point
        , "сброс меняет только черновик")
    CheckPanelCoordPoints(w, h)
    HideAfkSettings()
    PanelClick(p.editCoords)
    PanelCheck(UI.afkTabs.Value = 3 && UI.ddResPreset.Value = 5 && Number(UI.edPlayX.Value) = Round(point * w)
        , "закрытие выбрасывает черновик без изменения точек")
    PanelChooseCombo(UI.ddResPreset, 3)
    playY := CFG.playNormY, changedY := 1234
    UI.edPlayY.Value := changedY
    afk := IniRead(CFG.iniFile, "afk"), mode := IniRead(CFG.iniFile, "mode")
    PanelSwitchAfk(1)
    PanelType(UI.edStopMin, "?")
    PanelSwitchAfk(3)
    PanelClick(d.save[3])
    PanelCheck(CFG.coordRefW = 3840 && CFG.coordRefH = 2160 && CFG.playNormX = point && CFG.playNormY = Round(changedY / 2160, 5)
        && Number(IniRead(CFG.iniFile, "coords", "coordRefW")) = 3840 && IniRead(CFG.iniFile, "coords", "playNormX") == "0.13753"
        && Number(IniRead(CFG.iniFile, "coords", "playNormY")) = CFG.playNormY && UI.edStopMin.Value = "?"
        && IniRead(CFG.iniFile, "afk") == afk && IniRead(CFG.iniFile, "mode") == mode, "сохранение применяет только базу и точки из [coords]")
    CheckPanelCoordPoints(3840, 2160)
    ; Возвращаем профиль перед остальными тестами.
    CFG.coordRefW := w, CFG.coordRefH := h, CFG.playNormY := playY
    PanelCheck(SaveSettings(), "восстановлен профиль теста")
    HideAfkSettings()
    PanelChooseCombo(p.coordPick, 1)
}

PanelOpenExtra(page := 0) {
    global UI
    PanelSelectAdvanced()
    PanelClick(UI.btnExt)
    d := UI.extra
    PanelCheck(d.open && PanelIsVisible(d.gui), "открыто окно XP, маршрута и Discord")
    if page {
        d.tabs.Value := page
        RefreshExtraSettings()
    }
    return d
}

TestPanelExtraXp() {
    global CFG, ST
    ini := CFG.iniFile, before := FileRead(ini), log := FileRead(CFG.logFile, "UTF-8"), epoch := ST.inputEpoch
    d := PanelOpenExtra()
    PanelCheck(d.tabs.Value = 2 && PanelIsVisible(d.record) && !PanelIsVisible(d.xpAction) && !PanelIsVisible(d.whUrl)
        && FileRead(ini) == before && FileRead(CFG.logFile, "UTF-8") == log, "для очереди открывается маршрут, без записи и побочных действий")
    PanelPress(d.tabs, 0x25) ; Стрелка влево на вкладках.
    PanelCheck(d.tabs.Value = 1 && d.save.Text = "Сохранить AFK XP" && PanelIsVisible(d.xpAction)
        && !PanelIsVisible(d.record) && !PanelIsVisible(d.whUrl), "клавиатура открывает ровно одну задачу")
    interval := d.xpEdits["xpActionSec"], coin := d.xpEdits["coinRemindMin"]
    PanelCheck(d.xpAction.Value = 3 && !PanelIsVisible(interval) && PanelIsVisible(d.xpHint)
        && Number(interval.Value) = 41 && Number(coin.Value) = 2.75, "удержанию ЛКМ не нужен интервал, точные значения сохранены")
    PanelChooseCombo(d.xpAction, 4)
    PanelCheck(PanelIsVisible(interval) && !PanelIsVisible(d.xpHint), "для периодического действия интервал появляется")
    PanelType(interval, "91")
    PanelChooseCombo(d.xpAction, 5)
    PanelCheck(!PanelIsVisible(interval) && InStr(d.xpHint.Value, "по таймеру нет"), "режим только камеры скрывает интервал")
    d.tabs.Value := 3
    RefreshExtraSettings()
    PanelType(d.whUrl, "несохранённый неверный адрес")
    d.tabs.Value := 1
    RefreshExtraSettings()
    PanelType(d.xpEdits["xpNudgeSec"], "?")
    PanelClick(d.save)
    PanelCheck(InStr(d.notice.Value, "Введите число") && CFG.xpAction = "hold_lmb" && FileRead(ini) == before
        , "неверное число не применяет ни одно поле вкладки")
    PanelType(d.xpEdits["xpNudgeSec"], "89")
    PanelType(coin, "3,75")
    ST.running := true
    try {
        OnSaveExtraSettings() ; Запоздалое событие, до следующего тика статуса.
        PanelCheck(!d.save.Enabled && FileRead(ini) == before && CFG.xpAction = "hold_lmb"
            && InStr(d.notice.Value, "Остановите"), "AFK XP не меняет действие во время сеанса")
    } finally {
        ST.running := false
        UpdateUiStatus()
    }
    afk := IniRead(ini, "afk"), wh := IniRead(ini, "webhook"), mode := IniRead(ini, "mode"), uiState := IniRead(ini, "ui")
    PanelClick(d.save)
    PanelCheck(CFG.xpAction = "nudge_only" && CFG.xpActionSec = 41 && CFG.xpNudgeSec = 89 && CFG.coinRemindMin = 3.75
        && IniRead(ini, "xp", "xpAction") = "nudge_only" && Number(IniRead(ini, "xp", "xpActionSec")) = 41
        && Number(IniRead(ini, "xp", "coinRemindMin")) = 3.75 && InStr(d.notice.Value, "сохранены")
        , "AFK XP сохраняется со старым скрытым интервалом")
    PanelCheck(IniRead(ini, "afk") == afk && IniRead(ini, "webhook") == wh && IniRead(ini, "mode") == mode
        && IniRead(ini, "ui") == uiState && CFG.webhookUrl = "" && ST.inputEpoch = epoch && !ST.captureSeq && !ST.held.Count
        , "сохранение AFK XP не касается других вкладок и не отправляет ввод")
    d.tabs.Value := 3
    RefreshExtraSettings()
    PanelCheck(d.whUrl.Value = "несохранённый неверный адрес", "сохранение соседней вкладки не теряет черновик")
    HideExtraSettings()
    PanelCheck(!d.open && !PanelIsVisible(d.gui) && d.whUrl.Value = "", "закрытие убирает несохранённый адрес из формы")
}

TestPanelExtraRoute() {
    global CFG, ST, UI
    path := CFG.macroFile, payload := "# FORMA-MACRO v1`n20|mv|1|0`n"
    FileAppend(payload, path, "UTF-8")
    PanelCheck(MacroLoad() = 1, "маршрут из тестового файла загружен")
    ini := CFG.iniFile, before := FileRead(ini), epoch := ST.inputEpoch, gen := ST.startGeneration
    d := PanelOpenExtra(2)
    PanelCheck(d.routeTitle.Value = "Маршрут загружен · шагов: 1" && d.record.Text = "Записать маршрут…"
        && d.record.Enabled && PanelIsVisible(d.deleteRoute), "у готового маршрута виден его статус и одна кнопка записи")
    d.routeQueue.Value := 1
    ST.running := true
    try {
        OnExtraRouteAction() ; Нажатие пришло под старой подписью «Записать маршрут».
        PanelCheck(!ST.macroRecordAt && !ST.macroRec && !d.record.Enabled && !d.save.Enabled, "не начинаем запись во время сеанса")
        OnClearMacro()
        OnSaveExtraSettings()
        PanelCheck(FileRead(path, "UTF-8") == payload && FileRead(ini) == before, "запись, удаление и сохранение закрыты во время сеанса")
    } finally {
        ST.running := false
        UpdateUiStatus()
    }
    try {
        PanelClick(d.record)
        PanelCheck(ST.macroRecordAt > A_TickCount && !ST.macroRec && d.record.Text = "Отменить отсчёт"
            && !PanelIsVisible(d.deleteRoute) && !d.save.Enabled, "при отсчёте остаётся только отмена, без удаления или сохранения")
        ST.macroRecordAt := A_TickCount + 750 ; Последняя секунда тоже считается отсчётом.
        UpdateUiStatus()
        PanelCheck(d.routeTitle.Value = "Запись через 1 с" && d.record.Text = "Отменить отсчёт", "кнопка не меняется до конца последней секунды")
        OnStart()
        PanelCheck(!ST.running && !ST.startWorkers && ST.startGeneration = gen && ST.macroRecordAt, "хоткей старта ничего не запускает во время отсчёта")
        PanelClick(d.record)
        MacroRecCountdownTick()
        PanelCheck(!ST.macroRec && !ST.macroRecordAt && ST.macroEvents.Length = 1 && FileRead(path, "UTF-8") == payload
            && InStr(d.notice.Value, "Отсчёт отменён"), "отмена в конце отсчёта не трогает файл и не запускает запись")
        PanelClick(d.record)
        OnStop("Esc")
        PanelCheck(!ST.macroRecordAt && !ST.macroRec && FileRead(path, "UTF-8") == payload
            && PanelIsVisible(UI.btnEmergency), "тот же отсчёт можно отменить аварийным Esc")
        ; Сымитируем начало без чтения клавиатуры и мыши: запоздалая «Отмена» не должна ничего сохранять.
        ST.macroRec := true, ST.macroEvents := [], d.routeAction := "cancel"
        OnExtraRouteAction()
        PanelCheck(ST.macroRec && d.record.Text = "Завершить запись", "устаревшая кнопка не завершает уже начавшуюся запись")
        PanelClick(d.record)
        PanelCheck(!ST.macroRec && ST.macroEvents.Length = 1 && InStr(d.notice.Value, "Файл не изменён")
            && FileRead(path, "UTF-8") == payload && d.routeQueue.Value = 1, "пустая запись сохраняет прежний маршрут и черновик повтора")
    } finally {
        SetTimer(MacroRecCountdownTick, 0)
        SetTimer(MacroRecSampleTick, 0)
        ST.macroRec := false, ST.macroRecordAt := 0
    }
    xp := IniRead(ini, "xp"), wh := IniRead(ini, "webhook")
    PanelClick(d.save)
    PanelCheck(CFG.macroInQueue && IniRead(ini, "afk", "macroInQueue") = 1 && IniRead(ini, "xp") == xp
        && IniRead(ini, "webhook") == wh && ST.inputEpoch = epoch, "сохранение повтора меняет только свой ключ")
    PanelClickConfirm(d.deleteRoute, "FORMA — удалить маршрут", 7) ; IDNO
    PanelCheck(FileRead(path, "UTF-8") == payload && ST.macroEvents.Length = 1, "удаление маршрута можно отменить")
    PanelClickConfirm(d.deleteRoute, "FORMA — удалить маршрут", 6) ; IDYES
    PanelCheck(!FileExist(path) && !ST.macroEvents.Length && !PanelIsVisible(d.deleteRoute) && CFG.macroInQueue
        && d.routeTitle.Value = "Маршрута пока нет", "подтверждённое удаление не меняет настройку повтора")
    d.routeQueue.Value := 0
    PanelClick(d.save)
    HideExtraSettings()
}

PanelQueueWebhookFixture(url, text, tag, reply) {
    global PanelWebhookRequest
    PanelWebhookRequest := {url:url, text:text, tag:tag, reply:reply}
}

TestPanelExtraDiscord() {
    global CFG, ST, PanelWebhookRequest
    ini := CFG.iniFile, d := PanelOpenExtra(3), before := FileRead(ini), last := ST.webhookLastAt, status := ST.webhookStatus
    for key, check in d.whChecks
        PanelCheck(!PanelIsVisible(check), "без адреса скрыты параметры уведомлений: " key)
    PanelCheck(d.whUrl.Value = "" && !d.whTest.Enabled && !PanelIsVisible(d.xpAction) && !PanelIsVisible(d.record)
        && (WinGetStyle("ahk_id " d.whUrl.Hwnd) & 0x20), "Discord открывается без лишних полей, адрес замаскирован")
    PanelWebhookRequest := 0
    PanelType(d.whUrl, "http://example.invalid/blocked")
    PanelCheck(!d.whTest.Enabled && !OnTestWebhook(PanelQueueWebhookFixture) && !PanelWebhookRequest
        && InStr(d.whHint.Value, "Нужен публичный HTTPS"), "неверный адрес нельзя отправить на тест")
    address := "https://example.invalid/fixture/first", draft := "https://example.invalid/fixture/second"
    PanelType(d.whUrl, address)
    PanelCheck(d.whTest.Enabled && PanelIsVisible(d.whChecks["saveUrl"]) && !d.whChecks["saveUrl"].Value
        , "сохранение адреса в файл — отдельная опция после ввода адреса")
    PanelCheck(OnTestWebhook(PanelQueueWebhookFixture) && !d.whTest.Enabled && PanelWebhookRequest.url = address
        && PanelWebhookRequest.tag = "тест" && InStr(PanelWebhookRequest.text, "проверка уведомлений")
        && !InStr(PanelWebhookRequest.text, address) && !InStr(PanelWebhookRequest.text, "Всего раундов"), "явный тест берёт черновик без статистики")
    PanelCheck(!OnTestWebhook(PanelQueueWebhookFixture) && FileRead(ini) == before && CFG.webhookUrl = ""
        && ST.webhookLastAt = last && ST.webhookStatus = status, "тест не включает уведомления, не пишет настройки и не блокирует рабочую отправку")
    PanelWebhookRequest.reply.Call(true, "HTTP 204")
    PanelCheck(d.whTest.Enabled && InStr(d.whHint.Value, "Тест доставлен"), "ответ виден прямо на вкладке")
    PanelCheck(OnTestWebhook(PanelQueueWebhookFixture), "можно повторить тест явно")
    oldReply := PanelWebhookRequest.reply
    PanelType(d.whUrl, draft)
    oldReply.Call(false, "HTTP 404")
    PanelCheck(d.whTest.Enabled && !InStr(d.whHint.Value, "Тест"), "ответ старого теста не относится к новому адресу")
    afk := IniRead(ini, "afk"), xp := IniRead(ini, "xp")
    d.whChecks["onRound"].Value := 1, d.whChecks["saveUrl"].Value := 1
    PanelClick(d.save)
    PanelCheck(CFG.webhookSave && CFG.webhookUrl = draft && IniRead(ini, "webhook", "url") = draft
        && IniRead(ini, "webhook", "saveUrl") = 1 && IniRead(ini, "webhook", "onRound") = 1, "явное согласие записывает адрес и события")
    before := FileRead(ini)
    PanelType(d.whUrl, "http://example.invalid/blocked")
    PanelClick(d.save)
    PanelCheck(CFG.webhookUrl = draft && FileRead(ini) == before && InStr(d.notice.Value, "Адрес неверен")
        , "неверный черновик не заменяет рабочие настройки")
    PanelType(d.whUrl, address)
    d.whChecks["saveUrl"].Value := 0
    PanelClick(d.save)
    PanelCheck(CFG.webhookUrl = address && !CFG.webhookSave && IniRead(ini, "webhook", "url", "нет") = ""
        && IniRead(ini, "webhook", "saveUrl") = 0 && InStr(d.notice.Value, "до выхода"), "адрес можно применять без записи в файл")
    PanelType(d.whUrl, "")
    PanelClick(d.save)
    log := FileRead(CFG.logFile, "UTF-8")
    PanelCheck(CFG.webhookUrl = "" && InStr(d.notice.Value, "Уведомления выключены") && !PanelIsVisible(d.whChecks["onRound"])
        && CFG.webhookRound && IniRead(ini, "webhook", "onRound") = 1 && IniRead(ini, "afk") == afk && IniRead(ini, "xp") == xp
        && !InStr(log, address) && !InStr(log, draft) && !InStr(BuildStartupReport(), draft)
        , "отключение не меняет выбранные события и не раскрывает адрес в отчёте или журнале")
    ; Не оставляем даже синтетической настройки доставки в следующих тестах.
    CFG.webhookRound := false
    IniWrite(0, ini, "webhook", "onRound")
    PanelWebhookRequest := 0
    HideExtraSettings()
}

TestPanelShortcuts() {
    global CFG, ST, UI
    PanelSelectAdvanced()
    ini := FileRead(CFG.iniFile), log := FileRead(CFG.logFile, "UTF-8"), epoch := ST.inputEpoch
    PanelClick(UI.btnKeys)
    d := UI.keyEditor
    edits := 0, buttons := 0
    for control in d.gui {
        if !PanelIsVisible(control)
            continue
        edits += control.Type = "Edit"
        buttons += control.Type = "Button"
    }
    PanelCheck(d.open && edits = 1 && buttons = 3 && d.command.Value = 1 && d.current.Value = "Сейчас: F10"
        && d.edit.Value = "F10" && !d.save.Enabled, "одно поле редактирует только выбранную команду")
    PanelClick(d.restore)
    PanelCheck(d.edit.Value = "F8" && d.current.Value = "Сейчас: F10" && d.save.Enabled && !d.restore.Enabled
        && CFG.hkStart = "F10", "кнопка по умолчанию меняет только черновик")
    PanelType(d.edit, "F10")
    PanelCheck(FileRead(CFG.iniFile) == ini && FileRead(CFG.logFile, "UTF-8") == log && !UI.hkKeys.Length
        , "просмотр не переназначает клавиши и ничего не сохраняет")
    PanelChooseCombo(d.command, 2)
    PanelCheck(d.command.Text = "Переключить DryRun · Ctrl+F9" && d.current.Value = "Сейчас: Ctrl+F9"
        && d.edit.Value = "^F9", "старый синтаксис читается как комбинация, но не переписывается")
    PanelType(d.edit, "Shift + F11")
    PanelCheck(d.save.Enabled && ShortcutNameToAhk(d.edit.Value) = "+F11", "понятный ввод без нажатия комбинации")
    PanelChooseCombo(d.command, 1)
    PanelCheck(d.edit.Value = "F10" && !d.save.Enabled, "выбор другого действия не применяет черновик")
    for pair in [["ctrl + f9", "Переключить DryRun"], ["$^vk78", "Переключить DryRun"], ["F2", "мини-HUD"]
        , ["Esc", "аварийной остановки"], ["^vk1B", "аварийной остановки"], ["SC001 & F11", "аварийной остановки"]
        , ["!^Q", "полный выход"], ["Ctrl+Shift+F5", "сохранить пару DryRun"], ["^F5", "сохранить кадр и отчёт"]
        , ["Ctrl+", "Не удалось распознать"], ["Не клавиша", "Не удалось распознать"]] {
        PanelType(d.edit, pair[1])
        PanelCheck(!d.save.Enabled && InStr(d.result.Value, pair[2]), "причина прямо в форме: " pair[1] " → " d.result.Value)
        OnApplyKeys() ; Даже запоздалый вызов не должен применять конфликт.
    }
    PanelCheck(ShortcutShape("!^F11").id = ShortcutShape("^!f11").id
        && ShortcutShape("$~^F11").id = ShortcutShape("^F11").id
        && ShortcutShape("<^F11").id != ShortcutShape(">^F11").id
        && ShortcutShape("F11 Up").id != ShortcutShape("F11").id
        && ShortcutShape("1Joy01").id = ShortcutShape("Joy1").id
        , "нормализация не путает порядок, регистр и левую/правую клавишу")
    PanelChooseCombo(d.command, 2)
    PanelCheck(d.edit.Value = "Shift + F11" && d.save.Enabled, "черновик остаётся у своей команды")
    PanelType(d.edit, "")
    PanelCheck(d.save.Enabled && d.current.Value = "Сейчас: Ctrl+F9" && CFG.hkDry = "^F9", "пустой черновик не отключает клавишу сам")
    ST.running := true
    try {
        OnApplyKeys()
        PanelCheck(!d.save.Enabled && !d.restore.Enabled && !d.edit.Enabled && InStr(d.result.Value, "Остановите") && !OnResetSettings()
            , "изменение и сброс заблокированы во время сеанса")
    } finally {
        ST.running := false
        UpdateUiStatus()
    }
    reply := PanelAnswerConfirm.Bind("FORMA — сброс настроек", 7) ; Нажатие «Нет» в настоящем диалоге.
    SetTimer(reply, 90)
    try PanelCheck(!OnResetSettings(), "сброс можно отменить")
    finally SetTimer(reply, 0)
    PanelCheck(d.edit.Value = "" && d.save.Enabled && CFG.hkStart = "F10" && CFG.hkDry = "^F9" && FileRead(CFG.iniFile) == ini
        && FileRead(CFG.logFile, "UTF-8") == log && !UI.hkKeys.Length && !ST.running && ST.inputEpoch = epoch
        , "отказ от сброса оставляет профиль, черновик и сеанс неизменными")
    HideKeySettings()
    ShowKeySettings()
    PanelCheck(d.command.Value = 1 && d.edit.Value = "F10" && !d.save.Enabled, "при закрытии несохранённые изменения сбрасываются")
    HideKeySettings()
}

TestPanelClock() {
    global CFG, ST, UI
    PanelSelectView("home")
    oldMode := CFG.botMode, oldLimit := CFG.matchMaxMin
    try {
        CFG.botMode := "queue", CFG.matchMaxMin := 2.5
        ST.running := false, ST.state := "MENU"
        UpdateUiStatus()
        PanelCheck(InStr(UI.panel.timeLimits.Value, "Лимит матча 02:30"), "строка показывает заданный лимит до старта")
        ST.running := true, ST.state := "GAME", ST.matchStartT := 500000
        PanelCheck(PanelMatchClock(575000) = "До выхода 01:15", "расчёт от ST.matchStartT по времени движка")
        PanelCheck(PanelMatchClock(650100) = "До выхода 00:00", "нет отрицательного времени")
        ST.paused := true
        PanelCheck(PanelMatchClock(575000) = "Автовыход на паузе", "не обещаем выход на паузе")
        ST.paused := false, ST.cancelHold := true
        PanelCheck(PanelMatchClock(575000) = "Автовыход на паузе", "задержка очереди")
        ST.cancelHold := false, ST.leaveActive := true
        PanelCheck(PanelMatchClock(575000) = "Выход в лобби", "выход уже начался")
        ST.leaveActive := false
        CFG.matchMaxMin := 0
        PanelCheck(PanelMatchClock(575000) = "До конца матча", "0 не превращается в 12 минут")
        CFG.matchMaxMin := 2.5
        for mode in ["xp", "antiafk"] {
            CFG.botMode := mode
            PanelCheck(PanelMatchClock(575000) = "", "таймер матча не используется в " mode)
        }
    } finally {
        CFG.botMode := oldMode, CFG.matchMaxMin := oldLimit
        ST.running := false, ST.state := "UNKNOWN", ST.matchStartT := 0
        ST.paused := false, ST.cancelHold := false, ST.leaveActive := false
        UpdateUiStatus()
    }
}

TestPanelAutoStop() {
    global CFG, ST, UI
    PanelSelectView("home")
    p := UI.panel, saved := CFG.stopAfterMin, elapsed := ST.sessionActiveSec
    try {
        CFG.stopAfterMin := 0
        UpdateUiStatus()
        PanelCheck(InStr(p.timeLimits.Value, "Автостоп выключен"), "отключённый автостоп")
        CFG.stopAfterMin := 2.5
        UpdateUiStatus()
        PanelCheck(InStr(p.timeLimits.Value, "Лимит сеанса 02:30"), "лимит до запуска")
        ST.running := true, ST.sessionActiveSec := 60
        UpdateUiStatus()
        PanelCheck(InStr(p.timeLimits.Value, "До стопа 01:30") && InStr(p.stats.Value, "Время 00:01:00"), "отсчёт от активного времени движка")
        ST.paused := true
        UpdateUiStatus()
        PanelCheck(InStr(p.timeLimits.Value, "До стопа 01:30 (пауза)"), "замороженный остаток отмечен как пауза")
        ST.paused := false, ST.sessionActiveSec := 151
        UpdateUiStatus()
        PanelCheck(InStr(p.timeLimits.Value, "До стопа 00:00"), "отсчёт не уходит в минус")
        ST.finishMatchArmed := true
        UpdateUiStatus()
        PanelCheck(InStr(p.timeLimits.Value, "Стоп после матча"), "видна отложенная остановка")
    } finally {
        CFG.stopAfterMin := saved, ST.sessionActiveSec := elapsed
        ST.running := false, ST.paused := false, ST.finishMatchArmed := false
        UpdateUiStatus()
    }
}

TestPanelFinds() {
    global CFG, ST, UI
    PanelSelectView("finds")
    p := UI.panel, filters := p.findingsButtons
    CheckPanelPageBounds()
    PanelCheck(p.view = "finds" && InStr(UI.findingsEdit.Value, "Записей пока нет") && filters["all"].control.Text = "Все · 0"
        && !FileExist(CFG.tokenFile), "пустая история не создаёт файл")
    a := "2026-11-18 12:30:15  Жетон пиратского магазина (0.5, 0.4) (сессия: 1, всего: 8)"
    b := "2026-11-18 13:00:50  Баннер редкой находки (скин/машина/жетон) (сессия: 2, всего: 9)"
    FileAppend(a "`r`n" b "`r`n", CFG.tokenFile, "UTF-8")
    ST.tokensFound := 2, CFG.totalTokens := 9
    UpdateUiStatus()
    PanelCheck(UI.findingsEdit.Value == b "`n" a && UI.findingsSession.Value = "За сеанс: 2"
        && UI.findingsTotal.Value = "Всего: 9", "BOM, кириллица, порядок и отдельные счётчики")
    for kind, expected in Map("all", "Все · 2", "token", "Жетоны · 1", "banner", "Редкие баннеры · 1", "other", "Прочие записи · 0")
        PanelCheck(filters[kind].control.Text == expected, "количество в хвосте: " kind)
    ini := FileRead(CFG.iniFile)
    PanelClick(filters["other"].control)
    PanelCheck(InStr(UI.findingsEdit.Value, "В выбранной категории нет записей") && InStr(p.findingsScope.Value, "0 из 2")
        , "пустая категория отличается от пустого файла")
    PanelClick(filters["banner"].control)
    PanelCheck(UI.findingsEdit.Value == b && InStr(p.findingsScope.Value, "1 из 2"), "баннер не смешивается с жетоном")
    c := "2026-11-18 13:10:50  Ещё одна тестовая находка"
    d := "2026-11-18 13:20:50  Жетон пиратского магазина (без координат) (сессия: 9, всего: 99)"
    FileAppend(c "`n" d "`n", CFG.tokenFile, "UTF-8-RAW")
    UpdateUiStatus()
    PanelCheck(UI.findingsEdit.Value == b && p.findingsFilter = "banner" && InStr(p.findingsScope.Value, "1 из 4")
        , "новые записи обновляют выборку без сброса текущего фильтра")
    history := FileRead(CFG.tokenFile, "UTF-8")
    PanelClick(filters["other"].control)
    PanelCheck(UI.findingsEdit.Value == d "`n" c, "неизвестная и неполная записи остаются в истории")
    PanelClick(filters["token"].control)
    PanelCheck(UI.findingsEdit.Value == a, "видны только штатные сигналы о жетоне")
    PanelSelectView("home")
    PanelSelectView("finds")
    PanelCheck(UI.findingsEdit.Value == a && p.findingsFilter = "token", "выбор сохраняется при переходе между вкладками")
    PanelClick(filters["all"].control)
    PanelCheck(UI.findingsEdit.Value == d "`n" c "`n" b "`n" a && FileRead(CFG.tokenFile, "UTF-8") == history
        && FileRead(CFG.iniFile) == ini && ST.tokensFound = 2 && CFG.totalTokens = 9
        , "фильтры не меняют историю, профиль или общие счётчики")

    PanelSelectView("home")
    e := "2026-11-18 13:30:50  Жетон пиратского магазина (0, 1) (сессия: 3, всего: 10)"
    FileAppend(e "`n", CFG.tokenFile, "UTF-8-RAW")
    UpdateUiStatus()
    PanelCheck(filters["token"].control.Text = "Жетоны · 1" && !PanelIsVisible(p.resetFinds) && !PanelIsVisible(UI.findingsEdit)
        , "экран сеанса не читает историю и не предлагает сброс счётчиков")
    PanelSelectView("finds")
    PanelCheck(filters["token"].control.Text = "Жетоны · 2" && UI.findingsEdit.Value == e "`n" d "`n" c "`n" b "`n" a
        && FileRead(CFG.tokenFile, "UTF-8") == history e "`n" && FileRead(CFG.iniFile) == ini
        , "обновлённая история доступна в отдельном разделе без записи настроек")
    FileDelete(CFG.tokenFile)
    payload := "", want := "", row := "  Жетон " Rep("я", 240)
    Loop 160 {
        payload .= Format("{:03}", A_Index) row "`n"
        if (A_Index > 80)
            want := Format("{:03}", A_Index) row "`n" want
    }
    FileAppend(payload, CFG.tokenFile, "UTF-8-RAW")
    PanelClick(UI.gui["FindRefresh"])
    PanelCheck(FileGetSize(CFG.tokenFile) > 48 * 1024 && UI.findingsEdit.Value == RTrim(want, "`n")
        && filters["other"].control.Text = "Прочие записи · 80" && InStr(p.findingsScope.Value, "80 из 80")
        && FileRead(CFG.tokenFile, "UTF-8") == payload, "большой журнал: до 80 последних строк без изменения файла")
    PanelType(p.findingsSearch, "001")
    PanelCheck(InStr(p.findingsScope.Value, "По запросу: 0 из 80 · показано 0") && !InStr(UI.findingsEdit.Value, row)
        , "поиск ограничен прочитанным хвостом, а не открывает весь файл")
    PanelClick(p.findingsReset)
    original := CFG.tokenFile
    CFG.tokenFile := A_Temp ; Каталог нельзя открыть как файл.
    PanelClick(UI.gui["FindRefresh"])
    PanelCheck(InStr(UI.findingsEdit.Value, "Не удалось прочитать") && filters["all"].control.Text = "Все · —"
        && !p.findingsLocate.Enabled && UI.findingsTotal.Value = "Всего: 9"
        , "ошибка файла не выдаёт устаревшие числа и не меняет счётчик")
    CFG.tokenFile := original
    PanelClick(UI.gui["FindRefresh"])
    PanelCheck(UI.findingsSession.Value = "За сеанс: 2" && UI.findingsTotal.Value = "Всего: 9" && p.resetFinds.Enabled
        , "сброс находится рядом с реальными счётчиками")
    CFG.totalRounds := 13, ST.rounds := 3
    PanelClickConfirm(p.resetFinds, "FORMA — сброс находок", 7) ; IDNO
    PanelCheck(CFG.totalTokens = 9 && ST.tokensFound = 2, "сброс можно отменить")
    PanelClickConfirm(p.resetFinds, "FORMA — сброс находок", 6) ; IDYES
    PanelCheck(!CFG.totalTokens && !ST.tokensFound && CFG.totalRounds = 13 && ST.rounds = 3
        && IniRead(CFG.iniFile, "stats", "totalTokens") = "0" && FileRead(CFG.tokenFile, "UTF-8") == payload
        && UI.findingsTotal.Value = "Всего: 0" && !p.resetFinds.Enabled, "сброс только счётчиков находок, история и раунды сохранены")

    ini := FileRead(CFG.iniFile), mode := IniRead(CFG.iniFile, "mode"), afk := IniRead(CFG.iniFile, "afk")
    ST.sessionActiveSec := 21, CFG.totalRuntimeSec := 48
    ST.running := true
    try PanelCheck(!OnResetStats() && CFG.totalRounds = 13 && ST.sessionActiveSec = 21,
        "общий сброс недоступен в запущенном сеансе и не сбрасывает таймер")
    finally ST.running := false
    for id in [7, 6] {
        reply := PanelAnswerConfirm.Bind("FORMA — сброс статистики", id)
        SetTimer(reply, 90)
        try reset := OnResetStats()
        finally SetTimer(reply, 0)
        if (id = 7)
            PanelCheck(!reset && CFG.totalRounds = 13 && ST.rounds = 3 && FileRead(CFG.iniFile) == ini, "отказ от общего сброса ничего не меняет")
        else
            PanelCheck(reset && !CFG.totalRounds && !CFG.totalRuntimeSec && !ST.rounds && !ST.sessionActiveSec
                && IniRead(CFG.iniFile, "stats", "totalRuntimeSec") = "0" && FileRead(CFG.tokenFile, "UTF-8") == payload
                && IniRead(CFG.iniFile, "mode") == mode && IniRead(CFG.iniFile, "afk") == afk
                , "подтверждение обнуляет только статистику, не трогая историю и настройки")
    }
}

TestPanelFindingSearch() {
    global CFG, ST, UI
    p := UI.panel, filters := p.findingsButtons, original := CFG.tokenFile, path := original ".search"
    ini := FileRead(CFG.iniFile), log := FileRead(CFG.logFile, "UTF-8"), epoch := ST.inputEpoch, capture := ST.captureSeq
    session := ST.tokensFound, total := CFG.totalTokens
    CFG.tokenFile := path
    try {
        PanelSelectView("finds")
        PanelCheck(!p.findingsLocate.Enabled && !p.findingsReset.Enabled && !FileExist(path), "нет файла — некуда переходить")
        PanelType(p.findingsSearch, " ЖЕТОН ")
        PanelCheck(InStr(UI.findingsEdit.Value, "Записей пока нет") && p.findingsReset.Enabled,
            "запрос не выдаётся за причину отсутствия истории")
        note := "2026-11-18 08:09:10  Заметка: тест+1"
        token := "2026-11-18 12:31:14  Жетон пиратского магазина (0.5, 0.4) (сессия: 1, всего: 9)"
        banner := "2026-11-18 12:41:14  Баннер редкой находки (скин/машина/жетон) (сессия: 2, всего: 10)"
        payload := note "`n" token "`n" banner "`n"
        FileAppend(payload, path, "UTF-8")
        UpdateUiStatus()
        PanelCheck(p.findingsLocate.Enabled && UI.findingsEdit.Value == banner "`n" token
            && InStr(p.findingsScope.Value, "По запросу: 2 из 3 · показано 2")
            && filters["all"].control.Text == "Все · 2" && filters["token"].control.Text == "Жетоны · 1"
            && filters["banner"].control.Text == "Редкие баннеры · 1" && filters["other"].control.Text == "Прочие записи · 0"
            , "поиск учитывает кириллицу и пробелы, счётчики относятся к совпадениям, а не к сеансу")
        PanelClick(filters["banner"].control)
        SendMessage(0xB1, 2, 11, UI.findingsEdit) ; EM_SETSEL
        extra := "2026-11-18 12:45:00  Заметка: тестт1`n"
        FileAppend(extra, path, "UTF-8-RAW")
        payload .= extra
        UpdateUiStatus()
        PanelCheck(UI.findingsEdit.Value == banner && SendMessage(0xB0, 0, 0, UI.findingsEdit) = (11 << 16 | 2)
            && InStr(p.findingsScope.Value, "По запросу: 2 из 4 · показано 1"), "новая строка вне фильтра не сбрасывает выделение")
        PanelType(p.findingsSearch, "2026-11-18 12:31")
        PanelCheck(InStr(UI.findingsEdit.Value, "В выбранной категории нет совпадений")
            && InStr(p.findingsScope.Value, "По запросу: 1 из 4 · показано 0"), "категория и дата пересекаются, совпадения доступны в других категориях")
        PanelSelectView("home")
        PanelCheck(!PanelIsVisible(p.findingsSearch) && !PanelIsVisible(p.findingsLocate), "на сеансе нет элементов поиска истории")
        PanelSelectView("finds")
        PanelCheck(p.findingsSearch.Value == "2026-11-18 12:31" && p.findingsFilter = "banner", "запрос и категория остаются при переходах")
        PanelClick(filters["all"].control)
        PanelCheck(UI.findingsEdit.Value == token, "все категории возвращают совпадение по времени")
        PanelType(p.findingsSearch, "тест+1")
        PanelCheck(UI.findingsEdit.Value == note, "поиск буквальный, не регулярное выражение")

        FileSetTime("20261118090000", path)
        UpdateUiStatus()
        size := FileGetSize(path)
        payload := StrReplace(payload, "Заметка: тест+1", "заметка: тест+1", true)
        FileDelete(path)
        FileAppend(payload, path, "UTF-8")
        FileSetTime("20261118090100", path)
        UpdateUiStatus()
        PanelCheck(FileGetSize(path) = size && UI.findingsEdit.Value == StrReplace(note, "Заметка", "заметка", true)
            , "замена равного размера обновляет историю при новом времени изменения, даже если поменялся только регистр")
        PanelClick(filters["banner"].control)
        PanelType(p.findingsSearch, "нет такого события")
        PanelCheck(InStr(UI.findingsEdit.Value, "По запросу ничего не найдено") && filters["all"].control.Text == "Все · 0"
            , "нет совпадений во всех категориях — отдельная подсказка")
        PanelClick(p.findingsReset)
        PanelCheck(p.findingsSearch.Value == "" && !p.findingsReset.Enabled && p.findingsSearch.Focused
            && p.findingsFilter = "banner" && UI.findingsEdit.Value == banner
            , "сброс запроса возвращает фокус, но не меняет выбранную категорию")
        PanelCheck(FileRead(path, "UTF-8") == payload && FileGetSize(path) = size && FileRead(CFG.iniFile) == ini
            && ST.tokensFound = session && CFG.totalTokens = total && FileRead(CFG.logFile, "UTF-8") == log
            && ST.inputEpoch = epoch && ST.captureSeq = capture && !ST.running, "поиск не меняет файлы, счётчики, ввод и захват")
        FileDelete(path)
        ; Файл мог исчезнуть после отрисовки кнопки. Проводник не запускается, список обновляется.
        PanelClick(p.findingsLocate)
        PanelCheck(!p.findingsLocate.Enabled && InStr(UI.findingsEdit.Value, "Записей пока нет") && !FileExist(path)
            , "кнопка перепроверяет доступность файла перед открытием папки")
    } finally {
        CFG.tokenFile := original
        p.findingsSearch.Value := ""
        PanelSetFindingsFilter("all")
        RefreshPanelFindings(true)
        if FileExist(path)
            FileDelete(path)
    }
}

PanelClickConfirm(control, title, answer) {
    reply := PanelAnswerConfirm.Bind(title, answer)
    SetTimer(reply, 90)
    PanelClick(control)
    Sleep(300)
    SetTimer(reply, 0)
}

PanelAnswerConfirm(title, answer) {
    dialog := WinExist(title " ahk_class #32770 ahk_pid " ProcessExist())
    if !dialog
        return
    button := DllCall("user32\GetDlgItem", "Ptr", dialog, "Int", answer, "Ptr")
    if button {
        ; Ответ штатной кнопкой MsgBox, не глобальной эмуляцией ввода.
        PostMessage(0xF5, 0, 0, , "ahk_id " button)
        SetTimer(, 0)
    }
}

TestPanelActions() {
    global CFG, ST, UI
    PanelSelectView("home")
    p := UI.panel
    PanelChooseCombo(UI.ddMode, 4)
    PanelCheck(CFG.botMode = "xp" && IniRead(CFG.iniFile, "mode", "botMode") = "xp", "выбор режима сохраняется")
    PanelClick(UI.btnStart)
    PanelCheck(!ST.running && !ST.startWorkers && !ST.hwnd && !UI.btnStart.Enabled, "запуск без игры не предлагается")

    ST.stopActionKind := "sleep_pc", ST.stopActionLeft := 10 ; Не запускаем таймер или системное действие.
    UpdateUiStatus()
    PanelCheck(UI.btnStart.Text = "Отменить автостоп" && UI.btnStart.Enabled && InStr(p.scene.Value, "Сон ПК")
        && !UI.cbDry.Enabled, "отмена отложенного действия важнее поиска окна")
    PanelClick(UI.btnStart)
    PanelCheck(ST.stopActionKind = "" && !UI.btnStart.Enabled && UI.cbDry.Enabled, "отмена не запускает сеанс")

    ST.running := true, ST.state := "GAME"
    UpdateUiStatus()
    PanelCheck(UI.btnStart.Text = "Пауза" && UI.btnStart.Enabled && !PanelIsVisible(UI.btnBypass)
        && !PanelIsVisible(UI.ddMode) && PanelIsVisible(p.modeName), "при потере окна пауза есть, настройки сеанса и пропуск скрыты")
    PanelClick(UI.btnStart)
    PanelCheck(ST.paused && !UI.btnStart.Enabled && UI.btnStart.Text = "Жду окно Fortnite", "паузу можно поставить без окна, но не снять")
    prevExe := CFG.winExe, pid := 0
    try {
        Run('"' A_AhkPath '" /ErrorStdOut=UTF-8 "' A_ScriptFullPath '" --window-fixture "FORMA — сеанс (тест)"', , , &pid)
        game := WinWait("ahk_class AutoHotkeyGUI ahk_pid " pid, , 5)
        PanelCheck(game, "доступно тестовое окно для продолжения")
        CFG.winExe := "ahk_id " game
        p.windowAt := 0
        UpdateUiStatus()
        PanelCheck(UI.btnStart.Enabled && UI.btnStart.Text = "Продолжить сеанс", "готовность после появления окна")
        PanelClick(UI.btnStart)
        PanelCheck(!ST.paused && UI.btnStart.Text = "Пауза" && PanelIsVisible(UI.btnBypass), "снятие паузы в текущем окне матча")
        ST.cancelHold := true
        PanelClick(UI.btnStart)
        PanelCheck(ST.cancelHold && !ST.paused && UI.btnStart.Text = "Возобновить очередь" && !PanelIsVisible(UI.btnBypass)
            , "запоздалый клик по кнопке паузы не возобновляет очередь")
        ST.cancelHold := false
        UpdateUiStatus()
        PanelClick(UI.cbDry)
        PanelCheck(!CFG.dryRun && ST.paused && InStr(p.inputLabel.Value, "может отправлять")
            && IniRead(CFG.iniFile, "mode", "dryRun") = 0, "для реального ввода после DryRun нужно ручное продолжение")
        PanelClick(UI.cbDry)
        PanelCheck(CFG.dryRun && ST.paused && InStr(p.inputLabel.Value, "не отправляются"), "DryRun восстановлен; пауза не снялась")
        ST.cancelHold := true
        UpdateUiStatus()
        PanelClick(UI.btnStart)
        PanelCheck(!ST.paused && ST.cancelHold && UI.btnStart.Text = "Возобновить очередь", "снятие паузы не возобновляет очередь автоматически")
        CFG.winExe := prevExe
        PanelClick(UI.btnStart)
        PanelCheck(ST.cancelHold && !UI.btnStart.Enabled, "после исчезновения цели запоздалый клик не возобновляет очередь")
        CFG.winExe := "ahk_id " game
        p.windowAt := 0
        UpdateUiStatus()
        PanelClick(UI.btnStart)
        PanelCheck(!ST.cancelHold && !ST.paused, "очередь возобновляется отдельной командой")
        PanelSelectView("log")
        PanelClick(UI.btnEmergency)
        PanelCheck(!ST.running && UI.btnEmergency.Enabled && InStr(UI.logEdit.Value, "СТОП (аварийный стоп)")
            , "аварийный стоп доступен и из журнала")
        PanelSelectView("home")
        PanelCheck(CFG.dryRun && UI.btnStart.Text = "Начать проверку" && UI.btnStart.Enabled && PanelIsVisible(UI.ddMode)
            , "после остановки снова доступны режим и явный запуск")
        loopMs := CFG.loopMs
        try {
            CFG.loopMs := 3600000 ; Проверяем команду запуска, но не даём рабочему тику выполниться.
            PanelClick(UI.btnStart)
            PanelCheck(ST.running && ST.hwnd = game && !ST.startWorkers && !ST.captureSeq && !ST.held.Count
                && UI.btnStart.Text = "Пауза", "явный клик запускает DryRun в показанном окне")
        } finally {
            OnStop("конец теста панели")
            CFG.loopMs := loopMs, ST.hwnd := 0
        }
    } finally {
        CFG.winExe := prevExe
        if pid
            try ProcessClose(pid)
        p.windowAt := 0
    }
}

TestPanelStartupReport() {
    global CFG, ST, UI
    p := UI.panel, logPath := CFG.logFile, webhook := CFG.webhookUrl
    ; Сводка проверяет наличие файлов, но не читает историю и не копирует настройки.
    Log("ПРИВАТНЫЙ_МАРКЕР_В_ЖУРНАЛЕ")
    beforeLog := FileRead(logPath, "UTF-8"), beforeIni := FileRead(CFG.iniFile)
    CFG.webhookUrl := "TEST_PRIVATE_URL_NOT_FOR_REPORT"
    savedClipboard := ClipboardAll()
    try {
        PanelSelectView("startup")
        controls := 0
        for control in p.views["startup"] {
            if (control.Type = "Button" && PanelIsVisible(control))
                controls += 1
        }
        PanelCheck(controls = 3 && !PanelIsVisible(p.startupReport) && PanelIsVisible(UI.btnEmergency)
            && DllCall("user32\GetMenuItemCount", "Ptr", p.toolsMenu.Handle, "Int") >= 8
            , "только главный шаг, сводка и меню инструментов вместо ряда кнопок")
        PanelClick(p.reportLink)
        PanelCheck(p.view = "report" && p.backStartup.Focused && PanelIsVisible(p.startupReport)
            && !PanelIsVisible(p.startupAction), "сводка открывается отдельно с явным возвратом")
        CheckPanelPageBounds()
        report := p.startupReport.Value
        for expected in [FormaTitle(), "AHK · " (A_PtrSize*8) " бит", "DryRun: включён", "Окно Fortnite: не найдено"
            , "Пробный кадр: не проверялся", "run.log: найден", "forma.ini: найден", "аварийный Esc: нет"]
            PanelCheck(InStr(report, expected), "поле сводки: " expected)
        PanelCheck((WinGetStyle("ahk_id " p.startupReport.Hwnd) & 0x800) && !PanelIsVisible(UI.logEdit)
            && PanelIsVisible(UI.btnEmergency), "сводка только для чтения; стоп не скрывается")
        for private in [logPath, CFG.iniFile, CFG.webhookUrl, "ПРИВАТНЫЙ_МАРКЕР_В_ЖУРНАЛЕ"]
            PanelCheck(!InStr(report, private), "сводка не захватывает пути, webhook или содержание журнала")
        PanelClick(UI.gui["StartupCopy"])
        PanelCheck(StrReplace(A_Clipboard, "`r") == StrReplace(report, "`r") && InStr(p.startupNote.Value, "скопирована")
            , "в буфере точно показанный текст")
        CFG.logFile := logPath ".missing"
        UpdateUiStatus()
        PanelCheck(InStr(p.startupReport.Value, "run.log: не найден") && !FileExist(CFG.logFile)
            , "обновление сводки показывает отсутствие файла и не создаёт его")
        PanelClick(p.backStartup)
        PanelCheck(p.view = "startup" && !PanelIsVisible(p.startupReport), "возврат к основному шагу без захвата")
        PanelCheck(FileRead(logPath, "UTF-8") == beforeLog && FileRead(CFG.iniFile) == beforeIni
            && !ST.running && !ST.captureSeq && !ST.hwnd, "сводка не пишет настройки и не захватывает кадр")
    } finally {
        CFG.logFile := logPath, CFG.webhookUrl := webhook
        A_Clipboard := savedClipboard
    }
}

TestPanelStartupProbe() {
    global CFG, ST, UI
    p := UI.panel, pid := 0, prevExe := CFG.winExe, epoch := ST.inputEpoch, cloud := ST.cloudTarget
    slowMs := CFG.capSlowMs, slowN := ST.capSlowN, cooldown := ST.capNoPrintT
    ini := FileRead(CFG.iniFile), log := FileRead(CFG.logFile, "UTF-8"), seq := ST.captureSeq
    history := ST.capHistory, lastShot := ST.lastShot, pair := ST.dryPair, gen := ST.startGeneration
    try {
        PanelSelectView("startup")
        PanelCheck(!p.startupAction.Enabled && p.startupTitle.Value = "Откройте Fortnite", "без окна показана следующая инструкция")
        Run('"' A_AhkPath '" /ErrorStdOut=UTF-8 "' A_ScriptFullPath '" --capture-fixture "PRIVATE_FIXTURE_NAME"', , , &pid)
        game := WinWait("ahk_class AutoHotkeyGUI ahk_pid " pid, , 5)
        PanelCheck(game, "запущено тестовое окно для пробы кадра")
        CFG.winExe := "ahk_id " game
        p.windowAt := 0
        UpdateUiStatus()
        PanelCheck(p.startupAction.Enabled && p.startupAction.Text = "Проверить кадр" && !p.startupProbe
            && ST.captureSeq = seq && InStr(p.startupContext.Value, "вне фокуса"), "появление окна не запускает захват")
        window := PanelStartupWindow()
        for kind in ["dark", "unavailable"] {
            action := PanelStartupAdvice(window, {kind:kind})
            PanelCheck(action.key = "probe" && action.text = "Повторить проверку" && InStr(action.hint, "Оконный без рамки")
                , "пустой кадр даёт следующий шаг, а не готовность: " kind)
        }
        ST.running := true
        UpdateUiStatus()
        PanelCheck(p.startupAction.Text = "Перейти к сеансу" && InStr(p.startupHint.Value, "поставьте сеанс на паузу", "Locale")
            , "рабочий сеанс предлагает паузу вместо параллельного захвата")
        PanelClick(p.startupAction)
        PanelCheck(p.view = "home" && ST.running && !ST.paused && ST.captureSeq = seq, "переход не ставит сеанс на паузу сам")
        ST.running := false
        PanelSelectView("startup")
        CFG.winExe := prevExe
        PanelClick(p.startupAction)
        PanelCheck(ST.captureSeq = seq && !p.startupAction.Enabled && !p.startupProbe, "по устаревшему действию кадр не берётся")
        CFG.winExe := "ahk_id " game
        p.windowAt := 0
        UpdateUiStatus()
        ; Даже медленный PrintWindow не меняет выбор метода для рабочего цикла.
        ST.capSlowN := 2, ST.capNoPrintT := 0, CFG.capSlowMs := 0
        PanelClick(p.startupAction)
        PanelCheck(p.startupProbe && p.startupProbe.kind = "ok" && ST.captureSeq = seq+1
            && p.startupTitle.Value = "Пробный кадр получен" && p.startupAction.Text = "Перейти к сеансу"
            && InStr(p.startupContext.Value, "Проба в"), "одна явная проба показывает результат прямо на странице: " p.startupTitle.Value)
        PanelCheck(!WinActive("ahk_id " game) && ST.capSlowN = 2 && !ST.capNoPrintT && ST.capHistory = history
            && ST.lastShot = lastShot && ST.dryPair = pair, "проба не активирует игру и не подменяет рабочие кадры или замеры")
        PanelClick(p.reportLink)
        report := p.startupReport.Value
        PanelCheck(InStr(report, "Пробный кадр: получен") && !InStr(report, "PRIVATE_FIXTURE_NAME") && !InStr(report, game "|" pid)
            , "сводка включает только статус и замер, без заголовка окна и идентификаторов")
        PanelClick(p.backStartup)
        PanelClick(p.startupAction)
        PanelCheck(p.view = "home" && !ST.running && ST.startGeneration = gen && ST.captureSeq = seq+1
            , "готовность возвращает к настройкам сеанса и не запускает его")
        PanelSelectView("startup")
        WinMinimize("ahk_id " game)
        deadline := A_TickCount + 1000
        while (WinGetMinMax("ahk_id " game) != -1 && A_TickCount < deadline)
            Sleep(20)
        UpdateUiStatus()
        PanelCheck(!p.startupProbe && !p.startupAction.Enabled && p.startupTitle.Value = "Разверните окно игры"
            , "сворачивание сбрасывает прошлый результат и не инициирует захват")
        DllCall("user32\ShowWindow", "Ptr", game, "Int", 4) ; SW_SHOWNOACTIVATE
        UpdateUiStatus()
        PanelCheck(p.startupAction.Text = "Проверить кадр" && !p.startupProbe, "после разворачивания результат не считается свежим")
        PanelCheck(!ST.hwnd && !ST.held.Count && ST.cloudTarget = cloud && ST.inputEpoch = epoch && ST.captureSeq = seq+1
            && FileRead(CFG.iniFile) == ini && FileRead(CFG.logFile, "UTF-8") == log
            , "проба не меняет профиль, журнал, цель цикла или ввод")
    } finally {
        ST.running := false
        CFG.winExe := prevExe, CFG.capSlowMs := slowMs, ST.capSlowN := slowN, ST.capNoPrintT := cooldown
        p.windowAt := 0
        if pid
            try ProcessClose(pid)
        UpdateUiStatus()
    }
}

TestPanelFallback() {
    global UI, ST
    selected := UI.panel.view, win := UI.gui.Hwnd
    PostMessage(0x10, 0, 0, UI.gui) ; WM_CLOSE
    Sleep(50)
    PanelCheck(!UI.visible && !PanelIsVisible(UI.gui), "закрытие прячет панель")
    ToggleGui() ; Тот же обработчик, который используется клавишей меню и в трее.
    PanelCheck(UI.visible && UI.gui.Hwnd = win && UI.panel.view = selected, "возврат из трея сохраняет вкладку")
    BuildGuiFallback("тест недоступности основной панели")
    ShowGui()
    Log("проверка упрощённой панели")
    WinGetClientPos(, , &w, &h, "ahk_id " UI.gui.Hwnd)
    PanelCheck(UI.visible && !UI.panel && !ST.running && Abs(w - Round(444 * A_ScreenDPI / 96)) <= 1
        && Abs(h - Round(432 * A_ScreenDPI / 96)) <= 1 && InStr(UI.logEdit.Value, "упрощённой панели")
        , "резервное окно имеет собственный размер и рабочий журнал")
    ToggleGui()
    PanelCheck(!UI.visible, "упрощённую панель можно скрыть")
    ToggleGui()
    PanelCheck(UI.visible && PanelIsVisible(UI.gui), "упрощённая панель возвращается из трея")
    PanelClick(UI.gui["Горячие клавиши…"])
    PanelCheck(UI.keyEditor.open && PanelIsVisible(UI.keyGui), "горячие клавиши доступны без основной панели")
    HideKeySettings()
}

TestPanelShortcutRegistrations() {
    global CFG, ST, UI
    cmd := ShortcutCommands()[1]
    CFG.hkStart := "^!F11", CFG.hkCheck := "~CapsLock & F12", CFG.hkHud := "<^F2", CFG.hkVision := "F3 Up"
    fixed := Map("~$Esc", true, "^!q", true, "^F5", true, "^+F5", true)
    epoch := ST.inputEpoch
    ; AHK создаёт настоящие записи, но они никогда не сработают в тесте.
    HotIf((*) => false)
    try {
        PanelCheck(ApplyHotkeys() && UI.hkKeys.Length = 11 && UI.hkActive.Count = 13, "привязки прежнего профиля зарегистрированы")
        CheckPanelRegisteredKeys(fixed, Map("^!F11", true, "~CapsLock & F12", true, "<^F2", true, "F3 Up", true))
        PanelCheck(InStr(ChangeShortcut(cmd, "WheelDown & F10"), "Прежнее назначение сохранено") && CFG.hkStart = "^!F11"
            , "ошибка AHK не меняет текущую комбинацию")
        CheckPanelRegisteredKeys(fixed, Map("^!F11", true))
        PanelCheck(ChangeShortcut(cmd, "$!^f11") = "", "порядок и $ меняются без отключения одной и той же записи AHK")
        CheckPanelRegisteredKeys(fixed, Map("^!F11", true))
        PanelCheck(ChangeShortcut(cmd, "") = "" && CFG.hkStart = "" && !UI.hkActive.Has("start"), "пустая строка отключает назначение")
        CheckPanelRegisteredKeys(fixed, Map("^!F11", false))
        PanelCheck(ChangeShortcut(cmd, "^!F11") = "" && UI.hkActive["start"] = "^!F11", "старая запись снова включается")
        CheckPanelRegisteredKeys(fixed, Map("^!F11", true))

        rounds := CFG.totalRounds, macro := CFG.macroFile
        FileAppend("# fixture`n", macro, "UTF-8")
        oldRoute := FileRead(macro, "UTF-8")
        reply := PanelAnswerConfirm.Bind("FORMA — сброс настроек", 6)
        SetTimer(reply, 90)
        try PanelCheck(OnResetSettings(), "подтверждённый сброс корректно считает назначения и записывает профиль")
        finally SetTimer(reply, 0)
        PanelCheck(CFG.hkStart = "F8" && UI.hkKeys.Length = 11 && IniRead(CFG.iniFile, "keys", "start") = "F8"
            && CFG.totalRounds = rounds && FileRead(macro, "UTF-8") == oldRoute && ST.inputEpoch = epoch && !ST.running
            , "сброс вернул настройки, не меняя маршрут, статистику или ввод")
        CheckPanelRegisteredKeys(fixed, Map("^!F11", false, "F8", true, "F7", true, "F3", true, "F3 Up", false))
    } finally {
        for id, key in UI.hkActive
            try Hotkey(key, "Off")
        UI.hkActive.Clear()
        UI.hkReady := false
        SyncShortcutRegistrations()
        HotIf()
    }
}

CheckPanelRegisteredKeys(sets*) {
    ListHotkeys()
    script := "ahk_id " A_ScriptHwnd
    try text := ControlGetText("Edit1", script)
    finally WinHide(script)
    actual := Map()
    for line in StrSplit(text, "`n", "`r") {
        parts := StrSplit(line, "`t")
        if (parts.Length = 5 && parts[1] != "Type")
            actual[parts[5]] := parts[2] = "" && !InStr(parts[1], "(no)")
    }
    for expected in sets {
        for key, enabled in expected
            PanelCheck(actual.Has(key) && actual[key] = enabled, "состояние AHK: " key " → " (enabled ? "вкл" : "выкл") "`n" text)
    }
}
