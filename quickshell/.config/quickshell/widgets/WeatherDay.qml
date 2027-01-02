// WeatherDay.qml — the weather in the Dynamic island skin: a day as a ruler.
// Each tick is twenty minutes, as tall as it is warm; the chance of rain hangs
// underneath. Drag along it for another hour, click a day below for its ruler.
// The sky behind melts up into the island's black.
//
// Always dark, whatever the island is made of, so it carries its own inks.
import QtQuick
import qs

Item {
  id: root

  property bool out: false
  property bool night: false
  property real radius: 22

  readonly property color ink: "#f4efe2"
  readonly property color dim: "#c3beb3"
  property color hot: Theme.accent

  property int day: 0
  // The hour being looked at, or -1: now (or noon, on another day).
  property int picked: -1
  onOutChanged: if (out) {
    day = 0;
    picked = -1;
  }

  readonly property var now: Time.now
  readonly property bool live: day === 0 && picked < 0
  readonly property int hour: picked >= 0 ? picked : day === 0 ? now.getHours() : 12
  readonly property var hours: Weather.hourly.slice(day * 24, day * 24 + 25)
  readonly property bool known: hours.length >= 24
  readonly property var at: known ? hours[hour] : null
  readonly property var info: Weather.days[day] ?? null
  readonly property real coldest: known ? Math.min(...hours.map(h => h.tempC)) : 0
  readonly property real warmest: known ? Math.max(...hours.map(h => h.tempC)) : 0

  readonly property int ticks: 72
  readonly property int tip: hour * 3 + (live ? Math.floor(now.getMinutes() / 20) : 0)

  // 0 the coldest of the day, 1 the warmest. A day that hardly changes stays flat.
  function warmth(i) {
    const a = Math.floor(i / 3), b = Math.min(a + 1, hours.length - 1);
    const t = hours[a].tempC + (hours[b].tempC - hours[a].tempC) * (i % 3) / 3;
    return (t - coldest) / Math.max(6, warmest - coldest);
  }

  component Words: Text {
    renderType: Theme.textRender
    font.family: Theme.textFamily
    font.features: Theme.tabular
    font.pixelSize: Theme.fontSize
    color: root.ink
  }

  WeatherBackdrop {
    anchors.fill: parent
    radius: root.radius
    code: Weather.code
    night: root.night
  }
  Rectangle {
    anchors.fill: parent
    anchors.topMargin: -1
    bottomLeftRadius: root.radius
    bottomRightRadius: root.radius
    gradient: Gradient {
      GradientStop {
        position: 0
        color: "#050403"
      }
      GradientStop {
        position: 0.12
        color: "#050403"
      }
      GradientStop {
        position: 0.55
        color: "#98050403"
      }
      GradientStop {
        position: 1
        color: root.night ? "#00050403" : "#554a6892"
      }
    }
  }

  Words {
    id: degrees
    x: 24
    y: 10
    text: (root.live ? Weather.tempC : root.at ? Math.round(root.at.tempC) : "–") + "°"
    font.bold: true
    font.pixelSize: 44
  }
  Column {
    anchors.left: degrees.right
    anchors.leftMargin: 18
    anchors.right: glyph.left
    anchors.rightMargin: 12
    anchors.verticalCenter: degrees.verticalCenter
    spacing: 3

    Words {
      width: parent.width
      elide: Text.ElideRight
      text: root.live ? "Now, " + Weather.description.toLowerCase() : root.at ? (root.info && root.day > 0 ? root.info.name + " " : "") + String(root.hour).padStart(2, "0") + ":00, " + Weather.sayWmo(root.at.code) : ""
      font.bold: true
      font.pixelSize: Theme.fontSize + 2
    }
    Words {
      width: parent.width
      elide: Text.ElideRight
      text: root.at ? root.at.rain + "% chance of rain, feels like " + (root.live ? Weather.feelsC : Math.round(root.at.feelsC)) + "°" : "Feels like " + Weather.feelsC + "°"
      color: root.dim
    }
  }
  Text {
    id: glyph
    anchors.right: parent.right
    anchors.rightMargin: 24
    anchors.verticalCenter: degrees.verticalCenter
    renderType: Theme.textRender
    font.family: Theme.iconFamily
    font.pixelSize: 36
    text: root.live || !root.at ? Weather.glyph : Weather.glyphForWmo(root.at.code)
    color: root.hot
  }

  Item {
    id: ruler
    x: 22
    y: 82
    width: root.width - 44
    height: 108
    visible: root.known

    readonly property real base: 66
    readonly property real step: (width - 4) / (root.ticks - 1)

    TickGlow {
      tint: root.hot
      reach: 20
      x: 2 + root.tip * ruler.step - reach
      y: ruler.base - 20 - reach
    }

    Repeater {
      model: root.known ? root.ticks : 0

      delegate: Rectangle {
        required property int index
        readonly property bool head: index === root.tip
        readonly property bool lit: index < root.tip

        x: 2 + index * ruler.step - width / 2
        y: ruler.base - height + (head ? 2 : 0)
        width: head ? 3 : 2
        height: 12 + 44 * root.warmth(index) + (head ? 8 : 0)
        antialiasing: true
        color: head ? "white" : lit ? Qt.rgba(root.hot.r, root.hot.g, root.hot.b, 0.55 + 0.45 * index / Math.max(1, root.tip)) : Qt.rgba(1, 1, 1, 0.26)

        Behavior on height {
          NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
          }
        }
      }
    }

    // Rain, from ten percent up.
    Repeater {
      model: root.known ? 24 : 0

      delegate: Rectangle {
        required property int index
        readonly property int chance: root.hours[index].rain

        visible: chance >= 10
        x: 2 + index * 3 * ruler.step - width / 2
        y: ruler.base + 8
        width: 2
        height: chance * 0.3
        antialiasing: true
        color: "#a9d0f7"
        opacity: index === root.hour ? 1 : 0.75
      }
    }

    MouseArea {
      anchors.fill: parent
      preventStealing: true
      cursorShape: Qt.PointingHandCursor
      function to(x) {
        root.picked = Math.max(0, Math.min(23, Math.round((x - 2) / ruler.step / 3)));
      }
      onPressed: mouse => to(mouse.x)
      onPositionChanged: mouse => to(mouse.x)
      onWheel: wheel => root.picked = Math.max(0, Math.min(23, root.hour + (wheel.angleDelta.y > 0 ? 1 : -1)))
    }
  }
  Words {
    visible: !root.known
    anchors.centerIn: ruler
    text: "The hours aren't here yet"
    color: root.dim
  }

  Repeater {
    model: root.known ? 6 : 0

    delegate: Words {
      required property int index
      x: ruler.x + 2 + index * 12 * ruler.step - (index === 0 ? 0 : width / 2)
      y: 192
      text: String(index * 4).padStart(2, "0")
      font.pixelSize: Theme.smallSize + 1
      color: root.dim
    }
  }

  Grid {
    id: facts
    x: 24
    y: 224
    columns: 3
    columnSpacing: 24
    rowSpacing: 7

    Repeater {
      model: [["Humidity", (root.live ? Weather.humidity : root.at ? root.at.humidity : 0) + "%"], ["Wind", (root.live ? Weather.windKmh : root.at ? Math.round(root.at.wind) : 0) + " km/h"], ["UV", String(root.live ? Weather.uv : root.at ? Math.round(root.at.uv) : 0)], ["Air quality", Weather.aqi < 0 ? "–" : String(Weather.aqi)], ["Sunrise", root.info ? root.info.sunrise : Weather.sunrise], ["Sunset", root.info ? root.info.sunset : Weather.sunset]]

      delegate: Item {
        id: fact
        required property var modelData
        required property int index
        width: (root.width - 48 - 2 * facts.columnSpacing) / 3
        height: 18

        Words {
          text: fact.modelData[0]
          color: root.dim
        }
        Words {
          anchors.right: parent.right
          text: fact.modelData[1]
          // The air's own colour, when it isn't simply good.
          color: fact.index === 3 && Weather.aqi > 50 ? Weather.aqiBand.color : root.ink
        }
      }
    }
  }

  Row {
    x: 14
    y: 284
    width: root.width - 28

    Repeater {
      model: Weather.days

      delegate: Item {
        id: weekday
        required property var modelData
        required property int index
        readonly property bool mine: index === root.day

        width: parent.width / Math.max(1, Weather.days.length)
        height: 66
        opacity: mine ? 1 : dayArea.containsMouse ? 0.95 : 0.72

        Words {
          id: dayName
          anchors.horizontalCenter: parent.horizontalCenter
          text: weekday.modelData.label
          font.bold: weekday.mine
          font.pixelSize: Theme.smallSize + 1
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          y: 18
          renderType: Theme.textRender
          font.family: Theme.iconFamily
          font.pixelSize: 20
          text: Weather.glyphForWmo(weekday.modelData.code)
          color: weekday.mine ? root.hot : root.ink
        }
        Words {
          anchors.horizontalCenter: parent.horizontalCenter
          y: 44
          text: weekday.modelData.hiC + "° " + weekday.modelData.loC + "°"
          font.pixelSize: Theme.smallSize + 1
        }

        MouseArea {
          id: dayArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.day = weekday.index;
            root.picked = -1;
          }
        }
      }
    }
  }
}
