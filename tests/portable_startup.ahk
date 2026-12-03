#Requires AutoHotkey v2.0
#NoTrayIcon
#SingleInstance Off

; Run copies of the packaged files, never in the user's own folder.
if (A_Args.Length < 1 || A_Args.Length > 2 || (A_Args.Length = 2 && A_Args[2] != "--require-rust") || !FileExist(A_Args[1])) {
    FileAppend("Usage: AutoHotkey64.exe tests/portable_startup.ahk <path-to-FORMA.exe> [--require-rust]`n", "**", "UTF-8-RAW")
    ExitApp(2)
}
SplitPath(A_Args[1], , &sourceDir)
dll := (sourceDir != "" ? sourceDir : ".") "\forma_pixels.dll"
dll := FileExist(dll) ? dll : ""
if (!dll && A_Args.Length = 2) {
    FileAppend("FAIL: forma_pixels.dll is missing from the extracted package`n", "**", "UTF-8-RAW")
    ExitApp(1)
}
SetTitleMatchMode(3)
scenarios := dll ? ["clean", "upgrade", "exe-only", "invalid-dll"] : ["clean", "upgrade"]
for scenario in scenarios {
    code := TestPortableExe(A_Args[1], scenario, dll)
    if code
        ExitApp(code)
}
ExitApp(0)

TestPortableExe(source, scenario, dll) {
    pid := 0, code := 0
    scratch := A_Temp "\FORMA тест EXE " ProcessExist() "-" A_TickCount
    folder := scratch "\portable", launchDir := scratch "\working-dir"
    logPath := folder "\run.log", ini := folder "\forma.ini"
    try {
        if !RegExMatch(FileGetVersion(source), "^(\d+\.\d+\.\d+)\.0$", &version)
            throw Error("У FORMA.exe нет ожидаемой версии файла")
        DirCreate(folder)
        DirCreate(launchDir)
        exe := folder "\FORMA.exe"
        FileCopy(source, exe)
        backend := ""
        if dll {
            if (scenario = "clean" || scenario = "upgrade") {
                FileCopy(dll, folder "\forma_pixels.dll")
                backend := "Rust DLL (ABI 1)"
            } else {
                ; An unrelated working directory may contain even a valid DLL.
                ; FORMA must ignore it and keep working with just the EXE.
                FileCopy(dll, launchDir "\forma_pixels.dll")
                if (scenario = "invalid-dll")
                    FileAppend("Not a Windows DLL", folder "\forma_pixels.dll", "UTF-8-RAW")
                backend := "AutoHotkey (резерв)"
            }
        }
        legacy := scenario = "upgrade" ? SeedLegacyProfile(folder, ini, logPath) : 0
        savedLog := legacy ? legacy.log : ""
        ; Даже при ином рабочем каталоге данные должны оставаться рядом с EXE.
        Run('"' exe '" /ErrorStdOut=UTF-8', launchDir, , &pid)
        hwnd := WinWait("FORMA v" version[1] " — панель управления ahk_pid " pid, , 20)
        if !hwnd
            throw Error("Основное окно EXE не появилось")
        text := WaitForPortableLog(logPath, "Готов к работе: проверка окна и HUD", savedLog)
        for required in ["=== Запуск: FORMA v" version[1] " · EXE «FORMA.exe»", "DryRun (без нажатий)", "горячие клавиши:"]
            PortableCheck(InStr(text, required), "Нет записи в свежей части run.log: " required)
        CheckPortableLog(text)
        if (A_Args.Length = 2 && VerCompare(version[1], "11.0.14") >= 0)
            PortableCheck(InStr(text, "сохранить пару DryRun ^+F5"), "EXE не зарегистрировал клавишу сохранения пары")
        if backend
            PortableCheck(InStr(text, "Пиксельные сканы: " backend), "Бэкенд не подтверждён в журнале: " backend)
        if (backend && A_Args.Length = 2)
            PortableCheck(InStr(text, "Боевой скан: " backend), "Бэкенд боевого скана не подтверждён: " backend)

        win := "ahk_id " hwnd
        if legacy {
            CheckLoadedLegacyProfile(win, text, version[1], pid, ini)
            CheckPortableJournal(win, logPath, ini)
        }
        ; Меняем тему через нативный список только в окне тестового EXE.
        ClickPortableButton(win, "Настройки")
        ChoosePortableOption(win, "Светлая")
        deadline := A_TickCount + 4000
        while (A_TickCount < deadline && IniRead(ini, "ui", "theme", "") != "light")
            Sleep(80)
        PortableCheck(IniRead(ini, "ui", "theme", "") = "light", "EXE не сохранил тему рядом с собой")

        ClickPortableButton(win, "Проверка запуска")
        WaitForPortableText(win, "Если нужны подробности", true)
        ClickPortableButton(win, "Сводка запуска  ›")
        report := WaitForPortableText(win, "Окно Fortnite:")
        for required in ["EXE · 64 бит", "DryRun: включён", "Сеанс: СТОП", "Пробный кадр: не проверялся"
            , "11 зарегистрировано · аварийный Esc: да", "run.log: найден", "forma.ini: найден"]
            PortableCheck(InStr(report, required), "Нет значения в сводке запуска: " required)
        if legacy
            PortableCheck(InStr(report, "Режим: AFK-очередь"), "Не загружен прежний режим в сводку")
        if backend
            PortableCheck(InStr(report, "Пиксельные сканы: " backend), "Бэкенд не указан в сводке: " backend)
        if (backend && A_Args.Length = 2)
            PortableCheck(InStr(report, "Боевой скан: " backend), "Бэкенд боевого скана не подтверждён: " backend)

        ClosePortableExe(pid)
        pid := 0
        text := FileRead(logPath, "UTF-8")
        CheckPortableLog(SubStr(text, StrLen(savedLog) + 1))
        PortableCheck(!FileExist(launchDir "\run.log") && !FileExist(launchDir "\forma.ini")
            , "Данные созданы в рабочем каталоге вместо папки EXE")
        if legacy {
            PortableCheck(SubStr(text, 1, StrLen(savedLog)) == savedLog, "Прежний журнал перезаписан")
            for path, data in legacy.files
                PortableCheck(FileExist(path) && FileGetSize(path) = data.size && FileRead(path, "UTF-8") == data.text
                    , "Прежний файл изменился или исчез: " data.name)
            for setting in legacy.ini {
                actual := IniRead(ini, setting[1], setting[2], "<missing>")
                PortableCheck(actual == setting[3], "Не сохранён раздел [" setting[1] "] " setting[2])
            }
            FileAppend("OK: FORMA " version[1] " EXE x64 upgrade · режим, таймеры, клавиши, статистика и прежние файлы"
                . (backend ? " · " backend : "") "`n", "*", "UTF-8-RAW")
        } else {
            FileAppend("OK: FORMA " version[1] " EXE x64 " scenario " · DryRun, сводка, локальные run.log и forma.ini"
                . (backend ? " · " backend : "") "`n", "*", "UTF-8-RAW")
        }
    } catch as e {
        FileAppend("FAIL (" scenario "): " e.Message " (line " e.Line ")`n" e.Stack "`n", "**", "UTF-8-RAW")
        ; Выводим только ошибки запуска из изолированного журнала теста.
        try {
            for line in StrSplit(FileRead(logPath, "UTF-8"), "`n", "`r") {
                if RegExMatch(line, "Не удалось открыть основную панель|\[!!\] ОШИБКА|НЕ назначены:|Esc не назначен:")
                    FileAppend(line "`n", "**", "UTF-8-RAW")
            }
        }
        code := 1
    } finally {
        if pid && ProcessExist(pid) {
            try ProcessClose(pid)
            try ProcessWaitClose(pid, 5)
        }
        try DirDelete(scratch, true)
    }
    return code
}

SeedLegacyProfile(folder, ini, logPath) {
    ; Синтетический профиль формата v11.0.11, без [ui], URL и флага автозапуска.
    settings := [["mode", "botMode", "queue"], ["mode", "dryRun", "1"], ["mode", "cloudGaming", "0"], ["mode", "perfProfile", "balanced"]
        , ["keys", "start", "F10"], ["keys", "dry", "^F9"], ["keys", "menu", "^F1"], ["keys", "cover", "v"]
        , ["afk", "matchMaxMin", "17.25"], ["afk", "lobbyDelaySec", "37"], ["afk", "stopAfterMin", "77.5"]
        , ["afk", "maxRounds", "13"], ["afk", "macroInQueue", "0"], ["afk", "sleepAction", "wait"]
        , ["mode", "teamSafe", "1"], ["mode", "squadAutoLeave", "1"], ["mode", "bg", "1"], ["mode", "smartRestore", "1"]
        , ["coords", "coordRefW", "1600"], ["coords", "coordRefH", "900"], ["coords", "playNormX", "0.13753"]
        , ["xp", "xpAction", "hold_lmb"], ["xp", "xpActionSec", "41"], ["xp", "coinRemindMin", "2.75"]
        , ["webhook", "saveUrl", "0"], ["webhook", "onToken", "0"], ["webhook", "onStop", "0"], ["webhook", "onRound", "1"]
        , ["stats", "totalRounds", "43"], ["stats", "totalRuntimeSec", "90061"], ["stats", "totalTokens", "7"]
        , ["stats", "totalChests", "121"], ["legacy", "keep", "forma-upgrade-fixture"]]
    for setting in settings
        IniWrite(setting[3], ini, setting[1], setting[2])
    FileAppend("=== Запуск: FORMA v11.0.11 (тестовый журнал) ===`nГотов к работе: проверка окна и HUD`n", logPath, "UTF-8")
    files := Map()
    for fixture in [["run.log.prev", "Предыдущий журнал FORMA (тест)`n"]
        , ["ЖЕТОН_НАЙДЕН.txt", "Старая находка FORMA (тест)`n"
            . "2026-11-18 12:31:14  Жетон пиратского магазина (0.5, 0.4) (сессия: 1, всего: 7)`n"]
        , ["macro.txt", "# FORMA-MACRO v1`n30|mv|1|0`n"]] {
        path := folder "\" fixture[1]
        FileAppend(fixture[2], path, "UTF-8")
        files[path] := {name:fixture[1], text:FileRead(path, "UTF-8"), size:FileGetSize(path)}
    }
    return {ini:settings, log:FileRead(logPath, "UTF-8"), files:files}
}

CheckLoadedLegacyProfile(win, text, version, pid, ini) {
    for required in ["режим: AFK-очередь (цикл матчей)", "старт/стоп F10 · DryRun ^F9", "меню ^F1 ·"
        , "Накопительная статистика: раундов 43 · наработка 1 д 1 ч 1 м · жетонов 7 · [E] 121 ("
        , "Загружен пользовательский маршрут macro.txt: 1 шагов"]
        PortableCheck(InStr(text, required), "Прежние данные не загружены: " required)
    ClickPortableButton(win, "Настройки")
    stop := FindPortableChoice(win, "Свой лимит: 77.5 мин")
    bg := FindPortableChoice(win, "Клавиши и клики меню")
    for selection in [stop, bg]
        PortableCheck(SendMessage(0x147, 0, 0, , "ahk_id " selection.hwnd) = selection.index, "список не отобразил значение старого профиля")
    CheckPortableSettingFinder(win, version, pid, ini)
    ClickPortableButton(win, "Дополнительные настройки  ›")
    WaitForPortableText(win, "Матчи и лимиты…", true)
    ClickPortableButton(win, "Матчи и лимиты…")
    dialog := WinWait("FORMA v" version " — дополнительные настройки ahk_pid " pid, , 4)
    PortableCheck(dialog, "не открылся диалог с точными лимитами")
    CheckPortableNumericFields(dialog, [17.25, 37, 77.5, 13], "Старые лимиты")
    CheckPortableAfkTabs(win, dialog, ini)
    HidePortableDialog(dialog)
    ClickPortableButton(win, "Координаты кнопок  ›")
    ChoosePortableOption(win, "База профиля")
    WaitForPortableText(win, "База профиля: 1600 × 900", true)
    ClickPortableButton(win, "Изменить точки…")
    PortableCheck(WinWait("ahk_id " dialog, , 4), "не открылся редактор координат")
    WaitForPortableText("ahk_id " dialog, "Базовое разрешение:", true)
    CheckPortableNumericFields(dialog, [Round(0.13753 * 1600)], "Старая точка «Играть»")
    afk := IniRead(ini, "afk"), mode := IniRead(ini, "mode")
    ClickPortableButton("ahk_id " dialog, "Сохранить координаты")
    WaitForPortableText("ahk_id " dialog, "Координаты сохранены.", true)
    PortableCheck(IniRead(ini, "afk") == afk && IniRead(ini, "mode") == mode, "сохранение координат не меняет лимиты или режим")
    rawPoint := IniRead(ini, "coords", "playNormX")
    PortableCheck(rawPoint == "0.13753", "точное значение ненастроенной точки не перезаписывается: " rawPoint)
    HidePortableDialog(dialog)
    ClickPortableButton(win, "‹  Дополнительно")
    WaitForPortableText(win, "XP, маршрут и Discord…", true)
    ClickPortableButton(win, "XP, маршрут и Discord…")
    extra := WinWait("FORMA v" version " — XP, маршрут и Discord ahk_pid " pid, , 4)
    PortableCheck(extra, "не открылись дополнительные инструменты")
    WaitForPortableText("ahk_id " extra, "Маршрут загружен · шагов: 1", true)
    WaitForPortableText("ahk_id " extra, "Сохранить повтор", true)
    HidePortableDialog(extra)
    CheckPortableShortcuts(win, pid, ini)
    CheckPortableFindings(win, ini)
}

CheckPortableSettingFinder(win, version, pid, ini) {
    savedIni := FileRead(ini)
    ClickPortableButton(win, "Найти настройку…")
    WaitForPortableText(win, "Поиск настроек", true)
    WaitForPortableText(win, "Найдено разделов: 10", true)
    search := FindVisiblePortableControl(win, "Edit")
    results := FindVisiblePortableControl(win, "ListBox")
    ControlSetText("ПРОФИЛЬ cpu", search)
    WaitForPortableText(win, "Найдено разделов: 1", true)
    PortableCheck(SendMessage(0x18B, 0, 0, , "ahk_id " results) = 1, "поиск в EXE находит вкладку по словам и синониму") ; LB_GETCOUNT
    ClickPortableButton(win, "Открыть раздел")
    dialog := WinWait("FORMA v" version " — дополнительные настройки ahk_pid " pid, , 4)
    PortableCheck(dialog, "поиск не открыл диалог дополнительных настроек")
    WaitForPortableText("ahk_id " dialog, "Сохранить параметры окна", true)
    FindPortableChoice("ahk_id " dialog, "Сбалансированный (85 мс)")
    HidePortableDialog(dialog)
    PortableCheck(ControlGetText(search) == "ПРОФИЛЬ cpu", "закрытие вкладки оставляет запрос")
    ControlSetText("вебхук", search)
    WaitForPortableText(win, "Адрес вебхука, события")
    ClickPortableButton(win, "Открыть раздел")
    extra := WinWait("FORMA v" version " — XP, маршрут и Discord ahk_pid " pid, , 4)
    PortableCheck(extra, "поиск не открыл инструменты XP, маршрута и Discord")
    WaitForPortableText("ahk_id " extra, "Сохранить уведомления", true)
    HidePortableDialog(extra)
    ClickPortableButton(win, "‹  К настройкам")
    WaitForPortableText(win, "Когда игра не в фокусе", true)
    PortableCheck(FileRead(ini) == savedIni, "переходы из поиска не меняют старый профиль")
}

CheckPortableFindings(win, ini) {
    ClickPortableButton(win, "Находки")
    WaitForPortableText(win, "Всего: 7", true)
    WaitForPortableText(win, "Старая находка FORMA (тест)")
    edits := FindPortableSearchEdits(win), savedIni := FileRead(ini)
    ControlSetText("2026-11-18 12:31", edits.search)
    WaitForPortableText(win, "По запросу: 1 из 2 · показано 1")
    PortableCheck(InStr(ControlGetText(edits.view), "Жетон пиратского магазина") && !InStr(ControlGetText(edits.view), "Старая находка")
        , "дата фильтрует сохранённую историю в EXE")
    ClickPortableButton(win, "Прочие записи · 0")
    WaitForPortableText(win, "В выбранной категории нет совпадений")
    ControlSetText("FORMA (ТЕСТ)", edits.search)
    WaitForPortableText(win, "По запросу: 1 из 2 · показано 1")
    PortableCheck(ControlGetText(edits.view) == "Старая находка FORMA (тест)", "текстовый поиск сочетает категорию со старым форматом")
    ClickPortableButton(win, "Обновить")
    button := ControlGetHwnd("Найти файл", win)
    PortableCheck(DllCall("user32\IsWindowEnabled", "Ptr", button, "Int") && ControlGetText(edits.search) == "FORMA (ТЕСТ)"
        && ControlGetText(edits.view) == "Старая находка FORMA (тест)" && FileRead(ini) == savedIni
        , "обновление истории не сбрасывает поиск, не меняет профиль и позволяет найти файл")
    WaitForPortableText(win, "Всего: 7", true)
}

FindPortableSearchEdits(win) {
    search := 0, view := 0
    for control in WinGetControlsHwnd(win) {
        target := "ahk_id " control
        if (WinGetClass(target) != "Edit" || !DllCall("user32\IsWindowVisible", "Ptr", control, "Int"))
            continue
        if (WinGetStyle(target) & 0x800) ; ES_READONLY
            view := control
        else
            search := control
    }
    PortableCheck(search && view, "видны поиск и список")
    return {search:search, view:view}
}

CheckPortableJournal(win, logPath, ini) {
    ClickPortableButton(win, "Журнал")
    WaitForPortableText(win, "Готов к работе: проверка окна и HUD — «Проверка запуска»")
    edits := FindPortableSearchEdits(win), search := edits.search, view := edits.view
    clipboard := ClipboardAll(), savedLog := FileRead(logPath, "UTF-8"), savedIni := FileRead(ini)
    try {
        ControlSetText("Готов к работе", search)
        WaitForPortableText(win, "Показано: 1 из ")
        shown := StrReplace(ControlGetText(view), "`r")
        PortableCheck(InStr(shown, "— «Проверка запуска»") && !InStr(shown, "=== Запуск:")
            , "поиск работает по текущему запуску, а не по старому run.log")
        ClickPortableButton(win, "Автообновление")
        WaitForPortableText(win, "Просмотр зафиксирован")
        ClickPortableButton(win, "Копировать показанное")
        WaitForPortableText(win, "Скопировано событий: 1.")
        PortableCheck(StrReplace(A_Clipboard, "`r") == shown, "EXE копирует только результат поиска")
        ClickPortableButton(win, "К новым")
        ChoosePortableOption(win, "Предупреждения и ошибки")
        WaitForPortableText(win, "По запросу ничего не найдено.", true)
        button := ControlGetHwnd("Копировать показанное", win)
        PortableCheck(!DllCall("user32\IsWindowEnabled", "Ptr", button, "Int") && ControlGetText(search) = "Готов к работе"
            && StrReplace(A_Clipboard, "`r") == shown && FileRead(logPath, "UTF-8") == savedLog && FileRead(ini) == savedIni
            , "фильтр и копия не применяют настройки, не перезаписывают журнал и не копируют подсказку")
    } finally A_Clipboard := clipboard
}

CheckPortableAfkTabs(win, dialog, ini) {
    target := "ahk_id " dialog, edit := 0
    for control in WinGetControlsHwnd(target) {
        if (WinGetClass("ahk_id " control) = "Edit" && DllCall("user32\IsWindowVisible", "Ptr", control, "Int")
            && ControlGetText(control) = "17.25") {
            edit := control
            break
        }
    }
    PortableCheck(edit, "не найден старый лимит матча")
    before := FileRead(ini)
    ControlSetText("?", edit)
    ClickPortableButton(target, "Сохранить лимиты")
    WaitForPortableText(target, "Введите число:")
    PortableCheck(FileRead(ini) == before, "ошибочный лимит не меняет профиль")
    coords := IniRead(ini, "coords"), keys := IniRead(ini, "keys"), xp := IniRead(ini, "xp")
    ClickPortableButton(win, "Окно и ЦП…")
    profile := FindPortableChoice(target, "Сбалансированный (85 мс)")
    PortableCheck(SendMessage(0x147, 0, 0, , "ahk_id " profile.hwnd) = profile.index
        && ControlGetText(edit) = "?", "профиль ЦП загружен и открытие другой вкладки не стирает черновик")
    for item in [["Экономия ЦП (150 мс)", "low_cpu"], ["Сбалансированный (85 мс)", "balanced"]] {
        ChoosePortableOption(target, item[1])
        WaitForPortableText(target, "Сохраняет только эту вкладку.", true)
        ClickPortableButton(target, "Сохранить параметры окна")
        WaitForPortableText(target, "Параметры окна и ЦП сохранены.", true)
        PortableCheck(IniRead(ini, "mode", "perfProfile") = item[2] && IniRead(ini, "afk", "sleepAction") = "wait"
            && IniRead(ini, "afk", "matchMaxMin") = "17.25" && IniRead(ini, "afk", "stopAfterMin") = "77.5"
            && IniRead(ini, "coords") == coords && IniRead(ini, "keys") == keys && IniRead(ini, "xp") == xp
            , "EXE сохраняет окно независимо от ошибочных лимитов и не пишет другие вкладки")
    }
    ClickPortableButton(win, "Матчи и лимиты…")
    WaitForPortableText(target, "Введите число:")
    PortableCheck(ControlGetText(edit) = "?", "ошибку видно при возвращении к лимитам")
}

CheckPortableShortcuts(win, pid, ini) {
    ClickPortableButton(win, "Горячие клавиши…")
    dialog := WinWait("FORMA — горячие клавиши ahk_pid " pid, , 4)
    PortableCheck(dialog, "не открылся редактор клавиш")
    keyWin := "ahk_id " dialog
    WaitForPortableText(keyWin, "Сейчас: F10", true)
    edits := []
    for control in WinGetControlsHwnd(keyWin) {
        if (WinGetClass("ahk_id " control) = "Edit" && DllCall("user32\IsWindowVisible", "Ptr", control, "Int"))
            edits.Push(control)
    }
    PortableCheck(edits.Length = 1 && ControlGetText(edits[1]) = "F10", "по умолчанию одно поле с прежней клавишей старта")
    edit := edits[1], iniBefore := FileRead(ini)
    ChoosePortableOption(keyWin, "Показать / скрыть панель · Ctrl+F1")
    WaitForPortableText(keyWin, "Сейчас: Ctrl+F1", true)
    PortableCheck(ControlGetText(edit) = "^F1", "перенесённая комбинация показана без изменения формата")
    ChoosePortableOption(keyWin, "Старт / стоп · F10")
    WaitForPortableText(keyWin, "Сейчас: F10", true)
    ControlSetText("!^q", edit)
    WaitForPortableText(keyWin, "фиксированная команда")
    save := ControlGetHwnd("Сохранить комбинацию", keyWin)
    PortableCheck(!DllCall("user32\IsWindowEnabled", "Ptr", save, "Int") && FileRead(ini) == iniBefore
        , "конфликт с выходом не сохраняется в EXE")

    ; Синтаксис разбирается, но AHK не регистрирует колесо как префикс комбинации.
    ControlSetText("WheelDown & F12", edit)
    WaitForPortableText(keyWin, "По умолчанию: F8.")
    ClickPortableButton(keyWin, "Сохранить комбинацию")
    WaitForPortableText(keyWin, "Прежнее назначение сохранено.")
    PortableCheck(FileRead(ini) == iniBefore, "ошибка регистрации не заменяет прежнее назначение")

    ClickPortableButton(keyWin, "По умолчанию")
    WaitForPortableText(keyWin, "По умолчанию: F8.")
    PortableCheck(ControlGetText(edit) = "F8" && FileRead(ini) == iniBefore, "стандартная клавиша сначала только подставляется")
    for item in [["F8", "F8", "Сохранено: F8."], ["Ctrl+F12", "^F12", "Сохранено: Ctrl+F12."]
        , ["", "", "Действие отключено."], ["F10", "F10", "Сохранено: F10."]] {
        ControlSetText(item[1], edit)
        WaitForPortableText(keyWin, "По умолчанию: F8.")
        ClickPortableButton(keyWin, "Сохранить комбинацию")
        WaitForPortableText(keyWin, item[3])
        PortableCheck(IniRead(ini, "keys", "start", "не найдено") = item[2] && IniRead(ini, "keys", "dry") = "^F9"
            && IniRead(ini, "keys", "menu") = "^F1" && IniRead(ini, "keys", "cover") = "v" && IniRead(ini, "mode", "botMode") = "queue"
            && Number(IniRead(ini, "afk", "stopAfterMin")) = 77.5, "EXE сохраняет только выбранную клавишу")
    }
    HidePortableDialog(dialog)
}

HidePortableDialog(dialog) {
    PostMessage(0x10, 0, 0, , "ahk_id " dialog) ; WM_CLOSE: скрываем только отдельный диалог.
    deadline := A_TickCount + 4000
    while (DllCall("user32\IsWindowVisible", "Ptr", dialog, "Int") && A_TickCount < deadline)
        Sleep(40)
    PortableCheck(!DllCall("user32\IsWindowVisible", "Ptr", dialog, "Int"), "диалог не скрылся")
}

CheckPortableNumericFields(dialog, expected, fields) {
    deadline := A_TickCount + 4000
    while (A_TickCount < deadline) {
        numbers := [], allText := ""
        for control in WinGetControlsHwnd("ahk_id " dialog) {
            if (WinGetClass("ahk_id " control) != "Edit" || !DllCall("user32\IsWindowVisible", "Ptr", control, "Int"))
                continue
            text := ControlGetText(control)
            allText .= "[" text "] "
            if IsNumber(text)
                numbers.Push(Number(text))
        }
        missing := 0
        for wanted in expected {
            matched := false
            for value in numbers {
                if (value = wanted) {
                    matched := true
                    break
                }
            }
            missing += !matched
        }
        if !missing
            return
        Sleep(80)
    }
    throw Error("Не отображаются ожидаемые поля («" fields "»): " allText)
}

WaitForPortableLog(path, marker, savedLog) {
    deadline := A_TickCount + 8000
    while (A_TickCount < deadline) {
        if FileExist(path) {
            text := FileRead(path, "UTF-8")
            PortableCheck(SubStr(text, 1, StrLen(savedLog)) == savedLog, "Прежний журнал перезаписан при запуске")
            current := SubStr(text, StrLen(savedLog) + 1)
            if InStr(current, marker)
                return current
        }
        Sleep(80)
    }
    throw Error("Нет новой записи о готовности в run.log")
}

CheckPortableLog(text) {
    for unexpected in ["Не удалось открыть основную панель", "подготовка запуска", "[!!] ОШИБКА"
        , "НЕ назначены:", "Esc не назначен:"]
        PortableCheck(!InStr(text, unexpected), "Неожиданная запись: " unexpected)
}

ClickPortableButton(win, caption) {
    WinActivate(win)
    button := FindVisiblePortableControl(win, "Button", caption)
    SendMessage(0xF5, 0, 0, , "ahk_id " button) ; BM_CLICK
}

FindVisiblePortableControl(win, className, caption := "") {
    ; Разные страницы могут иметь кнопки с одинаковой подписью.
    for control in WinGetControlsHwnd(win) {
        if (WinGetClass("ahk_id " control) = className && DllCall("user32\IsWindowVisible", "Ptr", control, "Int")
            && (caption = "" || ControlGetText(control) == caption))
            return control
    }
    throw Error("Нет видимого элемента " className " «" caption "»")
}

ChoosePortableOption(win, label) {
    selection := FindPortableChoice(win, label)
    SendMessage(0x14E, selection.index, 0, , "ahk_id " selection.hwnd) ; CB_SETCURSEL
    id := DllCall("user32\GetDlgCtrlID", "Ptr", selection.hwnd, "Int")
    PostMessage(0x111, 0x10000 | id, selection.hwnd, , win) ; WM_COMMAND / CBN_SELCHANGE
}

FindPortableChoice(win, label) {
    deadline := A_TickCount + 4000
    while (A_TickCount < deadline) {
        for control in WinGetControlsHwnd(win) {
            target := "ahk_id " control
            if (WinGetClass(target) != "ComboBox" || !DllCall("user32\IsWindowVisible", "Ptr", control, "Int"))
                continue
            index := SendMessage(0x158, -1, StrPtr(label), , target) ; CB_FINDSTRINGEXACT
            if (index >= 0 && index < SendMessage(0x146, 0, 0, , target))
                return {hwnd:control, index:index}
        }
        Sleep(80)
    }
    throw Error("Нет видимого списка с пунктом: " label)
}

WaitForPortableText(win, expected, exact := false) {
    deadline := A_TickCount + 4000
    while (A_TickCount < deadline) {
        for control in WinGetControlsHwnd(win) {
            if !DllCall("user32\IsWindowVisible", "Ptr", control, "Int")
                continue
            text := ControlGetText(control)
            if (exact ? text == expected : InStr(text, expected))
                return text
        }
        Sleep(80)
    }
    throw Error("Нет текста в открытой панели: " expected)
}

ClosePortableExe(pid) {
    ; WM_CLOSE скрытого главного окна AHK вызывает OnExit, в отличие от
    ; закрытия видимой панели (она уходит в трей) и принудительного ProcessClose.
    hidden := DetectHiddenWindows(true)
    try {
        hwnd := WinExist("ahk_class AutoHotkey ahk_pid " pid)
        PortableCheck(hwnd, "Не найдено главное окно процесса для штатного выхода")
        PostMessage(0x10, 0, 0, , "ahk_id " hwnd)
    } finally DetectHiddenWindows(hidden)
    PortableCheck(!ProcessWaitClose(pid, 8), "Процесс не завершился штатно")
}

PortableCheck(ok, message) {
    if !ok
        throw Error(message, -1)
}
