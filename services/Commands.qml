pragma Singleton
import QtQuick
import Quickshell

// Launcher extras: ">" runs shell actions (the same ones IPC exposes), "=" is a calculator.
Singleton {
    id: root

    function page(p) { return () => Ui.openRequested(p) }

    // add your own here: { name, sub, sym, run: arg => ... }
    readonly property var list: [
        { name: "apps",      sub: "Open the app launcher",        sym: "apps",                run: page("launcher") },
        { name: "wallpaper", sub: "Wallpaper switcher",           sym: "wallpaper",           run: page("walls") },
        { name: "random",    sub: "Random wallpaper",             sym: "shuffle",             run: () => Wallpapers.random() },
        { name: "next",      sub: "Next wallpaper",               sym: "skip_next",           run: () => Wallpapers.next() },
        { name: "dark",      sub: "Dark colour scheme",           sym: "dark_mode",           run: () => Wallpapers.setMode("dark") },
        { name: "light",     sub: "Light colour scheme",          sym: "light_mode",          run: () => Wallpapers.setMode("light") },
        { name: "clipboard", sub: "Clipboard history",            sym: "content_paste",       run: page("clipboard") },
        { name: "emoji",     sub: "Emoji and symbols",            sym: "mood",                run: page("emoji") },
        { name: "calendar",  sub: "Month view",                   sym: "calendar_month",      run: page("calendar") },
        { name: "timer",     sub: "Timer, e.g. >timer 25m",       sym: "timer",               run: a => { if (Countdown.parse(a) > 0) Countdown.start(a); else Ui.openRequested("timer") } },
        { name: "control",   sub: "Control center",               sym: "tune",                run: page("center") },
        { name: "monitor",   sub: "System monitor",               sym: "monitoring",          run: page("sysmon") },
        { name: "tray",      sub: "System tray",                  sym: "widgets",             run: page("tray") },
        { name: "power",     sub: "Power menu",                   sym: "power_settings_new",  run: page("power") },
        { name: "lock",      sub: "Lock the screen",              sym: "lock",                run: () => Power.run("lock") },
        { name: "sleep",     sub: "Suspend",                      sym: "bedtime",             run: () => Power.run("suspend") }
    ]

    function find(text) {
        const parts = text.trim().split(/\s+/)
        const q = (parts.shift() || "").toLowerCase()
        const arg = parts.join(" ")
        const starts = list.filter(c => c.name.startsWith(q))
        const rest = list.filter(c => !c.name.startsWith(q) && (c.name + " " + c.sub).toLowerCase().includes(q))
        return starts.concat(rest).map(c => ({ kind: "cmd", name: ">" + c.name, sub: c.sub, sym: c.sym, run: c.run, arg: arg }))
    }

    // small parser instead of eval(): + - * / % ^ ( ) pi e sqrt abs sin cos tan log ln
    function evaluate(src) {
        const t = src.toLowerCase().match(/\d*\.?\d+|[a-z]+|\S/g) || []
        let i = 0
        const fns = { sqrt: Math.sqrt, abs: Math.abs, sin: Math.sin, cos: Math.cos, tan: Math.tan, log: Math.log10, ln: Math.log }
        const eat = x => { if (t[i] === x) { i++; return true } return false }
        function expr() {
            let v = term()
            while (true) {
                if (eat("+")) v += term()
                else if (eat("-")) v -= term()
                else return v
            }
        }
        function term() {
            let v = unary()
            while (true) {
                if (eat("*")) v *= unary()
                else if (eat("/")) v /= unary()
                else if (eat("%")) v %= unary()
                else return v
            }
        }
        function unary() {
            if (eat("-")) return -unary()
            if (eat("+")) return unary()
            const v = atom()
            return eat("^") ? Math.pow(v, unary()) : v
        }
        function atom() {
            const x = t[i++]
            if (x === "(") { const v = expr(); if (!eat(")")) throw 0; return v }
            if (x === "pi") return Math.PI
            if (x === "e") return Math.E
            if (fns.hasOwnProperty(x)) return fns[x](atom())
            if (x !== undefined && /^\d*\.?\d+$/.test(x)) return parseFloat(x)
            throw 0
        }
        try {
            const v = expr()
            return i === t.length && isFinite(v) ? String(parseFloat(v.toPrecision(12))) : ""
        } catch (e) { return "" }
    }

    function calc(text) {
        const r = evaluate(text)
        return r === "" ? [] : [{ kind: "calc", name: r, sub: "Enter to copy", sym: "calculate" }]
    }
}
