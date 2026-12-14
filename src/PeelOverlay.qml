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
    property real lastPointerX: width / 2
    property real swayAngle: 0.0

    readonly property real padX: backend.placingFromExisting
        ? backend.placingOriginX
        : Math.round((width - backend.noteWidth) / 2)
    readonly property real padY: backend.placingFromExisting
        ? backend.placingOriginY
        : Math.round(Math.max(56, height * 0.18))

    // Phase 1 (0.00 -> 0.56): realistic diagonal peel from bottom-right up to
    // the top adhesive strip while anchored at (padX, padY).
    // Phase 2 (0.56 -> 1.00): adhesive releases, sheet unfurls, lifts with a
    // soft shadow, and glides smoothly to the pointer.
    readonly property real peelPhase: Math.min(1.0, peelProgress / 0.56)
    readonly property real easedPeel: peelPhase < 0.5
        ? 2.0 * peelPhase * peelPhase
        : 1.0 - Math.pow(-2.0 * peelPhase + 2.0, 2) / 2.0
    readonly property real glidePhase: Math.max(0.0, (peelProgress - 0.56) / 0.44)
    readonly property real easedGlide: 1.0 - Math.pow(1.0 - glidePhase, 3)

    readonly property real targetNoteX: clampX(pointerX - backend.noteWidth / 2)
    readonly property real targetNoteY: clampY(pointerY - backend.noteHeight / 2)

    readonly property real activeNoteX: peeling
        ? padX + (targetNoteX - padX) * easedGlide
        : targetNoteX
    readonly property real activeNoteY: peeling
        ? padY + (targetNoteY - padY) * easedGlide - Math.sin(glidePhase * Math.PI) * 28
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
            pointerX = width / 2
            pointerY = height / 2
            lastPointerX = pointerX
            swayAngle = 0.0
            peelProgress = 0.0
            peeling = true
            peelAnim.restart()
        } else {
            peelAnim.stop()
            swayDecay.stop()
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
            duration: 640
            easing.type: Easing.Linear
        }
        ScriptAction {
            script: overlayWin.peeling = false
        }
    }

    Timer {
        id: swayDecay
        interval: 30
        repeat: true
        onTriggered: {
            overlayWin.swayAngle *= 0.82
            if (Math.abs(overlayWin.swayAngle) < 0.08) {
                overlayWin.swayAngle = 0.0
                stop()
            }
        }
    }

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

        // Subtle dim wash so placement mode is unmistakable.
        Rectangle {
            anchors.fill: parent
            color: "#14000000"
        }

        MouseArea {
            id: placementArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor

            onPositionChanged: function(mouse) {
                const dx = mouse.x - overlayWin.lastPointerX
                overlayWin.lastPointerX = mouse.x
                overlayWin.pointerX = mouse.x
                overlayWin.pointerY = mouse.y
                if (!overlayWin.peeling) {
                    const targetSway = Math.max(-6.5, Math.min(6.5, -dx * 0.22))
                    overlayWin.swayAngle = overlayWin.swayAngle * 0.55 + targetSway * 0.45
                    swayDecay.restart()
                }
            }

            onEntered: {
                if (containsMouse) {
                    overlayWin.pointerX = mouseX
                    overlayWin.pointerY = mouseY
                    overlayWin.lastPointerX = mouseX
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

        // Default pad stack shown only when peeling the very first note on an
        // empty desktop (when peeling an existing note, the real fresh note is
        // already revealed underneath on the desktop).
        Item {
            id: stickyPad
            x: overlayWin.padX
            y: overlayWin.padY
            width: backend.noteWidth
            height: backend.noteHeight
            visible: overlayWin.peeling && !backend.placingFromExisting
            opacity: Math.max(0.0, 1.0 - overlayWin.easedGlide * 1.4)

            Rectangle {
                x: 6; y: 8
                width: parent.width; height: parent.height
                color: backend.foldColorFor(backend.placingColor)
                border.color: "#22000000"; border.width: 1
            }
            Rectangle {
                x: 3; y: 4
                width: parent.width; height: parent.height
                color: backend.headerColorFor(backend.placingColor)
                border.color: "#22000000"; border.width: 1
            }
            Rectangle {
                anchors.fill: parent
                color: backend.placingColor
                border.color: "#1f000000"; border.width: 1

                Rectangle {
                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                    height: 32
                    color: backend.headerColorFor(backend.placingColor)
                }
            }
        }

        // Dashed landing outline once the peeled note is in hand.
        Canvas {
            visible: !overlayWin.peeling
            x: overlayWin.targetNoteX
            y: overlayWin.targetNoteY
            width: backend.noteWidth
            height: backend.noteHeight

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = "rgba(255, 255, 255, 0.50)"
                ctx.lineWidth = 1.5
                ctx.setLineDash([6, 5])
                ctx.strokeRect(1, 1, width - 2, height - 2)
            }
        }

        // The peeling & carried sticky note (carries the original note's text).
        Item {
            id: peeledSheet
            x: overlayWin.activeNoteX
            y: overlayWin.activeNoteY
            width: backend.noteWidth
            height: backend.noteHeight

            Behavior on x {
                enabled: !overlayWin.peeling
                NumberAnimation { duration: 40; easing.type: Easing.OutQuad }
            }
            Behavior on y {
                enabled: !overlayWin.peeling
                NumberAnimation { duration: 40; easing.type: Easing.OutQuad }
            }

            // Natural lift and paper sway while carrying.
            rotation: overlayWin.peeling
                ? -4.5 * Math.sin(overlayWin.glidePhase * Math.PI) - 1.2 * overlayWin.easedGlide
                : -1.2 + overlayWin.swayAngle
            Behavior on rotation {
                enabled: !overlayWin.peeling
                NumberAnimation { duration: 70; easing.type: Easing.OutQuad }
            }

            scale: overlayWin.peeling
                ? 1.0 + 0.055 * overlayWin.easedGlide
                : 1.045

            // Generously padded Canvas so the geometrically reflected curled-back
            // paper flap never clips as it peels diagonally across the sheet.
            Canvas {
                id: realisticPeelCanvas
                readonly property int pad: 150
                x: -pad
                y: -pad
                width: backend.noteWidth + pad * 2
                height: backend.noteHeight + pad * 2

                property color bodyCol: backend.placingColor
                property color headerCol: backend.headerColorFor(backend.placingColor)
                property color foldCol: backend.foldColorFor(backend.placingColor)
                property string noteText: backend.peelingNoteText
                property real peelP: overlayWin.easedPeel
                property real glideP: overlayWin.easedGlide
                property bool isPeeling: overlayWin.peeling

                onBodyColChanged: requestPaint()
                onHeaderColChanged: requestPaint()
                onFoldColChanged: requestPaint()
                onNoteTextChanged: requestPaint()
                onPeelPChanged: requestPaint()
                onGlidePChanged: requestPaint()
                onIsPeelingChanged: requestPaint()

                function drawWrappedText(ctx, text, x, y, maxWidth, lineHeight, maxHeight) {
                    if (!text || text.length === 0)
                        return
                    ctx.fillStyle = "#1c1c1e"
                    ctx.font = "14px 'Sans Serif'"
                    ctx.textBaseline = "top"

                    const paragraphs = text.split("\n")
                    let cy = y
                    for (let p = 0; p < paragraphs.length; ++p) {
                        const words = paragraphs[p].split(" ")
                        let line = ""
                        for (let i = 0; i < words.length; ++i) {
                            const test = line.length > 0 ? (line + " " + words[i]) : words[i]
                            if (ctx.measureText(test).width > maxWidth && line.length > 0) {
                                if (cy + lineHeight > y + maxHeight)
                                    return
                                ctx.fillText(line, x, cy)
                                line = words[i]
                                cy += lineHeight
                            } else {
                                line = test
                            }
                        }
                        if (cy + lineHeight > y + maxHeight)
                            return
                        ctx.fillText(line, x, cy)
                        cy += lineHeight
                    }
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.save()
                    ctx.translate(pad, pad)

                    const w = backend.noteWidth
                    const h = backend.noteHeight
                    const headerH = 32

                    // Compute diagonal fold line x + y = C.
                    // At rest C = w + h - 22 (subtle dog-ear).
                    // During peel phase, C sweeps from w + h - 18 down to 115
                    // (curling diagonally up toward the top-left adhesive strip),
                    // then during glide phase unfurls smoothly back to w + h - 22.
                    const maxC = w + h - 20
                    const minC = 115
                    let C = maxC
                    if (isPeeling) {
                        if (glideP <= 0.001) {
                            C = maxC - (maxC - minC) * peelP
                        } else {
                            C = minC + (maxC - minC) * glideP
                        }
                    }

                    // 1. Floating drop shadow under the note (deepens once lifted).
                    const liftAmount = isPeeling ? glideP : 1.0
                    if (liftAmount > 0.02) {
                        ctx.save()
                        ctx.fillStyle = "rgba(0, 0, 0, " + (0.26 * liftAmount).toFixed(3) + ")"
                        const ox = 8 * liftAmount
                        const oy = 14 * liftAmount
                        ctx.beginPath()
                        ctx.moveTo(ox, oy)
                        ctx.lineTo(w + ox, oy)
                        ctx.lineTo(w + ox, h - 20 + oy)
                        ctx.lineTo(w - 20 + ox, h + oy)
                        ctx.lineTo(ox, h + oy)
                        ctx.closePath()
                        ctx.fill()
                        ctx.restore()
                    }

                    // 2. Build the unpeeled front polygon (x + y <= C) and
                    //    the peeled corner points (x + y > C).
                    // Intersections of x + y = C with the rectangle [0..w, 0..h]:
                    let pTopRight, pBottomLeft
                    let peeledCorners = []

                    if (C >= w) {
                        // Fold line crosses right edge (x = w) and bottom edge (y = h).
                        pTopRight = { x: w, y: C - w }
                        pBottomLeft = { x: C - h, y: h }
                        peeledCorners = [ { x: w, y: h } ]
                    } else {
                        // Fold line crosses top edge (y = 0) and left edge (x = 0).
                        pTopRight = { x: C, y: 0 }
                        pBottomLeft = { x: 0, y: C }
                        peeledCorners = [
                            { x: w, y: 0 },
                            { x: w, y: h },
                            { x: 0, y: h }
                        ]
                    }

                    // 3. Cast shadow on the revealed blank sheet underneath along
                    //    the peel crease during the peel-off phase.
                    if (isPeeling && glideP < 0.95) {
                        const shadowAlpha = (1.0 - glideP) * Math.min(1.0, peelP * 2.0) * 0.24
                        if (shadowAlpha > 0.005) {
                            ctx.save()
                            ctx.beginPath()
                            ctx.rect(0, 0, w, h)
                            ctx.clip()

                            const midX = (pTopRight.x + pBottomLeft.x) * 0.5
                            const midY = (pTopRight.y + pBottomLeft.y) * 0.5
                            const shadowSpan = 28 + peelP * 24
                            const grad = ctx.createLinearGradient(
                                midX, midY,
                                midX + shadowSpan * 0.707, midY + shadowSpan * 0.707
                            )
                            grad.addColorStop(0.0, "rgba(0, 0, 0, " + shadowAlpha.toFixed(3) + ")")
                            grad.addColorStop(1.0, "rgba(0, 0, 0, 0.0)")

                            ctx.beginPath()
                            ctx.moveTo(pTopRight.x, pTopRight.y)
                            for (let i = 0; i < peeledCorners.length; ++i)
                                ctx.lineTo(peeledCorners[i].x, peeledCorners[i].y)
                            ctx.lineTo(pBottomLeft.x, pBottomLeft.y)
                            ctx.closePath()
                            ctx.fillStyle = grad
                            ctx.fill()
                            ctx.restore()
                        }
                    }

                    // 4. Draw the unpeeled front side of the sticky note (clipped to x + y <= C),
                    //    including its adhesive header strip and actual written text!
                    ctx.save()
                    ctx.beginPath()
                    ctx.moveTo(0, 0)
                    if (C >= w) {
                        ctx.lineTo(w, 0)
                        ctx.lineTo(pTopRight.x, pTopRight.y)
                        ctx.lineTo(pBottomLeft.x, pBottomLeft.y)
                        ctx.lineTo(0, h)
                    } else {
                        ctx.lineTo(pTopRight.x, pTopRight.y)
                        ctx.lineTo(pBottomLeft.x, pBottomLeft.y)
                    }
                    ctx.closePath()
                    ctx.clip()

                    // Paper body
                    ctx.fillStyle = bodyCol
                    ctx.fillRect(0, 0, w, h)

                    // Adhesive top strip
                    ctx.fillStyle = headerCol
                    ctx.fillRect(0, 0, w, headerH)

                    // Hairline under header
                    ctx.fillStyle = "rgba(0, 0, 0, 0.06)"
                    ctx.fillRect(0, headerH, w, 1)

                    // Actual written text (or faint guide lines if blank)
                    if (noteText && noteText.length > 0) {
                        drawWrappedText(ctx, noteText, 12, headerH + 8, w - 24, 19, h - headerH - 20)
                    } else {
                        ctx.fillStyle = "rgba(28, 28, 30, 0.14)"
                        ctx.fillRect(16, 48, (w - 40) * 0.76, 4)
                        ctx.fillRect(16, 62, (w - 40) * 0.54, 4)
                    }

                    // Subtle paper border
                    ctx.strokeStyle = "rgba(0, 0, 0, 0.10)"
                    ctx.lineWidth = 1
                    ctx.strokeRect(0.5, 0.5, w - 1, h - 1)
                    ctx.restore()

                    // 5. Geometrically reflect the peeled corners across x + y = C
                    //    to render the curled-back paper underside with realistic
                    //    paper-bend shading and drop shadow!
                    const reflected = []
                    for (let i = 0; i < peeledCorners.length; ++i) {
                        reflected.push({
                            x: C - peeledCorners[i].y,
                            y: C - peeledCorners[i].x
                        })
                    }

                    // Soft drop shadow cast by the curled-back flap onto the front sheet.
                    ctx.save()
                    ctx.beginPath()
                    ctx.moveTo(pTopRight.x - 4, pTopRight.y - 4)
                    for (let i = 0; i < reflected.length; ++i)
                        ctx.lineTo(reflected[i].x - 5, reflected[i].y - 5)
                    ctx.lineTo(pBottomLeft.x - 4, pBottomLeft.y - 4)
                    ctx.closePath()
                    ctx.fillStyle = "rgba(0, 0, 0, " + (0.14 + 0.08 * (1.0 - glideP)).toFixed(3) + ")"
                    ctx.fill()
                    ctx.restore()

                    // Curled-back paper underside polygon with curved highlight gradient.
                    ctx.save()
                    ctx.beginPath()
                    ctx.moveTo(pTopRight.x, pTopRight.y)
                    for (let i = 0; i < reflected.length; ++i)
                        ctx.lineTo(reflected[i].x, reflected[i].y)
                    ctx.lineTo(pBottomLeft.x, pBottomLeft.y)
                    ctx.closePath()

                    const midX = (pTopRight.x + pBottomLeft.x) * 0.5
                    const midY = (pTopRight.y + pBottomLeft.y) * 0.5
                    const tip = reflected[Math.floor(reflected.length / 2)]
                    const curlGrad = ctx.createLinearGradient(midX, midY, tip.x, tip.y)
                    curlGrad.addColorStop(0.0, foldCol)
                    curlGrad.addColorStop(0.24, "#ffffff")
                    curlGrad.addColorStop(0.55, bodyCol)
                    curlGrad.addColorStop(1.0, foldCol)

                    ctx.fillStyle = curlGrad
                    ctx.fill()

                    // Subtle matte paper tint over the white specular highlight so it
                    // stays warm and papery rather than plastic.
                    ctx.fillStyle = bodyCol
                    ctx.globalAlpha = 0.55
                    ctx.fill()
                    ctx.globalAlpha = 1.0

                    // Crisp crease edge along the paper roll.
                    ctx.strokeStyle = "rgba(0, 0, 0, 0.14)"
                    ctx.lineWidth = 1
                    ctx.stroke()
                    ctx.restore()

                    ctx.restore()
                }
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
