// SystemDrawer.qml — a little drawer in the screen's top right corner. Shut, only
// a grip line shows. Push the pointer into the corner and it shoots out to the
// left with CPU, RAM, TEMP, FAN, DISK and NET as dials; they sweep all the way
// round as they appear, then drop back to their value, like a car's when you
// turn the key.
//
// Each skin makes it of its own stuff: the Dynamic island's black, with an edge
// that shows, as tall as the island; Glass a pill of glass; Neon a cut slab;
// on Mist and Cream the dials lie on the bar's own mist and paper, which Bar.qml
// stretches to `taken`. Outside the island skin the bar's right-hand group makes
// way for it.
//
// The grip turns orange, then red, while the processor is flat out or hot.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs
import qs.widgets

Item {
  id: root

  // How far the island reaches right of the screen's centre: the drawer stops
  // short of it.
  property real islandReach: 260
  // One of the bar's panels is out, and the corner is taken.
  property bool blocked: false
  // Room it takes at the right of the bar, while it is out.
  readonly property real taken: k > 0.01 ? drawer.width : 0
  readonly property bool moving: open || k > 0

  // Glass and Neon: a pill of its own, off the screen's edge.
  readonly property bool pill: !Skin.island && !Skin.mist && !Skin.cream
  readonly property color ink: Skin.island && !Skin.creamy ? "#f4efe2" : Theme.fg
  readonly property color dim: Skin.island && !Skin.creamy ? "#b9b3a5" : Skin.mist ? Theme.fg : Theme.fgDim
  readonly property bool pale: Skin.creamy || Theme.isLight

  // The screen's.
  property real screenWidth: 1280

  width: 430
  height: Theme.barHeight

  // Shut, it is easier to hit than to see; but beside the bar's buttons only the
  // very edge will do.
  readonly property real reach: Math.max(Skin.island ? 30 : 4, drawer.width)
  readonly property real tall: Skin.island ? Theme.creamTab : Theme.barHeight

  // ------------------------------------------------------------------ values
  readonly property real hotness: {
    const last = SysInfo.cpuHistory.slice(-3);
    const cpu = last.length < 3 ? 0 : (last[0] + last[1] + last[2]) / 3;
    return Math.max(cpu, root.heatOf(SysInfo.cpuTemp));
  }

  function heatOf(temp) {
    return Math.max(0, Math.min(1, (temp - 30) / 70));
  }

  // Traffic spans everything from a trickle to a gigabit, so its dial is
  // logarithmic: half way is about 1 MB/s, full about 50.
  function netShare(rate) {
    return Math.min(1, Math.log(1 + rate / 20000) / Math.log(1 + 50000000 / 20000));
  }

  function megabytes(rate) {
    const mb = rate / 1000000;
    return mb < 9.95 ? mb.toFixed(1) : String(Math.round(mb));
  }

  function percent(v) {
    return String(Math.round(v * 100));
  }

  // In reading order; `label` is how much room the name takes. A machine without
  // the sensor doesn't get the dial.
  readonly property var dials: [
    {
      name: "CPU",
      label: 25,
      there: true
    },
    {
      name: "RAM",
      label: 27,
      there: true
    },
    {
      name: "TEMP",
      label: 31,
      there: SysInfo.cpuTemp > 0
    },
    {
      name: "FAN",
      label: 24,
      there: SysInfo.hasFans
    },
    {
      name: "DISK",
      label: 28,
      there: true
    },
    {
      name: "NET",
      label: 24,
      there: true
    }
  ].filter(d => d.there)

  readonly property int dialSize: 27
  readonly property int between: 6
  readonly property int endRight: pill ? 13 : 9
  readonly property int endLeft: pill ? 10 : 11

  function widthOf(n) {
    let w = root.endLeft + root.endRight + (n - 1) * root.between;
    for (let i = 0; i < n; i++)
      w += root.dials[i].label + root.dialSize;
    return w;
  }

  // As many as fit beside the island. While it is out none are taken away from
  // under the pointer, but they come back once the island makes room.
  property int shownCount: dials.length
  function fit() {
    const room = root.screenWidth / 2 - root.islandReach - 4;
    let n = root.dials.length;
    while (n > 3 && root.widthOf(n) > room)
      n--;
    if (!root.moving || n > root.shownCount)
      root.shownCount = Math.min(n, root.dials.length);
  }
  onDialsChanged: fit()
  onIslandReachChanged: fit()
  onScreenWidthChanged: fit()

  // ------------------------------------------------------------------ motion
  property bool open: false
  property real k: 0
  property real speed: 0

  Timer {
    id: leaving
    interval: 350
    onTriggered: root.open = false
  }

  FrameAnimation {
    running: root.visible && (root.open ? root.k !== 1 : root.k !== 0)
    onTriggered: {
      const dt = Math.min(0.033, frameTime), to = root.open ? 1 : 0;
      root.speed += ((to - root.k) * (root.open ? 170 : 210) - root.speed * (root.open ? 17 : 26)) * dt;
      const next = root.k + root.speed * dt;
      if (Math.abs(to - next) < 0.001 && Math.abs(root.speed) < 0.02) {
        root.speed = 0;
        root.k = to;
      } else {
        root.k = next;
      }
    }
  }

  function mix(a, b, t) {
    return a + (b - a) * t;
  }

  function blend(a, b, t) {
    return Qt.rgba(root.mix(a.r, b.r, t), root.mix(a.g, b.g, t), root.mix(a.b, b.b, t), 1);
  }

  // The accent up to about half, then orange, then red.
  readonly property color amber: root.pale || Skin.neon ? Theme.warn : "#f9b35e"
  readonly property color hot: root.pale || Skin.neon ? Theme.crit : "#ff5438"
  function heat(v) {
    const t = Math.max(0, Math.min(1, (v - 0.45) / 0.5));
    return t < 0.5 ? root.blend(Theme.accent, root.amber, Math.max(0, Math.min(1, t * 2 - 0.3))) : root.blend(root.amber, root.hot, t * 2 - 1);
  }

  // ------------------------------------------------------------------ drawer
  CreamTab {
    id: tab
    visible: Skin.island
    anchors.right: parent.right
    width: drawer.width
    height: Theme.creamTab
    flushRight: true
    fillet: Skin.islandBorder ? 0 : Math.min(12, 5 + width * 0.2)
  }

  // With the island's border on, the drawer wears it too: the island's own rims,
  // their far side off the screen.
  DynamicIsland.TabRim {
    visible: Skin.island && Skin.islandBorder && !Skin.creamy
    x: tab.x
    width: tab.width + 40
    height: tab.height
    r: tab.r
    trail: root.mix(36, 110, Math.min(1, root.k))
  }
  DynamicIsland.PaperRim {
    visible: Skin.island && Skin.islandBorder && Skin.creamy
    x: Math.round(tab.x)
    width: Math.round(tab.width) + 40
    height: tab.height
    r: tab.r
    trail: root.mix(50, 150, Math.min(1, root.k))
  }

  Item {
    id: slab
    visible: root.pill && opacity > 0.01
    opacity: Math.min(1, root.k * 5)
    x: root.width - drawer.width
    y: 1
    width: Math.max(1, drawer.width - Theme.margin)
    height: Theme.barHeight - 2

    Rectangle {
      anchors.fill: parent
      visible: !Skin.neon
      radius: Math.min(width, height) / 2
      color: Theme.island
      border.width: 1
      border.color: Theme.isLight ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(1, 1, 1, 0.18)

      GlassSheen {
        radius: parent.radius
      }
    }

    Repeater {
      model: Skin.neon && slab.width > 24 ? [[4, 0.05], [2, 0.13], [1, 0.22], [0, 0.6]] : []
      delegate: CutShape {
        required property var modelData
        cut: 8
        grow: modelData[0]
        fill: modelData[0] === 0 ? Theme.island : "transparent"
        stroke: Qt.rgba(Theme.neonInfo.r, Theme.neonInfo.g, Theme.neonInfo.b, modelData[1])
      }
    }
  }

  Item {
    id: drawer
    anchors.right: parent.right
    width: Skin.island ? Math.max(5, root.mix(7, root.widthOf(root.shownCount), root.k)) : Math.max(0, root.widthOf(root.shownCount) * root.k)
    height: root.tall
    clip: true

    // Mist: the same soft shadow the bar's icons have, to read on a bright sky.
    layer.enabled: Skin.mist && root.k > 0.02
    layer.effect: MultiEffect {
      shadowEnabled: true
      shadowColor: Theme.mistDeep
      shadowBlur: 0.35
      shadowVerticalOffset: 1
      shadowHorizontalOffset: 0
    }

    // Laid out from the right edge, so nothing moves while it opens.
    Row {
      anchors.right: parent.right
      anchors.rightMargin: root.endRight
      height: parent.height
      spacing: root.between
      visible: root.k > 0.02

      Repeater {
        model: root.shownCount

        delegate: Dial {
          required property int index
          readonly property var info: root.dials[index] ?? null
          name: info ? info.name : ""
          labelWidth: info ? info.label : 0
          value: {
            switch (name) {
            case "CPU":
              return SysInfo.cpu;
            case "RAM":
              return SysInfo.memory;
            case "TEMP":
              return root.heatOf(SysInfo.cpuTemp);
            case "FAN":
              return SysInfo.fan;
            case "DISK":
              return SysInfo.disk;
            case "NET":
              return root.netShare(SysInfo.netRate);
            }
            return 0;
          }
          number: name === "TEMP" ? Math.round(SysInfo.cpuTemp) + "°" : name === "NET" ? root.megabytes(SysInfo.netRate) : root.percent(value)
          // How far the drawer's edge has come past it.
          seen: Math.max(0, Math.min(1, (drawer.width - 8 - (parent.width + root.endRight - x - width)) / (root.dialSize + 14)))
        }
      }
    }
  }

  // The grip.
  Rectangle {
    x: root.width - width - (Skin.island ? 2.5 : 1)
    y: 11
    width: Skin.island ? 1.5 : 2
    height: 12
    radius: Theme.corner(width / 2)
    opacity: 1 - Math.min(1, root.k * 5)
    visible: opacity > 0
    color: root.hotness > 0.8 ? root.heat(root.hotness) : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, Skin.island ? 0.42 : 0.6)
    Behavior on color {
      ColorAnimation {
        duration: 600
      }
    }
  }

  MouseArea {
    anchors.right: parent.right
    width: root.reach
    height: root.tall
    enabled: !root.blocked || root.moving
    hoverEnabled: true
    // Takes the clicks too, or they would reach the buttons it lies over.
    acceptedButtons: Qt.AllButtons
    onContainsMouseChanged: {
      if (containsMouse) {
        leaving.stop();
        root.fit();
        root.open = true;
      } else {
        leaving.restart();
      }
    }
  }

  // -------------------------------------------------------------------- dial
  component Dial: Item {
    id: dial

    property string name: ""
    property int labelWidth: 0
    property string number: ""
    property real value: 0
    property real seen: 0

    // Where the marker is, 0..1 along the ticks.
    property real at: 0
    readonly property bool out: seen > 0.5
    readonly property int ticks: 31
    readonly property int tip: Math.round(at * (ticks - 1))

    width: labelWidth + root.dialSize
    height: parent ? parent.height : 0
    opacity: Math.min(1, seen * 1.6)

    onOutChanged: {
      settle.stop();
      if (out) {
        sweep.restart();
      } else {
        sweep.stop();
        at = 0;
      }
    }
    onValueChanged: {
      if (out && !sweep.running)
        settleNow();
    }
    // Told where to go rather than bound: a binding may still hold the previous
    // reading when this runs.
    function settleNow() {
      settle.stop();
      settle.to = value;
      settle.start();
    }

    SequentialAnimation {
      id: sweep
      NumberAnimation {
        target: dial
        property: "at"
        from: 0
        to: 1
        duration: 320
        easing.type: Easing.InOutQuad
      }
      NumberAnimation {
        target: dial
        property: "at"
        to: dial.value
        duration: 530
        easing.type: Easing.InOutQuad
      }
      // A reading that came in meanwhile.
      onFinished: dial.settleNow()
    }
    NumberAnimation {
      id: settle
      target: dial
      property: "at"
      duration: 600
      easing.type: Easing.OutCubic
    }

    Text {
      renderType: Theme.textRender
      anchors.verticalCenter: parent.verticalCenter
      x: dial.labelWidth - width - 3
      text: dial.name
      font.family: Theme.textFamily
      font.pixelSize: 10
      font.weight: Font.DemiBold
      color: root.dim
    }

    Item {
      id: face
      x: dial.labelWidth
      width: root.dialSize
      height: parent.height
      readonly property real cx: width / 2
      readonly property real cy: root.tall / 2 + (Skin.island ? 0.5 : 0)

      // The marker's glow.
      Shape {
        id: glow
        readonly property real angle: Math.PI * (0.75 + 1.5 * dial.at)
        readonly property color tint: root.heat(dial.at)
        x: face.cx + Math.cos(angle) * 11.5 - 6
        y: face.cy + Math.sin(angle) * 11.5 - 6
        width: 12
        height: 12
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeWidth: -1
          fillGradient: RadialGradient {
            centerX: 6
            centerY: 6
            focalX: 6
            focalY: 6
            centerRadius: 6
            GradientStop {
              position: 0
              color: Qt.rgba(glow.tint.r, glow.tint.g, glow.tint.b, 0.55)
            }
            GradientStop {
              position: 1
              color: Qt.rgba(glow.tint.r, glow.tint.g, glow.tint.b, 0)
            }
          }
          PathAngleArc {
            centerX: 6
            centerY: 6
            radiusX: 6
            radiusY: 6
            startAngle: 0
            sweepAngle: 360
          }
        }
      }

      Repeater {
        model: dial.ticks

        delegate: Item {
          id: tick
          required property int index
          readonly property bool lit: index <= dial.tip && dial.at > 0.005
          readonly property bool head: index === dial.tip && dial.at > 0.005
          readonly property color tint: root.heat(index / (dial.ticks - 1))

          x: face.cx
          y: face.cy
          rotation: 135 + 270 * index / (dial.ticks - 1)
          transformOrigin: Item.TopLeft

          Rectangle {
            x: tick.head ? 9.2 : 10
            y: -height / 2
            width: tick.head ? 4.8 : 3
            height: tick.head ? 1.7 : 1.15
            antialiasing: true
            color: tick.head ? (root.pale ? root.ink : "white") : tick.lit ? Qt.rgba(tick.tint.r, tick.tint.g, tick.tint.b, 0.55 + 0.45 * tick.index / Math.max(1, dial.tip)) : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.pale ? 0.26 : 0.2)
          }
        }
      }

      Text {
        renderType: Theme.textRender
        x: face.cx - width / 2 + (dial.number.endsWith("°") ? 0.8 : 0)
        y: face.cy - height / 2
        text: dial.number
        font.family: Theme.textFamily
        font.features: Theme.tabular
        font.pixelSize: dial.number.length > 2 ? 9 : 10
        font.weight: Font.DemiBold
        color: root.ink
      }
    }
  }
}
