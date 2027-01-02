// FocusRuler.qml — the focus timer under the Dynamic island's calendar: drag the
// ruler to a length and start it. While one runs, the ruler is what is left.
import QtQuick
import qs

Item {
  id: root

  property int minutes: 25
  readonly property int least: 5
  readonly property int most: 90
  signal started

  implicitHeight: 34

  component Words: Text {
    anchors.verticalCenter: parent.verticalCenter
    renderType: Theme.textRender
    font.family: Theme.textFamily
    font.features: Theme.tabular
    font.pixelSize: Theme.fontSize
    color: Theme.fg
  }

  Words {
    id: name
    text: "Focus"
  }

  TickRuler {
    anchors.left: name.right
    anchors.leftMargin: 14
    anchors.right: says.left
    anchors.rightMargin: 14
    anchors.verticalCenter: parent.verticalCenter
    tint: Tones.timing ? (() => Ticks.amber) : Ticks.plain
    value: Tones.timing ? Tones.timerLeft / Math.max(1, Tones.timerTotal) : (root.minutes - root.least) / (root.most - root.least)
    onMoved: v => {
      if (!Tones.timing)
        root.minutes = Math.round((root.least + v * (root.most - root.least)) / 5) * 5;
    }
  }

  Words {
    id: says
    anchors.right: go.left
    anchors.rightMargin: 14
    width: 64
    horizontalAlignment: Text.AlignRight
    text: Tones.timing ? Tones.formatLeft(Tones.timerLeft) : root.minutes + " min"
  }

  WordButton {
    id: go
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: 38
    horizontalAlignment: Text.AlignRight
    ink: Tones.timing ? Ticks.amber : Theme.accent
    text: Tones.timing ? "Stop" : "Start"
    onPressed: {
      if (Tones.timing) {
        Tones.stopTimer();
      } else {
        Tones.startTimer(root.minutes);
        root.started();
      }
    }
  }
}
