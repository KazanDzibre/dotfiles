// PanelSwitch.qml — on or off, at the end of a panel's heading. In the Dynamic
// island a short row of ticks that lights up from left to right.
import QtQuick
import qs

Item {
  id: root

  property bool on: false
  signal toggled

  implicitWidth: Skin.island ? 44 : 36
  implicitHeight: 20

  // How far it is lit, 0..1.
  property real lit: on ? 1 : 0
  Behavior on lit {
    NumberAnimation {
      duration: 320
      easing.type: Easing.InOutQuad
    }
  }

  Rectangle {
    visible: !Skin.island
    anchors.fill: parent
    radius: Theme.corner(10)
    color: root.on ? Theme.accent : Theme.raised

    Behavior on color {
      ColorAnimation {
        duration: Theme.animFast
      }
    }

    Rectangle {
      x: root.on ? parent.width - width - 3 : 3
      anchors.verticalCenter: parent.verticalCenter
      width: 14
      height: 14
      radius: Theme.corner(7)
      color: root.on ? Theme.base : Theme.fgDim

      Behavior on x {
        NumberAnimation {
          duration: Theme.animSlow
          easing.type: Easing.OutBack
        }
      }
    }
  }

  TickGlow {
    visible: Skin.island && root.lit > 0.5
    opacity: root.lit * 2 - 1
    tint: Theme.accent
    x: 41 - reach
    y: root.height / 2 - reach
  }
  Repeater {
    model: Skin.island ? 10 : 0

    delegate: Rectangle {
      required property int index
      readonly property bool head: index === 9 && root.lit > 0.99

      x: 3 + index * 4.2 - width / 2
      y: (root.height - height) / 2
      width: head ? 2.4 : 1.6
      height: head ? 16 : 10
      antialiasing: true
      color: Ticks.color(Theme.accent, index / 9, root.lit * 10 > index, head)

      Behavior on height {
        NumberAnimation {
          duration: 160
          easing.type: Easing.OutCubic
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    anchors.margins: -4
    cursorShape: Qt.PointingHandCursor
    onClicked: root.toggled()
  }
}
