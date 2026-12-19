import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as P5Support

KCM.SimpleKCM {
    id: page

    property string cfg_habit
    property string cfg_habitDefault
    property string cfg_tileStyle
    property string cfg_tileStyleDefault
    property string cfg_palette
    property string cfg_paletteDefault

    property var habitNames: []

    P5Support.DataSource {
        engine: "executable"
        connectedSources: ['"$HOME/.local/bin/habit" json --weeks 1']
        onNewData: function (source, data) {
            disconnectSource(source)
            try {
                page.habitNames = JSON.parse(data["stdout"]).habits.map(h => h.name)
            } catch (e) {
                page.habitNames = []
            }
        }
    }

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: habitBox
            Kirigami.FormData.label: "Show:"
            model: ["All habits"].concat(page.habitNames)
            currentIndex: page.cfg_habit === "" ? 0 : Math.max(0, page.habitNames.indexOf(page.cfg_habit) + 1)
            onActivated: function (i) { page.cfg_habit = i === 0 ? "" : page.habitNames[i - 1] }
        }

        QQC2.Label {
            text: "Tip: add this widget several times, one per habit, for a phone-style grid of tiles."
            wrapMode: Text.Wrap
            opacity: 0.7
            Layout.maximumWidth: Kirigami.Units.gridUnit * 20
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.ComboBox {
            Kirigami.FormData.label: "Style:"
            textRole: "text"
            valueRole: "value"
            model: [
                { text: "Frosted glass", value: "frosted" },
                { text: "Solid card", value: "card" },
                { text: "Transparent", value: "transparent" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(page.cfg_tileStyle))
            onActivated: page.cfg_tileStyle = currentValue
        }

        QQC2.ComboBox {
            Kirigami.FormData.label: "Colour:"
            textRole: "text"
            valueRole: "value"
            model: [
                { text: "Green (GitHub)", value: "green" },
                { text: "Blue", value: "blue" },
                { text: "Purple", value: "purple" },
                { text: "Orange", value: "orange" },
                { text: "Pink", value: "pink" }
            ]
            Component.onCompleted: currentIndex = Math.max(0, indexOfValue(page.cfg_palette))
            onActivated: page.cfg_palette = currentValue
        }
    }
}
