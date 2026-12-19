import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

// Habit Tracker tile. Its layout follows its size, like a phone widget:
//   small square  → one habit's streak (or a checklist of all habits)
//   medium wide   → one habit's grid (or a row of recent days per habit)
//   large         → full grids for every habit
PlasmoidItem {
    id: root

    readonly property string habitCmd: '"$HOME/.local/bin/habit"'
    readonly property string selected: Plasmoid.configuration.habit
    readonly property string tileStyle: Plasmoid.configuration.tileStyle
    readonly property string paletteName: Plasmoid.configuration.palette

    property var habits: []
    property string errorText: ""
    property string hoverText: ""
    property int seq: 0

    readonly property var shown: selected
        ? habits.filter(h => h.name.toLowerCase() === selected.toLowerCase())
        : habits
    readonly property bool single: selected !== "" && shown.length === 1

    // ---------- look ----------
    readonly property bool darkTheme:
        Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    // Muted, earthy ramps. Every level - even a single check-in - is at least 3:1 against an
    // empty day, and the ramp always runs from quiet to strong (darker on light, brighter on dark).
    readonly property var palettes: ({
        green:  { dark: ["#4b8a53", "#5ea868", "#90c397", "#c8e2cc"], light: ["#538e5b", "#437249", "#345939", "#253e28"] },
        blue:   { dark: ["#407fc8", "#6a9cd4", "#99bbe1", "#cbdcf0"], light: ["#5983b4", "#436a95", "#345273", "#253a52"] },
        purple: { dark: ["#9768c6", "#ae89d2", "#c7ade0", "#e3d6ef"], light: ["#9473b4", "#7c57a1", "#60437d", "#442f58"] },
        orange: { dark: ["#b76a27", "#d6853f", "#e3ac7d", "#f1d6bf"], light: ["#b76f31", "#945a27", "#72451e", "#513216"] },
        pink:   { dark: ["#cc5184", "#d97ba2", "#e5a5c0", "#f2d2e0"], light: ["#ba6689", "#a3496e", "#7e3955", "#5a293d"] }
    })
    readonly property var levels: (palettes[paletteName] || palettes.green)[darkTheme ? "dark" : "light"]
    readonly property color accent: levels[2]
    readonly property color onAccent: darkTheme ? "#1d1c1a" : "#fbf9f5"
    readonly property color textColor: Kirigami.Theme.textColor
    readonly property color emptyColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.08)
    readonly property color hairline: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.1)
    readonly property real gu: Kirigami.Units.gridUnit
    readonly property int gap: 3
    // height of one habit in the large view: header, month labels, 7 rows of squares
    readonly property real blockHeight: Math.ceil(gu * 1.4 + gu * 0.9 + 7 * Math.round(gu * 0.65) + 6 * gap + 4)

    function cellColor(day) {
        if (day === null) return "transparent"
        return day.level === 0 ? emptyColor : levels[day.level - 1]
    }

    Plasmoid.icon: "office-calendar"
    Plasmoid.backgroundHints: tileStyle === "frosted" ? PlasmaCore.Types.DefaultBackground
                            : tileStyle === "transparent" ? PlasmaCore.Types.ShadowBackground
                            : PlasmaCore.Types.NoBackground
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar ? fullRepresentation : compactRepresentation
    toolTipMainText: "Habits"
    toolTipSubText: habits.filter(h => h.today > 0).length + " of " + habits.length + " done today"

    // ---------- data ----------
    function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }
    function run(args, tag) {
        seq += 1
        executable.connectSource(habitCmd + " " + args + " #" + tag + "-" + seq)
    }
    function refresh() { run("json --weeks 53", "json") }
    function checkIn(name, date, undo) {
        run((undo ? "undo " : "done ") + shq(name) + (date ? " --date " + date : ""), "act")
    }
    function lastDays(h, n) {
        const all = []
        h.weeks.forEach(w => w.days.forEach(d => { if (d !== null) all.push(d) }))
        return all.slice(-n)
    }
    function stats(h) {
        return (h.today > 0 ? h.today + " today · " : "") + h.streak + "-day streak · best " + h.best
    }
    function describe(name, d) {
        const label = Qt.formatDate(new Date(d.date + "T12:00:00"), "ddd, MMM d")
        return name + " — " + label + ": " + (d.n === 1 ? "1 check-in" : d.n + " check-ins")
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: function (source, data) {
            disconnectSource(source)
            const code = data["exit code"]
            if (code === 127) {
                root.errorText = "The habit command isn't installed.\nRun ./install.sh in the habit-tracker folder."
                return
            }
            if (source.indexOf("#json-") !== -1) {
                if (code !== 0) { root.errorText = (data["stderr"] || "habit failed").trim(); return }
                try {
                    root.habits = JSON.parse(data["stdout"]).habits
                    root.errorText = ""
                } catch (e) {
                    root.errorText = "Couldn't read habit data"
                }
            } else {
                root.refresh()
            }
        }
    }
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()

    // ---------- building blocks ----------
    component DayCell: Rectangle {
        id: cell
        property var day: null
        property string habitName: ""
        property real size: root.gu * 0.65
        width: size
        height: size
        radius: Math.max(2, size * 0.2)
        color: root.cellColor(day)
        border.width: hover.hovered && day !== null ? 1.5 : 0
        border.color: root.textColor
        HoverHandler {
            id: hover
            enabled: cell.day !== null
            onHoveredChanged: root.hoverText = hovered ? root.describe(cell.habitName, cell.day) : ""
        }
        TapHandler {
            enabled: cell.day !== null
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: function (point, button) { root.checkIn(cell.habitName, cell.day.date, button === Qt.RightButton) }
        }
    }

    component Grid7: Row {   // weeks as columns, Sunday on top
        id: grid
        property var habit
        property int columns: 10
        property real cellSize: root.gu * 0.65
        spacing: root.gap
        Repeater {
            model: grid.habit ? grid.habit.weeks.slice(-grid.columns) : []
            Column {
                required property var modelData
                spacing: root.gap
                Repeater {
                    model: modelData.days
                    DayCell {
                        required property var modelData
                        day: modelData
                        habitName: grid.habit.name
                        size: grid.cellSize
                    }
                }
            }
        }
    }

    component CheckButton: Rectangle {   // round "+" (or ✓) button: outlined until done, filled once done
        id: btn
        property var habit
        property real size: root.gu * 1.8
        readonly property bool done: habit && habit.today > 0
        width: size
        height: size
        radius: size / 2
        color: done ? root.accent : (btnHover.hovered ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.12) : "transparent")
        border.width: done ? 0 : 1.5
        border.color: root.accent
        Text {
            anchors.centerIn: parent
            text: btn.done ? "✓" : "+"
            color: btn.done ? root.onAccent : root.accent
            font.pixelSize: btn.size * 0.55
            font.weight: Font.DemiBold
        }
        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: function (point, button) { root.checkIn(btn.habit.name, null, button === Qt.RightButton) }
        }
        HoverHandler { id: btnHover }
        PlasmaComponents.ToolTip {
            visible: btnHover.hovered
            text: "Click: check in today · right-click: undo"
        }
    }

    // ---------- the tile ----------
    fullRepresentation: Item {
        id: tile
        Layout.minimumWidth: root.gu * 5
        // grow the tile when a layout needs more room (e.g. all 7 rows of squares), instead of overflowing the padding
        Layout.minimumHeight: Math.max(root.gu * 5,
            content.item && content.item.neededHeight ? content.item.neededHeight + 2 * content.anchors.margins : 0)
        Layout.preferredWidth: root.gu * 20
        Layout.preferredHeight: root.gu * 12

        // large only once whole habit blocks fit (two, or all of them) - otherwise the strips read better than a clipped grid
        readonly property real blocksRoom: height - 2 * content.anchors.margins - root.gu * 1.2 + Kirigami.Units.largeSpacing
        readonly property bool largeFits: Math.floor(blocksRoom / (root.blockHeight + Kirigami.Units.largeSpacing))
                                          >= Math.min(2, Math.max(1, root.shown.length))
        readonly property string size: (width < root.gu * 11 && height < root.gu * 11) ? "small"
                                     : (largeFits ? "large" : "medium")

        Rectangle {   // "card" style
            anchors.fill: parent
            visible: root.tileStyle === "card"
            radius: Math.round(root.gu * 0.75)
            color: root.darkTheme ? Qt.rgba(0.114, 0.110, 0.102, 0.94) : Qt.rgba(0.984, 0.976, 0.961, 0.96)   // warm charcoal / warm paper
            border.width: 1
            border.color: root.hairline
        }

        Loader {
            id: content
            anchors.fill: parent
            // padding on every edge (frosted is smaller because Plasma's blurred frame adds its own margin)
            anchors.margins: root.tileStyle === "frosted" ? Math.round(root.gu * 0.6) : root.gu
            sourceComponent: root.errorText !== "" ? messageView
                           : root.shown.length === 0 ? messageView
                           : tile.size === "small" ? (root.single ? smallSingle : smallList)
                           : tile.size === "medium" ? (root.single ? mediumSingle : mediumList)
                           : largeView
        }
    }

    Component {
        id: messageView
        PlasmaComponents.Label {
            text: root.errorText !== "" ? root.errorText
                : root.selected !== "" ? "No habit called '" + root.selected + "'.\nRight-click → Configure to pick one."
                : "No habits yet.\nIn a terminal: habit add <name>"
            color: root.errorText !== "" ? Kirigami.Theme.negativeTextColor : root.textColor
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            opacity: root.errorText !== "" ? 1 : 0.7
        }
    }

    // small, one habit: big streak, last 7 days, check button
    Component {
        id: smallSingle
        Item {
            readonly property var h: root.shown[0]
            PlasmaComponents.Label {
                id: nameLabel
                anchors { left: parent.left; right: parent.right; top: parent.top }
                text: h.name
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Column {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                Text {
                    text: h.streak
                    color: h.streak > 0 ? root.accent : root.textColor
                    font.pixelSize: root.gu * 2.6
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                }
                PlasmaComponents.Label {
                    text: "day streak"
                    font: Kirigami.Theme.smallFont
                    opacity: 0.65
                }
            }
            Row {
                id: week
                anchors { left: parent.left; bottom: parent.bottom }
                spacing: 3
                readonly property real cell: root.gu * 0.6
                // up to the last 7 days, as many as fit beside the check button
                readonly property int count: Math.max(1, Math.min(7,
                    Math.floor((parent.width - checkButton.width - root.gu * 0.4 + spacing) / (cell + spacing))))
                Repeater {
                    model: root.lastDays(h, week.count)
                    DayCell {
                        required property var modelData
                        day: modelData
                        habitName: h.name
                        size: week.cell
                    }
                }
            }
            CheckButton {
                id: checkButton
                anchors { right: parent.right; bottom: parent.bottom }
                habit: h
            }
        }
    }

    // small, all habits: today's checklist
    Component {
        id: smallList
        Column {
            spacing: Kirigami.Units.smallSpacing
            readonly property int fits: Math.max(1, Math.floor((height - todayLabel.height) / (root.gu * 1.5)))
            PlasmaComponents.Label {
                id: todayLabel
                text: "Today · " + root.habits.filter(h => h.today > 0).length + " of " + root.habits.length
                font.weight: Font.DemiBold
            }
            Repeater {
                model: root.shown.slice(0, parent.fits)
                Row {
                    required property var modelData
                    spacing: Kirigami.Units.smallSpacing
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.gu * 0.9
                        height: width
                        radius: width / 2
                        color: modelData.today > 0 ? root.accent : "transparent"
                        border.width: modelData.today > 0 ? 0 : 1.5
                        border.color: root.accent
                    }
                    PlasmaComponents.Label {
                        text: modelData.name
                        opacity: modelData.today > 0 ? 1 : 0.75
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, root.gu * 7)
                    }
                    TapHandler {
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onTapped: function (point, button) { root.checkIn(modelData.name, null, button === Qt.RightButton) }
                    }
                }
            }
        }
    }

    // medium, one habit: header + grid; the squares keep their size and the tile grows to fit them
    Component {
        id: mediumSingle
        Item {
            id: ms
            readonly property var h: root.shown[0]
            readonly property real cellSize: Math.round(root.gu * 0.8)
            readonly property real neededHeight: header.implicitHeight + Kirigami.Units.smallSpacing
                                                 + 7 * cellSize + 6 * root.gap
            RowLayout {
                id: header
                anchors { left: parent.left; right: parent.right; top: parent.top }
                PlasmaComponents.Label { text: ms.h.name; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.maximumWidth: ms.width * 0.45 }
                PlasmaComponents.Label {
                    text: root.stats(ms.h)
                    font: Kirigami.Theme.smallFont
                    opacity: 0.65
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                CheckButton { habit: ms.h; size: root.gu * 1.4 }
            }
            Grid7 {
                anchors { right: parent.right; bottom: parent.bottom }
                habit: ms.h
                cellSize: ms.cellSize
                columns: Math.max(1, Math.min(53, Math.floor((ms.width + root.gap) / (ms.cellSize + root.gap))))
            }
        }
    }

    // medium, all habits: one strip of recent days per habit
    Component {
        id: mediumList
        Column {
            id: ml
            spacing: Kirigami.Units.smallSpacing
            // rows breathe into spare height (up to 2 grid units) instead of bunching at the top
            readonly property real rowH: Math.max(root.gu * 1.3, Math.min(root.gu * 2,
                (height + spacing) / Math.max(1, root.shown.length) - spacing))
            readonly property int fits: Math.max(1, Math.floor((height + spacing) / (rowH + spacing)))
            readonly property real nameW: Math.min(root.gu * 6, width * 0.3)
            readonly property real cell: root.gu * 0.75
            readonly property int days: Math.max(1, Math.floor((width - nameW - root.gu * 1.6 - 2 * spacing + root.gap) / (cell + root.gap)))
            Repeater {
                model: root.shown.slice(0, ml.fits)
                Row {
                    id: stripRow
                    required property var modelData
                    spacing: ml.spacing
                    height: ml.rowH
                    PlasmaComponents.Label {
                        width: ml.nameW
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.name
                        elide: Text.ElideRight
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: root.gap
                        Repeater {
                            model: root.lastDays(modelData, ml.days)
                            DayCell {
                                required property var modelData
                                day: modelData
                                habitName: stripRow.modelData.name
                                size: ml.cell
                            }
                        }
                    }
                    CheckButton {
                        anchors.verticalCenter: parent.verticalCenter
                        habit: modelData
                        size: root.gu * 1.2
                    }
                }
            }
        }
    }

    // large: full grids with month labels, scrollable
    Component {
        id: largeView
        Item {
            id: lv
            readonly property real cell: Math.round(root.gu * 0.65)
            readonly property int columns: Math.max(4, Math.min(53, Math.floor((width + root.gap) / (cell + root.gap))))
            Flickable {
                anchors.fill: parent
                anchors.bottomMargin: hint.height + Kirigami.Units.smallSpacing
                contentHeight: col.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: col
                    width: lv.width
                    spacing: Kirigami.Units.largeSpacing
                    Repeater {
                        model: root.shown
                        Column {
                            id: block
                            required property var modelData
                            spacing: 2
                            width: lv.width
                            RowLayout {
                                width: parent.width
                                PlasmaComponents.Label { text: block.modelData.name; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.maximumWidth: lv.width * 0.4 }
                                PlasmaComponents.Label {
                                    text: root.stats(block.modelData)
                                    font: Kirigami.Theme.smallFont
                                    opacity: 0.65
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                CheckButton { habit: block.modelData; size: root.gu * 1.4 }
                            }
                            Item {   // month labels
                                width: parent.width
                                height: monthProbe.height
                                PlasmaComponents.Label { id: monthProbe; text: "M"; visible: false; font: Kirigami.Theme.smallFont }
                                Repeater {
                                    model: block.modelData.weeks.slice(-lv.columns)
                                    PlasmaComponents.Label {
                                        required property var modelData
                                        required property int index
                                        x: index * (lv.cell + root.gap)
                                        text: modelData.month
                                        font: Kirigami.Theme.smallFont
                                        opacity: 0.55
                                    }
                                }
                            }
                            Grid7 { habit: block.modelData; columns: lv.columns; cellSize: lv.cell }
                        }
                    }
                }
            }
            Rectangle {   // separates the scrolling grids from the hint line
                anchors { left: parent.left; right: parent.right; bottom: hint.top; bottomMargin: Kirigami.Units.smallSpacing / 2 }
                height: 1
                color: root.hairline
            }
            PlasmaComponents.Label {
                id: hint
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                text: root.hoverText || "Click a square to add a check-in · right-click to remove one"
                font: Kirigami.Theme.smallFont
                opacity: root.hoverText ? 0.9 : 0.5
                elide: Text.ElideRight
            }
        }
    }
}
