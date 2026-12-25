// PickerStyleButton.qml — the switch in a wallpaper picker's corner.
//
// One segment per look in Wallpaper.pickerStyles, the current one lit. A click
// anywhere on it moves to the next look (so a third one just cycles), and the
// open picker is swapped for it in place (StatusCluster.qml). Tab does the same.
//
// Both pickers lay a dark scrim or glow behind it, so it's drawn light-on-dark
// whatever the skin.
import QtQuick
import qs

Rectangle {
  id: root

  readonly property var labels: ({
      wheel: "Wheel",
      deck: "Deck"
    })

  implicitWidth: row.implicitWidth + 8
  implicitHeight: 34
  radius: Skin.neon ? 0 : height / 2
  color: Qt.rgba(0.02, 0.03, 0.05, area.containsMouse ? 0.62 : 0.48)
  border.width: 1
  border.color: Skin.neon ? Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, 0.7) : Qt.rgba(1, 1, 1, area.containsMouse ? 0.32 : 0.18)

  Behavior on color {
    ColorAnimation {
      duration: 160
    }
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: 2

    Repeater {
      model: Wallpaper.pickerStyles

      delegate: Rectangle {
        required property string modelData
        readonly property bool current: modelData === Wallpaper.pickerStyle

        width: label.implicitWidth + 26
        height: root.height - 8
        radius: Skin.neon ? 0 : height / 2
        color: !current ? "transparent" : Skin.neon ? Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, 0.22) : Qt.rgba(1, 1, 1, 0.2)

        Behavior on color {
          ColorAnimation {
            duration: 220
          }
        }

        Text {
          id: label
          renderType: Theme.textRender
          anchors.centerIn: parent
          text: {
            const t = root.labels[parent.modelData] ?? parent.modelData;
            return Skin.neon ? t.toUpperCase() : t;
          }
          color: parent.current ? (Skin.neon ? Theme.neonInfo : "white") : "#aab3bf"
          font.family: Skin.neon ? Theme.monoFamily : Theme.textFamily
          font.pixelSize: 13
          font.letterSpacing: Skin.neon ? 1.5 : 0.2
          font.weight: parent.current ? Font.DemiBold : Font.Normal
        }
      }
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: Wallpaper.cyclePickerStyle()
  }
}
