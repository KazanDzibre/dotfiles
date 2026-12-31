// ToolsPopup.qml — apps & tools, the launcher grid that used to sit at the
// bottom of the control center and made it too tall. Opened from the control
// center's "Apps & tools" row; richer panels (Dashboard, Windows, Clipboard…)
// are asked for through `panelRequested`, which StatusCluster.qml answers.
import QtQuick
import Quickshell
import qs

MorphPanel {
  id: root

  cardWidth: 372
  align: "right"
  contentSpacing: 12

  signal panelRequested(string name)

  readonly property int inner: cardWidth - 28

  function request(name) {
    root.panelRequested(name);
  }

  component Launcher: Rectangle {
    id: launcher

    property string glyph
    property string label
    property bool lit: false
    property int badge: 0
    signal activated(int button)

    width: (root.inner - 24) / 4
    height: 60
    radius: Theme.corner(14)
    color: launchArea.containsMouse ? Theme.accentSoft : Theme.raised
    scale: launchArea.pressed ? 0.93 : 1
    transform: Translate {
      y: launchArea.containsMouse ? -2 : 0
      Behavior on y {
        NumberAnimation {
          duration: 200
          easing.type: Easing.OutBack
        }
      }
    }

    Behavior on color {
      ColorAnimation {
        duration: Theme.animFast
      }
    }
    Behavior on scale {
      SpringAnimation {
        spring: 6
        damping: 0.3
        epsilon: 0.002
      }
    }

    Column {
      anchors.centerIn: parent
      spacing: 6

      Text {
        renderType: Theme.textRender
        anchors.horizontalCenter: parent.horizontalCenter
        text: launcher.glyph
        font.family: Theme.iconFamily
        font.pixelSize: Theme.iconSize + 2
        color: launcher.lit || launchArea.containsMouse ? Theme.accent : Theme.fg
      }
      Text {
        renderType: Theme.textRender
        anchors.horizontalCenter: parent.horizontalCenter
        text: launcher.label
        font.family: Theme.textFamily
        font.features: Theme.tabular
        font.pixelSize: Theme.smallSize
        color: launchArea.containsMouse ? Theme.accent : Theme.fgDim
      }
    }

    Rectangle {
      visible: launcher.badge > 0
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.margins: 6
      width: Math.max(16, badgeText.implicitWidth + 8)
      height: 16
      radius: Theme.corner(8)
      color: Theme.accent

      Text {
        renderType: Theme.textRender
        id: badgeText
        anchors.centerIn: parent
        text: launcher.badge > 99 ? "99+" : launcher.badge
        font.family: Theme.textFamily
        font.features: Theme.tabular
        font.pixelSize: Theme.smallSize - 1
        font.bold: true
        color: Theme.base
      }
    }

    MouseArea {
      id: launchArea
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: event => launcher.activated(event.button)
    }
  }

  Text {
    renderType: Theme.textRender
    text: "APPS & TOOLS"
    font.family: Theme.textFamily
    font.features: Theme.tabular
    font.pixelSize: Theme.smallSize
    font.bold: true
    font.letterSpacing: 1
    color: Theme.fgDim
  }

  Grid {
    columns: 4
    spacing: 8

    Repeater {
      model: tools.entries

      delegate: Launcher {
        required property var modelData
        glyph: modelData.glyph
        label: modelData.label
        lit: modelData.lit ?? false
        badge: modelData.badge ?? 0
        onActivated: button => tools.run(modelData.id, button)
      }
    }
  }

  ToolActions {
    id: tools
    onDismiss: root.close()
    onPanelRequested: name => root.request(name)
  }
}
