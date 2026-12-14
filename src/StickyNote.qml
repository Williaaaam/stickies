import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

Item {
    id: noteRoot

    required property string noteId
    required property string noteText
    required property string noteColor
    required property string headerColor
    required property string foldColor
    required property real noteX
    required property real noteY
    required property int noteZ
    required property real noteRotation
    required property real boardWidth
    required property real boardHeight

    property bool dragging: false
    property bool deleting: false
    property bool colorPickerOpen: false
    property bool readyForTextSync: false

    readonly property bool isHovered: hoverHandler.hovered || dragArea.containsMouse || colorPickerOpen
    readonly property bool isFocused: editor.activeFocus
    readonly property bool isBeingPeeled: backend.placing && backend.peelingNoteId === noteId

    width: backend.noteWidth
    height: backend.noteHeight
    x: noteX
    y: noteY
    z: dragging ? 100000 : noteZ

    // Straighten gently while dragging or typing; keep natural tilt at rest.
    rotation: (dragging || isFocused) ? 0 : noteRotation
    Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    scale: deleting ? 0.72 : (dragging ? 1.035 : 1.0)
    opacity: deleting ? 0.0 : 1.0
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.InCubic } }

    // Satisfying stick-down entrance when a note lands on the desktop.
    Component.onCompleted: {
        readyForTextSync = true
        if (backend.focusedNoteId === noteId) {
            stickDownAnim.start()
            focusTimer.start()
        }
    }

    Connections {
        target: backend
        function onFocusedNoteIdChanged() {
            if (backend.focusedNoteId === noteId)
                focusTimer.start()
        }
    }

    Timer {
        id: focusTimer
        interval: 40
        onTriggered: {
            editor.forceActiveFocus()
            editor.cursorPosition = editor.length
        }
    }

    SequentialAnimation {
        id: stickDownAnim
        PropertyAction { target: noteRoot; property: "scale"; value: 1.07 }
        NumberAnimation {
            target: noteRoot
            property: "scale"
            to: 1.0
            duration: 180
            easing.type: Easing.OutBack
            easing.overshoot: 1.15
        }
    }

    SequentialAnimation {
        id: deleteAnim
        ParallelAnimation {
            NumberAnimation { target: noteRoot; property: "opacity"; to: 0.0; duration: 180; easing.type: Easing.InCubic }
            NumberAnimation { target: noteRoot; property: "scale"; to: 0.76; duration: 180; easing.type: Easing.InCubic }
            NumberAnimation { target: noteRoot; property: "y"; to: noteRoot.y - 22; duration: 180; easing.type: Easing.InCubic }
            NumberAnimation { target: noteRoot; property: "rotation"; to: -8; duration: 180; easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: backend.deleteNote(noteRoot.noteId)
        }
    }

    HoverHandler { id: hoverHandler }

    // Soft paper drop shadow that deepens while lifted/dragged.
    Rectangle {
        anchors.fill: paperBody
        anchors.topMargin: noteRoot.dragging ? 12 : 6
        anchors.leftMargin: noteRoot.dragging ? 6 : 3
        anchors.rightMargin: noteRoot.dragging ? -6 : -3
        anchors.bottomMargin: noteRoot.dragging ? -12 : -6
        radius: 2
        color: noteRoot.dragging ? "#44000000" : "#2e000000"
        Behavior on color { ColorAnimation { duration: 140 } }
    }

    Rectangle {
        anchors.fill: paperBody
        anchors.topMargin: noteRoot.dragging ? 5 : 2
        anchors.leftMargin: noteRoot.dragging ? 2 : 1
        anchors.rightMargin: noteRoot.dragging ? -2 : -1
        anchors.bottomMargin: noteRoot.dragging ? -5 : -2
        radius: 2
        color: "#22000000"
    }

    // Main sticky note sheet (fixed 240x240 size).
    Item {
        id: paperBody
        anchors.fill: parent

        // Paper background with clipped bottom-right dog-ear corner.
        Canvas {
            id: paperCanvas
            anchors.fill: parent
            property color fillCol: noteRoot.noteColor
            property color headerCol: noteRoot.headerColor
            property color foldCol: noteRoot.foldColor

            onFillColChanged: requestPaint()
            onHeaderColChanged: requestPaint()
            onFoldColChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const w = width
                const h = height
                const fold = 20
                const headerH = 32

                // Main note body with cut bottom-right corner.
                ctx.beginPath()
                ctx.moveTo(0, 0)
                ctx.lineTo(w, 0)
                ctx.lineTo(w, h - fold)
                ctx.lineTo(w - fold, h)
                ctx.lineTo(0, h)
                ctx.closePath()
                ctx.fillStyle = fillCol
                ctx.fill()

                // Subtle top adhesive strip.
                ctx.fillStyle = headerCol
                ctx.fillRect(0, 0, w, headerH)

                // Hairline separator beneath header strip.
                ctx.fillStyle = "rgba(0, 0, 0, 0.06)"
                ctx.fillRect(0, headerH, w, 1)

                // Folded dog-ear triangle.
                ctx.beginPath()
                ctx.moveTo(w - fold, h - fold)
                ctx.lineTo(w, h - fold)
                ctx.lineTo(w - fold, h)
                ctx.closePath()
                ctx.fillStyle = foldCol
                ctx.fill()

                // Subtle inner shadow along the fold crease.
                ctx.beginPath()
                ctx.moveTo(w - fold, h - fold)
                ctx.lineTo(w - fold, h)
                ctx.strokeStyle = "rgba(0, 0, 0, 0.12)"
                ctx.lineWidth = 1
                ctx.stroke()

                // Very subtle outer border so light notes stand out on light wallpapers.
                ctx.beginPath()
                ctx.moveTo(0.5, 0.5)
                ctx.lineTo(w - 0.5, 0.5)
                ctx.lineTo(w - 0.5, h - fold)
                ctx.lineTo(w - fold, h - 0.5)
                ctx.lineTo(0.5, h - 0.5)
                ctx.closePath()
                ctx.strokeStyle = "rgba(0, 0, 0, 0.10)"
                ctx.lineWidth = 1
                ctx.stroke()
            }
        }

        // Top drag bar and hover controls.
        Item {
            id: headerBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 32

            MouseArea {
                id: dragArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: noteRoot.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                property real grabOffsetX: 0
                property real grabOffsetY: 0

                onPressed: function(mouse) {
                    backend.bringToFront(noteRoot.noteId)
                    noteRoot.dragging = true
                    const p = mapToItem(noteRoot.parent, mouse.x, mouse.y)
                    grabOffsetX = p.x - noteRoot.x
                    grabOffsetY = p.y - noteRoot.y
                }

                onPositionChanged: function(mouse) {
                    if (!noteRoot.dragging)
                        return
                    const p = mapToItem(noteRoot.parent, mouse.x, mouse.y)
                    const maxX = Math.max(0, noteRoot.boardWidth - noteRoot.width)
                    const maxY = Math.max(0, noteRoot.boardHeight - noteRoot.height)
                    const nextX = Math.max(0, Math.min(maxX, p.x - grabOffsetX))
                    const nextY = Math.max(0, Math.min(maxY, p.y - grabOffsetY))
                    noteRoot.x = nextX
                    noteRoot.y = nextY
                    backend.moveNote(noteRoot.noteId, nextX, nextY, false)
                }

                onReleased: {
                    if (!noteRoot.dragging)
                        return
                    noteRoot.dragging = false
                    backend.moveNote(noteRoot.noteId, noteRoot.x, noteRoot.y, true)
                }

                onCanceled: {
                    if (!noteRoot.dragging)
                        return
                    noteRoot.dragging = false
                    backend.moveNote(noteRoot.noteId, noteRoot.x, noteRoot.y, true)
                }
            }

            // Left: Color picker toggle + inline swatches.
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 8
                spacing: 5
                opacity: (noteRoot.isHovered || noteRoot.isFocused) ? 1.0 : 0.0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 140 } }

                // Swatch button when picker is collapsed.
                Rectangle {
                    visible: !noteRoot.colorPickerOpen
                    width: 15
                    height: 15
                    radius: 8
                    color: noteRoot.noteColor
                    border.width: 1.5
                    border.color: "#55000000"

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.bringToFront(noteRoot.noteId)
                            noteRoot.colorPickerOpen = true
                        }
                    }
                }

                // Expanded inline color dots.
                Repeater {
                    model: noteRoot.colorPickerOpen ? backend.palette : []
                    delegate: Rectangle {
                        required property var modelData
                        width: 15
                        height: 15
                        radius: 8
                        color: modelData.body
                        border.width: modelData.body.toLowerCase() === noteRoot.noteColor.toLowerCase() ? 2 : 1
                        border.color: modelData.body.toLowerCase() === noteRoot.noteColor.toLowerCase()
                                      ? "#cc000000" : "#44000000"

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -2
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                backend.setColor(noteRoot.noteId, modelData.body)
                                noteRoot.colorPickerOpen = false
                            }
                        }
                    }
                }
            }

            // Right: Peel new note (+) and Delete (×) buttons.
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 6
                spacing: 2
                opacity: (noteRoot.isHovered || noteRoot.isFocused) ? 1.0 : 0.0
                visible: opacity > 0.01 && !noteRoot.colorPickerOpen
                Behavior on opacity { NumberAnimation { duration: 140 } }

                Rectangle {
                    width: 22
                    height: 22
                    radius: 4
                    color: addArea.containsMouse ? "#1a000000" : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        color: "#cc1c1c1e"
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: addArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.startPlacing(noteRoot.noteColor, noteRoot.noteId)
                    }
                }

                Rectangle {
                    width: 22
                    height: 22
                    radius: 4
                    color: delArea.containsMouse ? "#24000000" : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: "#cc1c1c1e"
                        font.pixelSize: 17
                        font.weight: Font.Medium
                    }

                    MouseArea {
                        id: delArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!noteRoot.deleting) {
                                noteRoot.deleting = true
                                deleteAnim.start()
                            }
                        }
                    }
                }
            }
        }

        // Scrollable multi-line note editor.
        Flickable {
            id: flick
            anchors.top: headerBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.topMargin: 8
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 16
            clip: true
            contentWidth: width
            contentHeight: Math.max(height, editor.paintedHeight + 8)
            boundsBehavior: Flickable.StopAtBounds
            opacity: noteRoot.isBeingPeeled ? 0.0 : 1.0

            TextEdit {
                id: editor
                width: flick.width
                height: Math.max(flick.height, paintedHeight + 8)
                text: noteRoot.noteText
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                color: "#1c1c1e"
                selectionColor: "#40000000"
                selectedTextColor: "#1c1c1e"
                font.pixelSize: 14
                font.family: "Sans Serif"

                onActiveFocusChanged: {
                    if (activeFocus) {
                        backend.bringToFront(noteRoot.noteId)
                        noteRoot.colorPickerOpen = false
                    }
                }

                onTextChanged: {
                    if (noteRoot.readyForTextSync)
                        backend.updateText(noteRoot.noteId, text)
                }

                onCursorRectangleChanged: {
                    if (cursorRectangle.y < flick.contentY)
                        flick.contentY = cursorRectangle.y
                    else if (cursorRectangle.y + cursorRectangle.height > flick.contentY + flick.height)
                        flick.contentY = cursorRectangle.y + cursorRectangle.height - flick.height
                }

                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: qsTr("Write a note...")
                    color: "#5c1c1c1e"
                    font.pixelSize: 14
                    font.italic: true
                    visible: editor.text.length === 0 && !editor.activeFocus
                }
            }
        }
    }
}
