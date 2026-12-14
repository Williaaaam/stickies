import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

Window {
    id: boardWin
    visible: false
    color: windowMode ? "#15161a" : "transparent"
    title: "Stickies"

    Material.theme: Material.Dark
    Material.accent: theme.accent
    Material.roundedScale: theme.radius

    Shortcut {
        sequences: [StandardKey.New]
        context: Qt.ApplicationShortcut
        onActivated: backend.startPlacing()
    }

    Shortcut {
        sequences: ["Ctrl+Shift+Z"]
        context: Qt.ApplicationShortcut
        onActivated: backend.undoDelete()
    }

    Item {
        id: boardRoot
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Repeater {
            model: backend.notes
            delegate: StickyNote {
                boardWidth: boardRoot.width
                boardHeight: boardRoot.height
            }
        }
    }

    PeelOverlay {
        id: peelOverlay
        objectName: "peelOverlayWindow"
    }
}
