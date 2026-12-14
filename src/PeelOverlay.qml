import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

Window {
    id: overlayWin
    visible: false
    color: "transparent"
    title: "Stickies"

    property bool peeling: false
    property real peelProgress: 0.0
    property real pointerX: width / 2
    property real pointerY: height / 2
    property bool pointerKnown: false

    readonly property real padX: backend.placingFromExisting
        ? backend.placingOriginX
        : Math.round((width - backend.noteWidth) / 2)
    readonly property real padY: backend.placingFromExisting
        ? backend.placingOriginY
        : Math.round(Math.max(56, height * 0.18))

    // Two-phase peel: first curl & lift right off the origin note (0..0.42),
    // then glide smoothly toward the pointer (0.42..1.0).
    readonly property real liftPhase: Math.min(1.0, peelProgress / 0.42)
    readonly property real glidePhase: Math.max(0.0, (peelProgress - 0.42) / 0.58)
    readonly property real easedGlide: 1.0 - Math.pow(1.0 - glidePhase, 3)

    readonly property real targetNoteX: clampX(pointerX - backend.noteWidth / 2)
    readonly property real targetNoteY: clampY(pointerY - backend.noteHeight / 2)

    readonly property real activeNoteX: peeling
        ? padX - 8 * Math.sin(liftPhase * Math.PI * 0.5) * (1.0 - easedGlide)
          + (targetNoteX - padX) * easedGlide
        : targetNoteX
    readonly property real activeNoteY: peeling
        ? padY - 18 * Math.sin(liftPhase * Math.PI * 0.5) * (1.0 - easedGlide)
          + (targetNoteY - padY) * easedGlide
          - Math.sin(glidePhase * Math.PI) * 26
        : targetNoteY

    function clampX(val) {
        return Math.max(0, Math.min(Math.max(0, width - backend.noteWidth), val))
    }

    function clampY(val) {
        return Math.max(0, Math.min(Math.max(0, height - backend.noteHeight), val))
    }

    function cycleColor(delta) {
        const pal = backend.palette
        if (!pal || pal.length === 0)
            return
        let idx = 0
        for (let i = 0; i < pal.length; ++i) {
            if (pal[i].body.toLowerCase() === backend.placingColor.toLowerCase()) {
                idx = i
                break
            }
        }
        const next = (idx + delta + pal.length) % pal.length
        backend.placingColor = pal[next].body
    }

    function selectColorIndex(index) {
        const pal = backend.palette
        if (pal && index >= 0 && index < pal.length)
            backend.placingColor = pal[index].body
    }

    onVisibleChanged: {
        if (visible) {
            pointerKnown = false
            pointerX = width / 2
            pointerY = height / 2
            peelProgress = 0.0
            peeling = true
            peelAnim.restart()
        } else {
            peelAnim.stop()
            peeling = false
        }
    }

    SequentialAnimation {
        id: peelAnim
        NumberAnimation {
            target: overlayWin
            property: "peelProgress"
            from: 0.0
            to: 1.0
            duration: 520
            easing.type: Easing.Linear
        }
        ScriptAction {
            script: overlayWin.peeling = false
        }
    }

    // Full-screen placement canvas.
    Item {
        id: overlayRoot
        anchors.fill: parent
        focus: true
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Keys.onEscapePressed: backend.cancelPlacing()
        Keys.onPressed: function(event) {
            if (event.key >= Qt.Key_1 && event.key <= Qt.Key_6) {
                overlayWin.selectColorIndex(event.key - Qt.Key_1)
                event.accepted = true
            }
        }

        // Subtle dim wash so the user immediately sees placement mode is active.
        Rectangle {
            anchors.fill: parent
            color: "#18000000"
        }

        MouseArea {
            id: placementArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor

            onPositionChanged: function(mouse) {
                overlayWin.pointerKnown = true
                overlayWin.pointerX = mouse.x
                overlayWin.pointerY = mouse.y
            }

            onEntered: {
                if (containsMouse) {
                    overlayWin.pointerKnown = true
                    overlayWin.pointerX = mouseX
                    overlayWin.pointerY = mouseY
                }
            }

            onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    backend.cancelPlacing()
                    return
                }
                const dropX = overlayWin.clampX(mouse.x - backend.noteWidth / 2)
                const dropY = overlayWin.clampY(mouse.y - backend.noteHeight / 2)
                backend.placeNote(dropX, dropY, backend.placingColor)
            }

            onWheel: function(wheel) {
                if (wheel.angleDelta.y > 0)
                    overlayWin.cycleColor(-1)
                else if (wheel.angleDelta.y < 0)
                    overlayWin.cycleColor(1)
            }
        }

        // The sticky note pad (stack of remaining sheets) that fades out as the
        // first/top sheet is peeled off.
        Item {
            id: stickyPad
            x: overlayWin.padX
            y: overlayWin.padY
            width: backend.noteWidth
            height: backend.noteHeight
            visible: overlayWin.peeling && !backend.placingFromExisting
            opacity: Math.max(0.0, 1.0 - Math.max(0.0, (overlayWin.peelProgress - 0.35) / 0.65))
            scale: 1.0 - overlayWin.peelProgress * 0.04

            // Bottom sheet of the pad.
            Rectangle {
                x: 6
                y: 8
                width: parent.width
                height: parent.height
                color: backend.foldColorFor(backend.placingColor)
                border.color: "#22000000"
                border.width: 1
            }

            // Second sheet of the pad.
            Rectangle {
                x: 3
                y: 4
                width: parent.width
                height: parent.height
                color: backend.headerColorFor(backend.placingColor)
                border.color: "#22000000"
                border.width: 1
            }

            // Revealed next sheet waiting underneath the peeled first sheet.
            Rectangle {
                anchors.fill: parent
                color: backend.placingColor
                border.color: "#1f000000"
                border.width: 1

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 32
                    color: backend.headerColorFor(backend.placingColor)
                }
            }
        }

        // Dashed landing preview rectangle once the note is peeled and ready to stick.
        Canvas {
            visible: !overlayWin.peeling
            x: overlayWin.targetNoteX
            y: overlayWin.targetNoteY
            width: backend.noteWidth
            height: backend.noteHeight

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = "rgba(255, 255, 255, 0.55)"
                ctx.lineWidth = 1.5
                ctx.setLineDash([6, 5])
                ctx.strokeRect(1, 1, width - 2, height - 2)
            }
        }

        // The peeled top sticky note floating in hand as it moves to its spot.
        Item {
            id: peeledSheet
            x: overlayWin.activeNoteX
            y: overlayWin.activeNoteY
            width: backend.noteWidth
            height: backend.noteHeight

            Behavior on x {
                enabled: !overlayWin.peeling
                NumberAnimation { duration: 45; easing.type: Easing.OutQuad }
            }
            Behavior on y {
                enabled: !overlayWin.peeling
                NumberAnimation { duration: 45; easing.type: Easing.OutQuad }
            }

            // Dynamic peel curl tilt and lift scale.
            rotation: overlayWin.peeling
                ? -7.5 * Math.sin(overlayWin.liftPhase * Math.PI * 0.5) * (1.0 - overlayWin.easedGlide * 0.75) - 1.5 * overlayWin.easedGlide
                : -1.5
            scale: overlayWin.peeling
                ? 1.0 + 0.065 * Math.sin(overlayWin.liftPhase * Math.PI * 0.5)
                : 1.04

            // Lifted shadow beneath the peeled sheet.
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 14
                anchors.leftMargin: 8
                anchors.rightMargin: -8
                anchors.bottomMargin: -14
                color: "#44000000"
                radius: 2
            }

            // Dynamic curled-corner sheet rendering.
            Canvas {
                id: peeledCanvas
                anchors.fill: parent
                property color bodyCol: backend.placingColor
                property color headerCol: backend.headerColorFor(backend.placingColor)
                property color foldCol: backend.foldColorFor(backend.placingColor)
                property real curlSize: overlayWin.peeling
                    ? 20 + Math.sin(overlayWin.liftPhase * Math.PI * 0.5) * 56 * (1.0 - overlayWin.easedGlide * 0.85)
                    : 22

                onBodyColChanged: requestPaint()
                onHeaderColChanged: requestPaint()
                onFoldColChanged: requestPaint()
                onCurlSizeChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const w = width
                    const h = height
                    const fold = curlSize

                    // Sheet body with animated curled bottom-right corner.
                    ctx.beginPath()
                    ctx.moveTo(0, 0)
                    ctx.lineTo(w, 0)
                    ctx.lineTo(w, h - fold)
                    ctx.lineTo(w - fold, h)
                    ctx.lineTo(0, h)
                    ctx.closePath()
                    ctx.fillStyle = bodyCol
                    ctx.fill()

                    // Adhesive top strip.
                    ctx.fillStyle = headerCol
                    ctx.fillRect(0, 0, w, 32)

                    // Animated peel curl flap.
                    ctx.beginPath()
                    ctx.moveTo(w - fold, h - fold)
                    ctx.lineTo(w, h - fold)
                    ctx.lineTo(w - fold, h)
                    ctx.closePath()
                    ctx.fillStyle = foldCol
                    ctx.fill()

                    ctx.beginPath()
                    ctx.moveTo(w - fold, h - fold)
                    ctx.lineTo(w - fold, h)
                    ctx.strokeStyle = "rgba(0, 0, 0, 0.16)"
                    ctx.lineWidth = 1
                    ctx.stroke()
                }
            }

            // Subtle placeholder lines on the fresh note.
            Column {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 48
                anchors.leftMargin: 16
                anchors.rightMargin: 24
                spacing: 10
                opacity: 0.22

                Rectangle { width: parent.width * 0.78; height: 4; radius: 2; color: "#1c1c1e" }
                Rectangle { width: parent.width * 0.56; height: 4; radius: 2; color: "#1c1c1e" }
            }
        }

        // Bottom Omarchy-styled HUD pill for color selection and instructions.
        Rectangle {
            id: hudPill
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 28
            height: 44
            width: hudRow.implicitWidth + 32
            radius: Math.max(theme.radius, 6)
            color: "#e6121216"
            border.width: 1
            border.color: "#33ffffff"

            // Swallow clicks on the HUD so picking a color doesn't place the note.
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
            }

            Row {
                id: hudRow
                anchors.centerIn: parent
                spacing: 14

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    Repeater {
                        model: backend.palette
                        delegate: Rectangle {
                            required property var modelData
                            width: 18
                            height: 18
                            radius: 9
                            color: modelData.body
                            border.width: modelData.body.toLowerCase() === backend.placingColor.toLowerCase() ? 2.5 : 1
                            border.color: modelData.body.toLowerCase() === backend.placingColor.toLowerCase()
                                          ? theme.accent : "#55ffffff"

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -3
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.placingColor = modelData.body
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 18
                    color: "#33ffffff"
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: overlayWin.peeling
                        ? qsTr("Peeling a new note...")
                        : qsTr("Click anywhere to stick • Esc to cancel")
                    color: "#f2f2f7"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }
    }
}
