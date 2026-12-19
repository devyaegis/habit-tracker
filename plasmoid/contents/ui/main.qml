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
    readonly property var palettes: ({
        green:  { dark: ["#0e4429", "#006d32", "#26a641", "#39d353"], light: ["#9be9a8", "#40c463", "#30a14e", "#216e39"] },
        blue:   { dark: ["#0c2d6b", "#1f4fa8", "#3b82f6", "#93c5fd"], light: ["#bfdbfe", "#60a5fa", "#2563eb", "#1e3a8a"] },
        purple: { dark: ["#3b0764", "#6b21a8", "#a855f7", "#d8b4fe"], light: ["#e9d5ff", "#c084fc", "#9333ea", "#581c87"] },
        orange: { dark: ["#431407", "#9a3412", "#f97316", "#fdba74"], light: ["#fed7aa", "#fb923c", "#ea580c", "#7c2d12"] },
        pink:   { dark: ["#500724", "#9d174d", "#ec4899", "#f9a8d4"], light: ["#fbcfe8", "#f472b6", "#db2777", "#831843"] }
    })
    readonly property var levels: (palettes[paletteName] || palettes.green)[darkTheme ? "dark" : "light"]
    readonly property color accent: darkTheme ? levels[3] : levels[2]
    readonly property color textColor: Kirigami.Theme.textColor
    readonly property color emptyColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.12)
    readonly property real gu: Kirigami.Units.gridUnit
    readonly property int gap: 3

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
        border.width: hover.hovered && day !== null ? 1 : 0
        border.color: Kirigami.Theme.highlightColor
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

    component CheckButton: Rectangle {   // round "+" (or ✓) button
        id: btn
        property var habit
        property real size: root.gu * 1.8
        width: size
        height: size
        radius: size / 2
        color: habit && habit.today > 0 ? root.accent : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
        Text {
            anchors.centerIn: parent
            text: btn.habit && btn.habit.today > 0 ? "✓" : "+"
            color: btn.habit && btn.habit.today > 0 ? (root.darkTheme ? "#0d1117" : "white") : root.textColor
            font.pixelSize: btn.size * 0.55
            font.bold: true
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

        readonly property string size: (width < root.gu * 11 && height < root.gu * 11) ? "small"
                                     : (height < root.gu * 11 ? "medium" : "large")

        Rectangle {   // "card" style
            anchors.fill: parent
            visible: root.tileStyle === "card"
            radius: root.gu
            color: root.darkTheme ? Qt.rgba(0.086, 0.106, 0.133, 0.9) : Qt.rgba(1, 1, 1, 0.92)
            border.width: 1
            border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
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
                font.bold: true
                elide: Text.ElideRight
            }
            Column {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                Text {
                    text: h.streak
                    color: h.streak > 0 ? root.accent : root.textColor
                    font.pixelSize: root.gu * 2.6
                    font.bold: true
                }
                PlasmaComponents.Label {
                    text: "day streak"
                    font: Kirigami.Theme.smallFont
                    opacity: 0.7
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
                text: "Today · " + root.habits.filter(h => h.today > 0).length + "/" + root.habits.length
                font.bold: true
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
                        border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.5)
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
                PlasmaComponents.Label { text: ms.h.name; font.bold: true; elide: Text.ElideRight; Layout.maximumWidth: ms.width * 0.45 }
                PlasmaComponents.Label {
                    text: "streak " + ms.h.streak + "d · best " + ms.h.best + "d"
                    font: Kirigami.Theme.smallFont
                    opacity: 0.7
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
            readonly property real rowH: root.gu * 1.3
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
                                PlasmaComponents.Label { text: block.modelData.name; font.bold: true; elide: Text.ElideRight; Layout.maximumWidth: lv.width * 0.4 }
                                PlasmaComponents.Label {
                                    text: (block.modelData.today > 0 ? "✓ " + block.modelData.today + " · " : "")
                                          + "streak " + block.modelData.streak + "d · best " + block.modelData.best + "d"
                                    font: Kirigami.Theme.smallFont
                                    opacity: 0.7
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
                                        opacity: 0.6
                                    }
                                }
                            }
                            Grid7 { habit: block.modelData; columns: lv.columns; cellSize: lv.cell }
                        }
                    }
                }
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
