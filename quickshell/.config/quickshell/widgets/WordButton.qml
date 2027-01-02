// WordButton.qml — a button that is only its word, on the Dynamic island's
// cards. Put `height` at what should be easy to hit; the word is centred in it.
import QtQuick
import qs

Text {
  id: root

  property color ink: Theme.fg
  property bool off: false
  signal pressed

  height: 32
  verticalAlignment: Text.AlignVCenter
  renderType: Theme.textRender
  font.family: Theme.textFamily
  font.pixelSize: Theme.fontSize + 1
  font.bold: true
  color: ink
  opacity: off ? 0.4 : area.containsMouse ? 1 : 0.85
  scale: area.pressed && !off ? 0.92 : 1

  Behavior on opacity {
    NumberAnimation {
      duration: 120
    }
  }
  Behavior on scale {
    NumberAnimation {
      duration: 160
      easing.type: Easing.OutCubic
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    anchors.leftMargin: -10
    anchors.rightMargin: -10
    hoverEnabled: true
    cursorShape: root.off ? Qt.ArrowCursor : Qt.PointingHandCursor
    onClicked: {
      if (!root.off)
        root.pressed();
    }
  }
}
