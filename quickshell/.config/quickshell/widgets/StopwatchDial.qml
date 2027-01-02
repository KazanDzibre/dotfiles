// StopwatchDial.qml — the stopwatch in the Dynamic island skin: a minute of
// ticks that fills as it runs, a mark outside it where each lap ended, the
// buttons as words and the latest laps beside it.
import QtQuick
import qs

Item {
  id: root

  // The laps there is room for.
  readonly property int shownLaps: 4
  readonly property var laps: Stopwatch.laps.slice(0, Stopwatch.laps.length > shownLaps ? shownLaps - 1 : shownLaps)

  component Words: Text {
    renderType: Theme.textRender
    font.family: Theme.textFamily
    font.features: Theme.tabular
    font.pixelSize: Theme.fontSize
    color: Theme.fg
  }

  TickRing {
    id: dial
    x: 22
    y: 10
    width: 172
    height: 172
    head: Stopwatch.active
    lit: Stopwatch.active ? Math.floor(Stopwatch.elapsed / 1000) % 60 + 1 : 0

    Repeater {
      model: Stopwatch.laps.slice(0, 12)

      delegate: Item {
        required property var modelData
        x: dial.width / 2
        y: dial.height / 2
        rotation: modelData.total % 60000 / 60000 * 360 - 90
        transformOrigin: Item.TopLeft

        Rectangle {
          x: dial.radius + 4
          y: -1.3
          width: 7
          height: 2.6
          antialiasing: true
          color: Ticks.amber
        }
      }
    }

    Words {
      anchors.centerIn: parent
      text: Stopwatch.format(Stopwatch.elapsed, true)
      font.bold: true
      font.pixelSize: Stopwatch.elapsed >= 3600000 ? 18 : 23
    }
  }

  Row {
    id: words
    x: 222
    y: 20
    spacing: 28

    WordButton {
      ink: Theme.accent
      text: Stopwatch.running ? "Pause" : Stopwatch.elapsed > 0 ? "Resume" : "Start"
      onPressed: Stopwatch.toggle()
    }
    WordButton {
      text: "Lap"
      off: !Stopwatch.running
      onPressed: Stopwatch.lap()
    }
    WordButton {
      text: "Reset"
      off: Stopwatch.elapsed === 0
      onPressed: Stopwatch.reset()
    }
  }

  Column {
    anchors.left: words.left
    anchors.right: parent.right
    anchors.rightMargin: 24
    y: 66
    spacing: 8

    Words {
      visible: Stopwatch.laps.length === 0
      text: "No laps yet"
      color: Theme.fgDim
    }

    Repeater {
      model: root.laps

      delegate: Item {
        id: lap
        required property var modelData
        width: parent.width
        height: 18

        Words {
          text: "Lap " + lap.modelData.n
          color: Ticks.amber
        }
        Words {
          anchors.right: total.left
          anchors.rightMargin: 16
          text: "+" + Stopwatch.format(lap.modelData.split, true)
        }
        Words {
          id: total
          anchors.right: parent.right
          text: Stopwatch.format(lap.modelData.total, true)
          color: Theme.fgDim
        }
      }
    }

    Words {
      visible: Stopwatch.laps.length > root.laps.length
      text: (Stopwatch.laps.length - root.laps.length) + " earlier"
      color: Theme.fgDim
    }
  }
}
