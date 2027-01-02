// TonesPopup.qml — pick a healing frequency, or stop the one that's playing.
//
// Two columns of tiles, ordered by pitch so the grid reads as a scale. The tile
// that is sounding is filled with the accent; clicking it again is the stop.
import QtQuick
import qs

MorphPanel {
  id: root

  readonly property int columns: 2
  readonly property int tileSpacing: 6
  readonly property int tileWidth: Math.floor((cardWidth - 28 - tileSpacing * (columns - 1)) / columns)
  readonly property int tileHeight: Skin.island ? 48 : 40

  cardWidth: wide(300)
  align: "center"

  // ------------------------------------------------------------------ header
  Item {
    width: parent.width
    height: 20

    PanelTitle {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: "Frequencies"
    }

    Text {
      renderType: Theme.textRender
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: Tones.active ? Tones.playing + " Hz" : "silent"
      font.family: Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.fontSize
      font.bold: true
      color: Tones.active ? Theme.accent : Theme.fgDim

      Behavior on color {
        ColorAnimation {
          duration: Theme.animFast
        }
      }
    }
  }

  // ------------------------------------------------------------------- tiles
  Grid {
    width: parent.width
    columns: root.columns
    spacing: root.tileSpacing

    Repeater {
      model: Tones.catalogue

      delegate: Rectangle {
        id: tile

        required property var modelData
        required property int index

        readonly property bool sounding: Tones.playing === modelData.hz

        width: root.tileWidth
        height: root.tileHeight
        radius: Theme.corner(10)
        color: sounding ? Theme.picked : hover.containsMouse ? Theme.rowHover : Theme.tile

        Behavior on color {
          ColorAnimation {
            duration: Theme.animFast
          }
        }

        scale: hover.containsMouse && !Skin.island ? 1.04 : 1.0

        Behavior on scale {
          NumberAnimation {
            duration: Theme.animFast
            easing.type: Easing.OutBack
          }
        }

        Column {
          anchors.left: parent.left
          anchors.leftMargin: 10
          anchors.right: parent.right
          anchors.rightMargin: 8
          anchors.verticalCenter: parent.verticalCenter
          anchors.verticalCenterOffset: Skin.island ? -5 : 0
          spacing: 1

          Text {
            renderType: Theme.textRender
            text: tile.modelData.hz + " Hz"
            font.family: Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.fontSize
            font.bold: true
            color: tile.sounding ? Theme.accent : Theme.fg

            Behavior on color {
              ColorAnimation {
                duration: Theme.animFast
              }
            }
          }

          Text {
            renderType: Theme.textRender
            width: parent.width
            text: tile.modelData.name
            elide: Text.ElideRight
            font.family: Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.smallSize - 1
            color: Theme.fgDim
          }
        }

        // Dynamic island: the closer the ticks, the higher the tone.
        TickRow {
          visible: Skin.island
          x: 10
          y: parent.height - 8
          width: parent.width - 24
          ticks: 12 + tile.index * 3
          lit: tile.sounding ? 1 : 0
        }

        MouseArea {
          id: hover

          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: Tones.toggle(tile.modelData.hz)
        }
      }
    }
  }

  Rectangle {
    width: parent.width
    height: 1
    color: Theme.rule
  }

  // ------------------------------------------------------------------ volume
  Row {
    width: parent.width
    spacing: 10

    Text {
      renderType: Theme.textRender
      anchors.verticalCenter: parent.verticalCenter
      width: 20
      horizontalAlignment: Text.AlignHCenter
      text: Tones.volume < 0.02 ? Icons.volMute : Tones.volume < 0.5 ? Icons.volLow : Icons.volMed
      font.family: Theme.iconFamily
      font.pixelSize: Theme.iconSize + 2
      color: Tones.active ? Theme.accent : Theme.fgDim

      Behavior on color {
        ColorAnimation {
          duration: Theme.animFast
        }
      }
    }

    Slider {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - 30
      value: Tones.volume
      onMoved: v => Tones.setVolume(v)
    }
  }

  Rectangle {
    width: parent.width
    height: 1
    color: Theme.rule
  }

  // ------------------------------------------------------------ focus timer
  // Presets while idle; once running, the time left and a way to stop it. The
  // countdown also lives in the bar's island while it runs.
  Item {
    width: parent.width
    height: 30

    Text {
      renderType: Theme.textRender
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: Icons.timer
      font.family: Theme.iconFamily
      font.pixelSize: Theme.iconSize + 2
      color: Tones.timing ? Theme.accent : Theme.fgDim
    }

    Text {
      renderType: Theme.textRender
      anchors.left: parent.left
      anchors.leftMargin: 26
      anchors.verticalCenter: parent.verticalCenter
      text: Tones.timing ? Tones.formatLeft(Tones.timerLeft) : "Focus"
      font.family: Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.fontSize
      font.bold: Tones.timing
      color: Tones.timing ? Theme.accent : Theme.fg
    }

    Row {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: 6

      Repeater {
        model: Tones.timing ? ["stop"] : Tones.timerPresets

        delegate: Rectangle {
          id: chip

          required property var modelData
          readonly property bool isStop: modelData === "stop"

          width: chipLabel.implicitWidth + 18
          height: 24
          radius: Theme.corner(12)
          color: chipHover.containsMouse ? (isStop ? Qt.rgba(Theme.crit.r, Theme.crit.g, Theme.crit.b, 0.2) : Theme.accentSoft) : Theme.raised

          Behavior on color {
            ColorAnimation {
              duration: Theme.animFast
            }
          }

          Text {
            renderType: Theme.textRender
            id: chipLabel
            anchors.centerIn: parent
            text: chip.isStop ? "Stop timer" : chip.modelData + " min"
            font.family: Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.smallSize + 1
            color: chipHover.containsMouse ? (chip.isStop ? Theme.crit : Theme.accent) : Theme.fg
          }

          MouseArea {
            id: chipHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.isStop ? Tones.stopTimer() : Tones.startTimer(chip.modelData)
          }
        }
      }
    }
  }

  // ------------------------------------------------------------------- stop
  // Only while something is sounding — an always-visible stop that does nothing
  // most of the time is just noise in a small card.
  Rectangle {
    width: parent.width
    height: Tones.active ? 30 : 0
    radius: Skin.island ? 15 : Theme.corner(9)
    clip: true
    visible: height > 0

    color: stopHover.containsMouse ? Theme.hover : Theme.raised

    Behavior on height {
      NumberAnimation {
        duration: Theme.animFast
        easing.type: Easing.OutCubic
      }
    }
    Behavior on color {
      ColorAnimation {
        duration: Theme.animFast
      }
    }

    Row {
      anchors.centerIn: parent
      spacing: 7

      Text {
        renderType: Theme.textRender
        anchors.verticalCenter: parent.verticalCenter
        text: Icons.stop
        font.family: Theme.iconFamily
        font.pixelSize: Theme.iconSize
        color: stopHover.containsMouse ? Theme.crit : Theme.fgDim

        Behavior on color {
          ColorAnimation {
            duration: Theme.animFast
          }
        }
      }

      Text {
        renderType: Theme.textRender
        anchors.verticalCenter: parent.verticalCenter
        text: Tones.active ? "Stop " + Tones.nameFor(Tones.playing) : "Stop"
        font.family: Theme.textFamily
        font.features: Theme.tabular
        font.pixelSize: Theme.fontSize
        color: stopHover.containsMouse ? Theme.fg : Theme.fgDim

        Behavior on color {
          ColorAnimation {
            duration: Theme.animFast
          }
        }
      }
    }

    MouseArea {
      id: stopHover

      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: Tones.stop()
    }
  }
}
