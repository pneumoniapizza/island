pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Wallpaper library + switcher. Sets the wallpaper, then runs matugen so
// ~/.config/quickshell/colors.json (and everything else you template) re-themes.
// The matugen choices made in the switcher (mode, scheme, contrast, accent) are
// remembered in ~/.local/state/island/matugen.json.
Singleton {
    id: root

    // settings live in settings.json (see Config.qml)
    readonly property string dir: Config.wallpaperDir
    readonly property var setter: Config.wallpaperSetter

    // ---- matugen options (UI-editable) ----
    property string mode: Config.matugenMode      // dark | light
    property string scheme: Config.matugenScheme  // "" = matugen default (tonal spot)
    property real contrast: Config.matugenContrast // -1 .. 1
    property string accent: ""                    // "" = from the wallpaper, else "#rrggbb"

    readonly property var schemes: [
        { id: "scheme-tonal-spot",  name: "Tonal" },
        { id: "scheme-content",     name: "Content" },
        { id: "scheme-expressive",  name: "Expressive" },
        { id: "scheme-fidelity",    name: "Fidelity" },
        { id: "scheme-fruit-salad", name: "Fruit" },
        { id: "scheme-monochrome",  name: "Mono" },
        { id: "scheme-neutral",     name: "Neutral" },
        { id: "scheme-rainbow",     name: "Rainbow" }
    ]
    readonly property string schemeId: scheme !== "" ? scheme : "scheme-tonal-spot"
    readonly property string schemeLabel: {
        const s = schemes.find(x => x.id === schemeId)
        return s ? s.name : schemeId
    }
    readonly property string contrastLabel: (contrast >= 0 ? "+" : "") + contrast.toFixed(1)

    property var files: []
    property string current: ""
    property bool busy: false
    property string error: ""

    // ---- online (Wallhaven, SFW only) ----
    property bool online: false
    property var results: []          // [{ thumb, full }]
    property string query: ""         // "" = random
    readonly property bool fetching: searchProc.running
    readonly property bool downloading: getProc.running

    // what the switcher shows: local paths, or online results
    readonly property var items: online ? results : files
    readonly property int index: items.findIndex(i => localPath(i) === current)
    readonly property string status: error !== "" ? error
                                   : downloading ? "Downloading…"
                                   : busy ? "Applying…"
                                   : fetching ? "Searching Wallhaven…"
                                   : online ? results.length + " from Wallhaven"
                                   : files.length + (files.length === 1 ? " image" : " images")

    function localPath(item) {
        if (!item) return ""
        return typeof item === "string" ? item : dir + "/wallhaven/" + item.full.split("/").pop()
    }
    function thumb(item) {
        if (!item) return ""
        return typeof item === "string" ? "file://" + item : item.thumb
    }
    function use(item) {
        if (!item) return
        if (typeof item === "string") apply(item)
        else download(item)
    }

    function setOnline(on) {
        online = on
        error = ""
        if (!on) refresh()
        else if (results.length === 0) search(query)
    }

    property bool _again: false
    function search(q) {
        if (q.trim() !== query) { query = q.trim(); _page = 1 }
        error = ""
        if (searchProc.running) { _again = true; return }
        let url = "https://wallhaven.cc/api/v1/search?purity=100&categories=110&atleast=1920x1080&ratios=16x9,16x10"
        url += query === "" ? "&sorting=random" : "&sorting=relevance&page=" + _page + "&q=" + encodeURIComponent(query)
        searchProc.command = ["curl", "-fsS", "--max-time", "15", url]
        searchProc.running = true
    }
    // new batch: random again, or the next page of a search
    property int _page: 1
    function more() {
        if (query === "") { search(""); return }
        if (searchProc.running) return
        _page += 1
        search(query)
    }

    Process {
        id: searchProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._again || text === "") return
                try {
                    root.results = JSON.parse(text).data.map(d => ({ thumb: d.thumbs.large, full: d.path }))
                } catch (e) { root.error = "Bad reply from Wallhaven" }
            }
        }
        onExited: (code, status) => { if (code !== 0) root.error = "Wallhaven unreachable" }
        onRunningChanged: {
            if (running || !root._again) return
            root._again = false
            root.search(root.query)
        }
    }

    // download once into <dir>/wallhaven, then apply like any local file
    property var _nextGet: null
    function download(item) {
        error = ""
        if (getProc.running) { _nextGet = item; return }
        getProc.target = localPath(item)
        getProc.command = ["sh", "-c",
            "[ -s \"$2\" ] || { mkdir -p \"${2%/*}\" && curl -fsSL --max-time 60 -o \"$2.part\" \"$1\" && mv \"$2.part\" \"$2\"; }",
            "sh", item.full, getProc.target]
        getProc.running = true
    }
    Process {
        id: getProc
        property string target: ""
        property bool ok: false
        onExited: (code, status) => {
            ok = code === 0
            if (!ok) root.error = "Download failed"
        }
        onRunningChanged: {
            if (running) return
            if (root._nextGet) {
                const n = root._nextGet
                root._nextGet = null
                root.download(n)
            } else if (ok) {
                root.apply(target)
                root.refresh()
            }
        }
    }

    function baseName(p) {
        if (!p) return ""
        const f = p.split("/").pop()
        const i = f.lastIndexOf(".")
        return i > 0 ? f.slice(0, i) : f
    }

    // ---- scan folder ----
    Process {
        id: lister
        command: ["sh", "-c", "find -L \"$1\" -maxdepth 3 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) 2>/dev/null | sort", "sh", root.dir]
        stdout: StdioCollector {
            onStreamFinished: root.files = text.split("\n").filter(l => l.length > 0)
        }
    }
    function refresh() { lister.running = true }
    Component.onCompleted: refresh()

    // ---- remember the current wallpaper + matugen choices ----
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/island/wallpaper"
        printErrors: false
        onLoaded: root.current = text().trim()
    }
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/island/matugen.json"
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(text())
                if (o.mode === "dark" || o.mode === "light") root.mode = o.mode
                if (typeof o.scheme === "string") root.scheme = o.scheme
                if (typeof o.contrast === "number") root.contrast = Math.max(-1, Math.min(1, o.contrast))
                if (typeof o.accent === "string") root.accent = o.accent
            } catch (e) {}
        }
    }
    Process { id: saver }
    Process { id: optSaver }
    function _save(p) {
        saver.command = ["sh", "-c", "mkdir -p \"$HOME/.local/state/island\" && printf %s \"$1\" > \"$HOME/.local/state/island/wallpaper\"", "sh", p]
        saver.running = true
    }
    function _saveOpts() {
        const o = JSON.stringify({ mode: mode, scheme: scheme, contrast: contrast, accent: accent })
        optSaver.command = ["sh", "-c", "mkdir -p \"$HOME/.local/state/island\" && printf %s \"$1\" > \"$HOME/.local/state/island/matugen.json\"", "sh", o]
        optSaver.running = true
    }

    // ---- apply (setter + matugen, each keeps only the latest queued request) ----
    property string _pendingSet: ""
    property string _pendingMat: ""
    property bool _queued: false

    Process {
        id: setProc
        onExited: (code, status) => { if (code !== 0) root.error = "Setter failed (is " + (root.setter[0] || "it") + " running?)" }
        onRunningChanged: {
            if (running || root._pendingSet === "") return
            const p = root._pendingSet
            root._pendingSet = ""
            root._runSet(p)
        }
    }
    Process {
        id: matProc
        onExited: (code, status) => { if (code !== 0) root.error = "matugen failed" }
        onRunningChanged: {
            if (running) return
            if (root._queued) {
                root._queued = false
                root._runMat(root._pendingMat)
            } else {
                root.busy = false
            }
        }
    }
    Timer { interval: 20000; running: root.busy; onTriggered: root.busy = false }

    function _runSet(p) {
        setProc.command = setter.map(a => a === "%f" ? p : a)
        setProc.running = true
    }
    function _runMat(p) {
        const c = ["matugen"]
        if (accent !== "") c.push("color", "hex", accent)
        else c.push("image", p)
        c.push("-m", mode)
        if (scheme !== "") c.push("-t", scheme)
        if (Math.abs(contrast) > 0.001) c.push("--contrast", contrast.toFixed(2))
        matProc.command = c
        matProc.running = true
    }
    function _rerun() {
        if (current === "" && accent === "") return
        error = ""
        busy = true
        if (matProc.running) { _pendingMat = current; _queued = true } else _runMat(current)
    }

    function apply(p) {
        if (!p) return
        current = p
        error = ""
        busy = true
        _save(p)
        if (setProc.running) _pendingSet = p; else _runSet(p)
        if (matProc.running) { _pendingMat = p; _queued = true } else _runMat(p)
    }

    // ---- option setters (each one re-themes with the current wallpaper) ----
    function setMode(m) {
        if (m !== "dark" && m !== "light") return
        mode = m
        _saveOpts()
        _rerun()
    }
    function setScheme(s) {
        scheme = s
        _saveOpts()
        _rerun()
    }
    function setAccent(hex) {
        accent = hex
        _saveOpts()
        _rerun()
    }
    function setContrast(v) {
        contrast = Math.max(-1, Math.min(1, Math.round(v * 10) / 10))
        contrastTimer.restart()        // sliders fire a lot: only theme once it settles
    }
    Timer { id: contrastTimer; interval: 280; onTriggered: { root._saveOpts(); root._rerun() } }

    function resetStyle() {
        scheme = Config.matugenScheme
        contrast = Config.matugenContrast
        accent = ""
        _saveOpts()
        _rerun()
    }

    function restore() { if (current !== "") apply(current) }

    function step(d) {
        if (files.length === 0) return
        const i = index < 0 ? 0 : (index + d + files.length) % files.length
        apply(files[i])
    }
    function next() { step(1) }
    function prev() { step(-1) }
    function random() {
        if (files.length === 0) return
        let i = Math.floor(Math.random() * files.length)
        if (files.length > 1 && files[i] === current) i = (i + 1) % files.length
        apply(files[i])
    }
}
