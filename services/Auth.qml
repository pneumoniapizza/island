pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Polkit

// Polkit authentication agent. Only one agent can be registered per session.
// The UI is modules/island/views/PolkitView.qml.
Singleton {
    id: root

    readonly property bool active: agent.isActive && agent.flow !== null
    readonly property var flow: agent.flow
    property string typed: ""     // mirrored between screens
    property bool busy: false     // submitted, waiting for PAM

    function submit() {
        if (!active || busy || !flow.isResponseRequired) return
        busy = true
        flow.submit(typed)
        typed = ""
    }
    function cancel() {
        typed = ""
        busy = false
        if (active) flow.cancelAuthenticationRequest()
    }
    function nextIdentity() {
        if (!active || flow.identities.length < 2) return
        const list = flow.identities
        let i = 0
        for (let n = 0; n < list.length; n++) if (list[n] === flow.selectedIdentity) i = n
        typed = ""
        busy = false
        flow.selectedIdentity = list[(i + 1) % list.length]
    }

    onFlowChanged: { typed = ""; busy = false }

    Connections {
        target: root.flow
        ignoreUnknownSignals: true
        function onIsResponseRequiredChanged() { if (root.flow && root.flow.isResponseRequired) root.busy = false }
        function onAuthenticationFailed() { root.busy = false; root.typed = "" }
    }

    PolkitAgent { id: agent }
}
