// SysInfoPopup.qml — CPU, memory, disk and hardware temperatures, with the
// numbers the bar has no room for.
import QtQuick
import Quickshell
import qs

MorphPanel {
  id: root

  cardWidth: wide(Skin.island ? 360 : 290)
  align: "right"

  function gb(value) {
    return value.toFixed(value < 10 ? 1 : 0);
  }

  Item {
    width: parent.width
    height: 18

    PanelTitle {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: "System"
    }

    Text {
      renderType: Theme.textRender
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      visible: !SysInfo.ready
      text: "reading…"
      font.family: Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.smallSize
      color: Theme.fgDim
    }
  }

  // Dynamic island: a dial each, as in its system drawer.
  readonly property var readings: [
    {
      label: "Processor",
      value: SysInfo.cpu,
      detail: ""
    },
    {
      label: "Memory",
      value: SysInfo.memory,
      detail: root.gb(SysInfo.memUsedGb) + " of " + root.gb(SysInfo.memTotalGb) + " GB"
    },
    {
      label: "Disk",
      value: SysInfo.disk,
      detail: root.gb(SysInfo.diskUsedGb) + " of " + root.gb(SysInfo.diskTotalGb) + " GB"
    }
  ].concat(SysInfo.temps.map(t => ({
          label: t.label,
          value: SysInfo.tempFraction(t),
          number: Math.round(t.temp) + "°",
          detail: "Limit " + Math.round(t.crit) + "°"
        })))

  Grid {
    visible: Skin.island
    columns: 3
    rowSpacing: 12

    Repeater {
      // By number: the readings change every few seconds and the dials stay.
      model: Skin.island ? root.readings.length : 0

      delegate: Item {
        id: reading
        required property int index
        readonly property var about: root.readings[index] ?? ({})

        width: (root.cardWidth - 28) / 3
        height: 104

        TickDial {
          anchors.horizontalCenter: parent.horizontalCenter
          radius: 32
          ticks: 33
          out: root.opened
          delay: 120 + reading.index * 60
          value: reading.about.value ?? 0
          number: reading.about.number ?? Math.round(value * 100)
          tint: Ticks.loud
        }
        Column {
          y: 66
          width: parent.width

          Text {
            renderType: Theme.textRender
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: reading.about.label ?? ""
            elide: Text.ElideRight
            font.family: Theme.textFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Theme.fg
          }
          Text {
            renderType: Theme.textRender
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: reading.about.detail ?? ""
            font.family: Theme.textFamily
            font.features: Theme.tabular
            font.pixelSize: Theme.smallSize
            color: Theme.fgDim
          }
        }
      }
    }
  }

  MetricBar {
    visible: !Skin.island
    width: parent.width
    glyph: Icons.cpu
    label: "Processor"
    value: SysInfo.cpu
  }

  MetricBar {
    visible: !Skin.island
    width: parent.width
    glyph: Icons.memory
    label: "Memory"
    value: SysInfo.memory
    detail: root.gb(SysInfo.memUsedGb) + " / " + root.gb(SysInfo.memTotalGb) + " GB"
  }

  MetricBar {
    visible: !Skin.island
    width: parent.width
    glyph: Icons.disk
    label: "Disk"
    value: SysInfo.disk
    detail: root.gb(SysInfo.diskUsedGb) + " / " + root.gb(SysInfo.diskTotalGb) + " GB"
  }

  // ------------------------------------------------------------ temperatures
  // Hidden outright when nothing readable was found, rather than showing a
  // header over an empty space.
  Item {
    width: parent.width
    height: visible ? 18 : 0
    visible: SysInfo.hasTemps && !Skin.island

    PanelTitle {
      anchors.left: parent.left
      anchors.bottom: parent.bottom
      text: "Thermals"
    }

    Text {
      renderType: Theme.textRender
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      // The trip point the hottest sensor is being measured against, so the
      // bars have a stated scale instead of an implied one.
      text: SysInfo.hottest ? "trip " + Math.round(SysInfo.hottest.crit) + "°" : ""
      font.family: Theme.textFamily
      font.features: Theme.tabular
      font.pixelSize: Theme.smallSize
      color: Theme.fgDim
    }
  }

  Repeater {
    model: Skin.island ? [] : SysInfo.temps

    delegate: MetricBar {
      required property var modelData

      width: parent.width
      glyph: Icons.forSensor(modelData.key)
      label: modelData.label
      value: SysInfo.tempFraction(modelData)
      readout: Math.round(modelData.temp) + " °C"
    }
  }
}
