import QtQuick
import qs.config
import qs.services
import qs.components

// Password prompt for polkit.  Enter submits, Esc cancels, Tab switches user.
View {
    id: view
    required property var island

    readonly property var flow: Auth.flow
    readonly property bool failed: Auth.active && flow.failed && !Auth.busy

    pad: 24
    active: island.mode === "polkit"
    dims: island.sizes.polkit

    function shown() {
        input.text = Auth.typed
        Qt.callLater(() => input.forceActiveFocus())
        focusRetry.restart()
    }
    Timer { id: focusRetry; interval: 130; onTriggered: if (view.active) input.forceActiveFocus() }

    Connections {
        target: Auth
        function onTypedChanged() { if (input.text !== Auth.typed) input.text = Auth.typed }
        function onBusyChanged() { if (!Auth.busy && view.active) focusRetry.restart() }
    }

    Column {
        y: 16
        width: parent.width
        spacing: 10

        Row {
            width: parent.width
            spacing: 14
            Icon { name: "admin_panel_settings"; size: 34; color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
            Column {
                width: parent.width - 48
                spacing: 3
                Txt {
                    width: parent.width
                    text: Auth.active ? view.flow.message : ""
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Txt {
                    width: parent.width
                    text: Auth.active ? view.flow.actionId : ""
                    elide: Text.ElideMiddle
                    font.pixelSize: 11
                    color: Theme.fgDim
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 44
            radius: 22
            color: Theme.card
            border.width: 2
            border.color: view.failed ? Theme.error : Theme.primary

            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                focus: view.active
                readOnly: Auth.busy
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 15
                echoMode: Auth.active && view.flow.responseVisible ? TextInput.Normal : TextInput.Password
                onTextChanged: if (view.active) Auth.typed = text
                onAccepted: Auth.submit()
                Keys.onEscapePressed: Auth.cancel()
                Keys.onTabPressed: Auth.nextIdentity()
            }
            Txt {
                anchors.fill: input
                verticalAlignment: Text.AlignVCenter
                visible: input.text === ""
                color: view.failed ? Theme.error : Theme.fgDim
                font.pixelSize: 14
                text: !Auth.active ? "" : Auth.busy ? "Checking…" : view.failed ? "Wrong password, try again"
                      : (view.flow.inputPrompt.replace(/:\s*$/, "") || "Password")
            }
        }

        Item {
            width: parent.width
            height: 18
            Txt {
                width: parent.width - 70
                elide: Text.ElideRight
                font.pixelSize: 12
                color: Auth.active && view.flow.supplementaryIsError ? Theme.error : Theme.fgDim
                text: {
                    if (!Auth.active) return ""
                    if (view.flow.supplementaryMessage !== "") return view.flow.supplementaryMessage
                    const id = view.flow.selectedIdentity
                    const who = id ? (id.displayName || id.string) : ""
                    return who + (view.flow.identities.length > 1 ? "  ·  Tab to switch" : "")
                }
            }
            Txt {
                anchors.right: parent.right
                text: "Cancel"
                font.pixelSize: 12
                color: Theme.primary
                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: Auth.cancel() }
            }
        }
    }
}
