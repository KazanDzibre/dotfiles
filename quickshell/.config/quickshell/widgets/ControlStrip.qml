// ControlStrip.qml — the Dynamic island's control center: a low strip of dials.
// It opens with all of them shut. Click one and its pane slides open beside it,
// the strip growing to make room; click it again and it folds back:
//
//   Sound    volume, now playing
//   Screen   brightness, warmth
//   Links    Wi-Fi, Bluetooth
//   Focus    keep awake, do not disturb, night light
//   Look     wallpaper, parallax, the clock's face, the island's colour
//   Apps     the launchers of ToolsPopup.qml
//   Power    battery, session
//
// The dials show something real: the volume, the brightness, the Wi-Fi signal,
// how many of Focus are on, where in the folder the wallpaper is, the updates
// waiting, the battery. They sweep all the way round as the strip opens, like
// the system drawer's.
//
// Scrolling over Sound or Screen turns it; right click on Sound mutes. The other
// skins have ControlCenter.qml, with the same `panelRequested`.
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs

MorphPanel {
  id: root

  cardWidth: 28 + 7 * paneShut + (pane >= 0 ? paneOpen - paneShut : 0)

  signal panelRequested(string name)

  function request(name) {
    root.panelRequested(name);
  }

  // ----------------------------------------------------------------- sources
  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var audio: sink ? sink.audio : null
  readonly property bool muted: !audio || audio.muted

  PwObjectTracker {
    objects: root.sink ? [root.sink] : []
  }

  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: battery !== null && battery.isPresent

  readonly property bool nightOn: Backlight.temperatureAvailable && Backlight.temperature < Backlight.neutralTemperature
  readonly property real warmth: (Backlight.neutralTemperature - Backlight.temperature) / (Backlight.neutralTemperature - Backlight.warmestTemperature)

  function setWarmth(v) {
    Backlight.setTemperature(Math.round(Backlight.neutralTemperature - Math.max(0, Math.min(1, v)) * (Backlight.neutralTemperature - Backlight.warmestTemperature)));
  }

  function hours(seconds) {
    if (!seconds || seconds <= 0)
      return "";
    const h = Math.floor(seconds / 3600);
    const m = Math.round((seconds % 3600) / 60);
    return h > 0 ? h + " h " + m + " min" : m + " min";
  }

  // The next few wallpapers in the folder, under the current one.
  readonly property var upNext: {
    const n = Wallpaper.count;
    if (n < 2)
      return [];
    const start = Math.max(0, Wallpaper.currentIndex);
    const out = [];
    for (let i = 1; i <= Math.min(5, n - 1); i++)
      out.push(Wallpaper.files[(start + i) % n]);
    return out;
  }

  function charge(v) {
    return !Moments.charging && Moments.batteryPercent <= 20 ? Ticks.hot : Ticks.green;
  }

  // ------------------------------------------------------------------- panes
  // All even, so that the card, which is centred, lands on whole pixels.
  readonly property int paneShut: 74
  readonly property int roomWidth: 208
  readonly property int paneOpen: paneShut + 6 + roomWidth + 6

  // The open one, or -1.
  property int pane: -1
  // Set while the strip is shut, so that it opens settled.
  property bool still: false

  // Always opens with every pane shut, except when returning from a detail panel.
  Connections {
    target: root
    function onOpenedChanged() {
      session.armed = "";
      session.hovered = "";
      again.armed = false;
      if (root.opened && (!root.useStart || root.takingOver)) {
        root.still = true;
        root.pane = -1;
        root.still = false;
      }
    }
  }

  // -------------------------------------------------------------- components
  component Label: Text {
    renderType: Theme.textRender
    font.family: Theme.textFamily
    font.features: Theme.tabular
    font.pixelSize: 12
    font.weight: Font.DemiBold
    color: Theme.fg
    elide: Text.ElideRight
  }

  component Glyph: GlyphSwap {
    font.pixelSize: 20
  }

  // A dial with its name, and the controls that slide out beside it.
  component Pane: Item {
    id: pane

    property int index
    property string name
    property real value: 0
    property string number: ""
    property string glyph: ""
    property var tint: Ticks.plain
    property alias spacing: room.spacing
    default property alias content: room.data
    signal turned(real by)
    signal rightClicked

    readonly property bool current: root.pane === index
    // 0 shut, 1 open. On the card's own curve (MorphPanel.qml), so that the
    // strip is exactly as wide as the card all the way.
    property real share: current ? 1 : 0
    Behavior on share {
      enabled: !root.still
      NumberAnimation {
        duration: root.morphMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.shapeCurve
      }
    }

    width: root.paneShut + (root.paneOpen - root.paneShut) * share
    height: strip.height
    clip: true

    MouseArea {
      id: dialArea
      width: root.paneShut
      height: parent.height
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: event => {
        if (event.button === Qt.RightButton) {
          pane.rightClicked();
        } else if (pane.current) {
          root.pane = -1;
        } else {
          root.pane = pane.index;
          again.arm(dialArea.mapToItem(null, event.x, event.y));
        }
      }
      onWheel: wheel => pane.turned(wheel.angleDelta.y > 0 ? 0.02 : -0.02)
    }

    TickDial {
      x: Math.round((root.paneShut - width) / 2)
      y: 18
      out: root.opened
      value: pane.value
      number: pane.number
      glyph: pane.glyph
      tint: pane.tint
      delay: 150 + pane.index * 60
      ink: pane.current || dialArea.containsMouse || pane.number !== "" ? Theme.fg : Theme.fgDim
    }
    Label {
      width: root.paneShut
      y: 92
      horizontalAlignment: Text.AlignHCenter
      text: pane.name
      color: pane.current || dialArea.containsMouse ? Theme.fg : Theme.fgDim
    }

    Column {
      id: room
      x: root.paneShut + 6
      width: root.roomWidth
      anchors.verticalCenter: parent.verticalCenter
      spacing: 8
      visible: opacity > 0.01
      enabled: pane.current
      opacity: pane.current ? 1 : 0
      transform: Translate {
        x: 14 * (1 - Math.min(1, pane.share))
      }

      Behavior on opacity {
        enabled: !root.still
        SequentialAnimation {
          PauseAnimation {
            duration: pane.current ? 110 : 0
          }
          NumberAnimation {
            duration: pane.current ? 260 : 110
            easing.type: Easing.OutQuad
          }
        }
      }
    }
  }

  component Chevron: Glyph {
    id: chevron
    signal clicked

    text: Icons.chevronRight
    font.pixelSize: 18
    color: chevronArea.containsMouse ? Theme.accent : Theme.fgDim

    MouseArea {
      id: chevronArea
      anchors.fill: parent
      anchors.margins: -6
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: chevron.clicked()
    }
  }

  // A level as a ruler of ticks. The name mutes, where that means anything; the
  // chevron opens the panel.
  component Ruler: Item {
    id: ruler

    property string name
    property string glyph
    property real value: 0
    property var tint: Ticks.plain
    property string detail: ""
    signal moved(real v)
    signal nameClicked

    width: root.roomWidth
    height: 54

    Row {
      height: 18
      spacing: 7
      opacity: ruler.enabled ? 1 : 0.5

      Glyph {
        anchors.verticalCenter: parent.verticalCenter
        text: ruler.glyph
        font.pixelSize: 16
      }
      Label {
        anchors.verticalCenter: parent.verticalCenter
        text: ruler.name
      }
    }
    MouseArea {
      width: parent.width - 30
      height: 18
      onClicked: ruler.nameClicked()
    }
    Chevron {
      visible: ruler.detail !== ""
      anchors.right: parent.right
      onClicked: root.request(ruler.detail)
    }

    TickRuler {
      y: 20
      width: parent.width
      height: 34
      value: ruler.value
      tint: ruler.tint
      onMoved: v => ruler.moved(v)
    }
  }

  // Something to switch, and where there is a panel for it, a way in. `tall` puts
  // the state under the name, for the longer ones.
  component Toggle: Item {
    id: toggle

    property bool on: false
    property string glyph
    property string name
    property string state_
    property string detail: ""
    property bool tall: false
    signal toggled

    width: root.roomWidth
    height: tall ? 46 : 38

    Glyph {
      id: toggleGlyph
      anchors.verticalCenter: parent.verticalCenter
      text: toggle.glyph
      filled: toggle.on
      color: toggle.on ? Theme.accent : toggleArea.containsMouse ? Theme.fg : Theme.fgDim
      scale: toggleArea.pressed ? 0.8 : 1

      Behavior on scale {
        SpringAnimation {
          spring: 6
          damping: 0.3
          epsilon: 0.002
        }
      }
    }
    Label {
      id: toggleName
      x: 32
      y: toggle.tall ? 6 : (parent.height - height) / 2
      text: toggle.name
      font.pixelSize: 13
      color: toggle.on || toggleArea.containsMouse ? Theme.fg : Theme.fgDim
    }
    Label {
      x: toggle.tall ? 32 : toggleName.x + toggleName.width + 8
      y: toggle.tall ? 24 : (parent.height - height) / 2
      width: parent.width - x - 26
      horizontalAlignment: toggle.tall ? Text.AlignLeft : Text.AlignRight
      text: toggle.state_
      font.weight: Font.Medium
      color: Theme.fgDim
    }
    MouseArea {
      id: toggleArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: toggle.toggled()
    }
    Chevron {
      visible: toggle.detail !== ""
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      onClicked: root.request(toggle.detail)
    }
  }

  component Thumb: ClippingRectangle {
    id: thumb

    property string path
    property alias hovered: thumbArea.containsMouse
    signal clicked

    radius: 12
    color: Theme.raised
    scale: thumbArea.pressed ? 0.94 : 1

    Behavior on scale {
      NumberAnimation {
        duration: 260
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1]
      }
    }

    Image {
      anchors.fill: parent
      source: root.visible && thumb.path ? "file://" + Wallpaper.thumbFor(thumb.path) : ""
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      sourceSize.width: thumb.width * 2
      scale: thumbArea.containsMouse ? 1.08 : 1

      Behavior on scale {
        NumberAnimation {
          duration: 900
          easing.type: Easing.OutQuint
        }
      }
    }
    MouseArea {
      id: thumbArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: thumb.clicked()
    }
  }

  // A small two-line button, for Look.
  component Choice: Item {
    id: choice

    property bool on: false
    property string glyph
    property string name
    property string state_
    signal clicked

    width: root.roomWidth - 124
    height: 36

    Glyph {
      anchors.verticalCenter: parent.verticalCenter
      text: choice.glyph
      font.pixelSize: 18
      filled: choice.on
      color: choice.on ? Theme.accent : Theme.fgDim
    }
    Label {
      x: 26
      y: 3
      text: choice.name
      color: choiceArea.containsMouse ? Theme.accent : Theme.fg
    }
    Label {
      x: 26
      y: 18
      width: parent.width - x
      text: choice.state_
      font.pixelSize: 11
      font.weight: Font.Medium
      color: Theme.fgDim
    }
    MouseArea {
      id: choiceArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: choice.clicked()
    }
  }

  // --------------------------------------------------------------- the strip
  Item {
    id: strip

    // In the middle of the card, which takes a moment to grow to its new width.
    x: (root.cardWidth - 28 - width) / 2
    width: panes.width
    height: 126

    Row {
      id: panes

      Pane {
        id: sound
        index: 0
        name: "Sound"
        value: root.muted ? 0 : root.audio.volume
        number: root.audio ? Math.round(root.audio.volume * 100) : ""
        glyph: root.muted ? Icons.volMute : ""
        tint: Ticks.loud
        onTurned: by => Volume.nudge(root.sink, by)
        onRightClicked: Volume.toggleMute(root.sink)

        Ruler {
          name: root.muted ? "Muted" : "Volume"
          glyph: !root.audio || root.audio.muted ? Icons.volMute : root.audio.volume < 0.34 ? Icons.volLow : root.audio.volume < 0.67 ? Icons.volMed : Icons.volHigh
          value: root.audio ? root.audio.volume : 0
          enabled: root.audio !== null
          tint: Ticks.loud
          detail: "volume"
          onMoved: v => Volume.set(root.sink, v)
          onNameClicked: Volume.toggleMute(root.sink)
        }

        // Only while a player is around.
        Item {
          visible: Media.hasPlayer
          width: root.roomWidth
          height: 58

          ClippingRectangle {
            id: art
            width: 58
            height: 58
            radius: 12
            color: Theme.accentSoft

            Image {
              anchors.fill: parent
              source: Media.artUrl
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              sourceSize.width: 174
              sourceSize.height: 174
              mipmap: true
            }
          }
          Label {
            x: 70
            width: parent.width - x
            text: Media.title || "Nothing playing"
            font.pixelSize: 13
          }
          Label {
            x: 70
            y: 16
            width: parent.width - x
            text: Media.artist
            font.weight: Font.Medium
            color: Theme.fgDim
          }
          Row {
            x: 64
            y: 32
            spacing: 8

            Repeater {
              model: ["prev", "toggle", "next"]

              delegate: Item {
                id: key
                required property string modelData

                width: 32
                height: 26

                Glyph {
                  anchors.centerIn: parent
                  text: key.modelData === "prev" ? Icons.prev : key.modelData === "next" ? Icons.next : Media.playing ? Icons.pause : Icons.play
                  font.pixelSize: key.modelData === "toggle" ? 24 : 20
                  color: keyArea.containsMouse ? Theme.accent : Theme.fg
                  scale: keyArea.pressed ? 0.8 : 1

                  Behavior on scale {
                    NumberAnimation {
                      duration: 260
                      easing.type: Easing.BezierSpline
                      easing.bezierCurve: [0.34, 1.56, 0.64, 1, 1, 1]
                    }
                  }
                }
                MouseArea {
                  id: keyArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    const p = Media.active;
                    if (!p)
                      return;
                    if (key.modelData === "prev" && p.canGoPrevious)
                      p.previous();
                    else if (key.modelData === "next" && p.canGoNext)
                      p.next();
                    else if (key.modelData === "toggle" && p.canTogglePlaying)
                      p.togglePlaying();
                  }
                }
              }
            }
          }
        }
      }

      Pane {
        id: screenPane
        index: 1
        name: "Screen"
        value: Backlight.brightnessAvailable ? Backlight.brightness : 0
        number: Backlight.brightnessAvailable ? Math.round(Backlight.brightness * 100) : ""
        glyph: Backlight.brightnessAvailable ? "" : Icons.brightness
        tint: Ticks.light
        onTurned: by => {
          if (Backlight.brightnessAvailable)
            Backlight.setBrightness(Math.max(0, Math.min(1, Backlight.brightness + by)));
        }

        Ruler {
          name: "Brightness"
          glyph: Icons.brightness
          value: Backlight.brightness
          enabled: Backlight.brightnessAvailable
          tint: Ticks.light
          onMoved: v => Backlight.setBrightness(v)
        }
        Ruler {
          name: "Warmth"
          glyph: Icons.warmth
          value: root.warmth
          enabled: Backlight.temperatureAvailable
          tint: Ticks.glow
          onMoved: v => root.setWarmth(v)
        }
      }

      Pane {
        id: links
        index: 2
        name: "Links"
        value: Links.wifiOn ? Links.wifiSignal / 100 : 0
        glyph: Links.wifiGlyph

        Toggle {
          tall: true
          on: Links.wifiOn
          glyph: Links.wifiGlyph
          name: "Wi-Fi"
          state_: Links.wifiSummary
          detail: "wifi"
          onToggled: Links.toggleWifi()
        }
        Toggle {
          tall: true
          on: Links.btOn
          glyph: Links.btGlyph
          name: "Bluetooth"
          state_: Links.btSummary
          detail: "bluetooth"
          onToggled: Links.toggleBluetooth()
        }
      }

      Pane {
        id: focus
        index: 3
        name: "Focus"
        spacing: 0
        value: ((IdleInhibit.enabled ? 1 : 0) + (Notifications.doNotDisturb ? 1 : 0) + (root.nightOn ? 1 : 0)) / 3
        glyph: Notifications.doNotDisturb ? Icons.bellOff : Icons.bell

        Toggle {
          on: IdleInhibit.enabled
          glyph: IdleInhibit.enabled ? Icons.coffee : Icons.coffeeOff
          name: "Keep awake"
          state_: IdleInhibit.enabled ? "On" : "Off"
          onToggled: IdleInhibit.toggle()
        }
        Toggle {
          on: Notifications.doNotDisturb
          glyph: Notifications.doNotDisturb ? Icons.bellOff : Icons.bell
          name: "Do not disturb"
          state_: Notifications.doNotDisturb ? "On" : Notifications.count > 0 ? Notifications.count + " new" : "Off"
          detail: "notifications"
          onToggled: Notifications.doNotDisturb = !Notifications.doNotDisturb
        }
        Toggle {
          on: root.nightOn
          glyph: Icons.warmth
          name: "Night light"
          state_: !Backlight.temperatureAvailable ? "Needs hyprsunset" : root.nightOn ? Backlight.temperature + " K" : "Off"
          onToggled: {
            if (Backlight.temperatureAvailable)
              Backlight.setTemperature(root.nightOn ? Backlight.neutralTemperature : 4500);
          }
        }
      }

      Pane {
        id: look
        index: 4
        name: "Look"
        value: Wallpaper.count > 0 ? (Wallpaper.currentIndex + 1) / Wallpaper.count : 0
        glyph: Icons.wallpaper

        Item {
          width: root.roomWidth
          height: 76

          // The current wallpaper; click for the full picker.
          Thumb {
            id: currentWall
            width: 114
            height: 76
            path: Wallpaper.current
            onClicked: root.request("wallpaper")

            Rectangle {
              x: 6
              y: 6
              width: changeLabel.implicitWidth + 16
              height: 20
              radius: 10
              color: currentWall.hovered ? Qt.rgba(0, 0, 0, 0.8) : Qt.rgba(0, 0, 0, 0.55)

              Label {
                id: changeLabel
                anchors.centerIn: parent
                text: "Change"
                font.pixelSize: 11
                color: "white"
              }
            }

            // The wallpaper sliding with the workspaces.
            Rectangle {
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.margins: 6
              width: parallaxLabel.implicitWidth + 16
              height: 20
              radius: 10
              color: Wallpaper.parallax ? Theme.accent : parallaxArea.containsMouse ? Qt.rgba(0, 0, 0, 0.8) : Qt.rgba(0, 0, 0, 0.55)

              Label {
                id: parallaxLabel
                anchors.centerIn: parent
                text: "Parallax"
                font.pixelSize: 11
                color: Wallpaper.parallax ? Theme.base : "white"
              }
              MouseArea {
                id: parallaxArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Wallpaper.setParallax(!Wallpaper.parallax)
              }
            }
          }

          Choice {
            x: 124
            on: ClockStyle.retro
            glyph: Icons.timer
            name: "Clock"
            state_: ClockStyle.name
            onClicked: ClockStyle.next()
          }
          Choice {
            x: 124
            y: 40
            on: Skin.creamy
            glyph: Icons.palette
            name: "Island"
            state_: Skin.creamy ? "Cream" : "Black"
            onClicked: Skin.setIslandColor(Skin.creamy ? "black" : "cream")
          }
        }

        // Applied straight from here, with the middle-out reveal.
        Row {
          spacing: 6

          Repeater {
            model: root.upNext

            delegate: Thumb {
              required property string modelData

              width: (root.roomWidth - 24) / 5
              height: 36
              radius: 9
              path: modelData
              onClicked: {
                root.close();
                Wallpaper.apply(modelData);
              }
            }
          }
        }
      }

      Pane {
        id: apps
        index: 5
        name: "Apps"
        // Updates waiting, the dial full at fifty.
        value: Updates.count / 50
        glyph: Icons.dashboard

        Grid {
          columns: 3
          columnSpacing: 0
          rowSpacing: 2

          Repeater {
            model: tools.entries

            delegate: Item {
              id: app
              required property var modelData
              required property int index
              readonly property int badge: modelData.badge ?? 0

              // Dashboard, Screenshot and Clipboard are the long ones.
              width: [65, 79, 64][index % 3]
              height: 29

              Label {
                id: appName
                anchors.verticalCenter: parent.verticalCenter
                text: app.modelData.label
                color: appArea.containsMouse || (app.modelData.lit ?? false) ? Theme.accent : Theme.fg
                scale: appArea.pressed ? 0.94 : 1
                transformOrigin: Item.Left
              }
              Label {
                visible: app.badge > 0
                anchors.left: appName.right
                anchors.leftMargin: 2
                y: 3
                text: app.badge > 99 ? "99+" : app.badge
                font.pixelSize: 10
                color: Theme.accent
              }
              MouseArea {
                id: appArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: event => tools.run(app.modelData.id, event.button)
              }
            }
          }
        }
      }

      Pane {
        id: power
        index: 6
        name: "Power"
        value: root.hasBattery ? Moments.batteryPercent / 100 : 0
        number: root.hasBattery ? Moments.batteryPercent : ""
        glyph: root.hasBattery ? "" : Icons.power
        tint: root.charge

        Label {
          width: root.roomWidth
          horizontalAlignment: Text.AlignHCenter
          font.weight: Font.Medium
          color: session.armed || session.hovered ? Theme.crit : Theme.fgDim
          text: {
            const id = session.armed || session.hovered;
            if (id)
              return "Hold to " + SessionActions.actions.find(a => a.id === id).label.toLowerCase();
            if (!root.hasBattery)
              return Time.longDate;
            if (Moments.charging) {
              const full = root.hours(root.battery.timeToFull);
              return full ? "Full in " + full : "Charging";
            }
            const left = root.hours(root.battery.timeToEmpty);
            return left ? left + " left" : "On battery";
          }
        }

        Grid {
          id: session

          // The button being held down, and the one the pointer is over, of those
          // that have to be held.
          property string armed: ""
          property string hovered: ""

          function trigger(action) {
            session.armed = "";
            root.close();
            SessionActions.run(action);
          }

          columns: 3

          Repeater {
            model: SessionActions.actions

            delegate: Item {
              id: act

              required property var modelData
              readonly property bool confirm: modelData.confirm
              // 0..1 while held; drains back when let go early.
              property real held: 0

              width: root.roomWidth / 3
              height: 49

              // The ring that closes as you hold.
              Shape {
                x: (parent.width - width) / 2
                width: 32
                height: 32
                visible: act.held > 0.001
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                  strokeWidth: 2.4
                  strokeColor: Theme.crit
                  fillColor: "transparent"
                  capStyle: ShapePath.RoundCap

                  PathAngleArc {
                    centerX: 16
                    centerY: 16
                    radiusX: 14
                    radiusY: 14
                    startAngle: -90
                    sweepAngle: 360 * act.held
                  }
                }
              }

              NumberAnimation {
                id: holdFill
                target: act
                property: "held"
                to: 1
                onFinished: {
                  if (act.held >= 1) {
                    act.held = 0;
                    session.trigger(act.modelData);
                  }
                }
              }
              NumberAnimation {
                id: holdDrain
                target: act
                property: "held"
                to: 0
                duration: 260
                easing.type: Easing.OutQuad
              }

              Glyph {
                x: (parent.width - width) / 2
                y: (32 - height) / 2
                text: act.modelData.glyph
                font.pixelSize: 19
                color: actName.color
                scale: actArea.pressed ? 0.88 : 1

                Behavior on scale {
                  NumberAnimation {
                    duration: 200
                    easing.type: Easing.OutCubic
                  }
                }
              }
              Label {
                id: actName
                y: 32
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: act.modelData.label
                font.pixelSize: 11
                color: !actArea.containsMouse ? Theme.fg : act.confirm ? Theme.crit : Theme.accent
              }

              MouseArea {
                id: actArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                function letGo() {
                  if (session.armed !== act.modelData.id)
                    return;
                  holdFill.stop();
                  session.armed = "";
                  holdDrain.restart();
                }

                onContainsMouseChanged: {
                  if (containsMouse && act.confirm)
                    session.hovered = act.modelData.id;
                  else if (session.hovered === act.modelData.id)
                    session.hovered = "";
                  // Sliding off while holding cancels it.
                  if (!containsMouse)
                    letGo();
                }
                onPressed: {
                  if (!act.confirm)
                    return;
                  session.armed = act.modelData.id;
                  holdDrain.stop();
                  holdFill.from = act.held;
                  holdFill.duration = SessionActions.holdMs * (1 - act.held);
                  holdFill.start();
                }
                onReleased: letGo()
                onCanceled: letGo()
                onClicked: {
                  if (!act.confirm)
                    session.trigger(act.modelData);
                }
              }
            }
          }
        }
      }
    }

    // Opening a pane moves its dial out from under the pointer. Until the
    // pointer moves, clicking again still means the same dial: shut it.
    MouseArea {
      id: again

      property bool armed: false
      property point from

      function arm(at) {
        again.from = at;
        again.armed = true;
      }

      anchors.fill: parent
      enabled: armed
      visible: armed
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onPositionChanged: mouse => {
        const at = again.mapToItem(null, mouse.x, mouse.y);
        if (Math.abs(at.x - from.x) + Math.abs(at.y - from.y) > 4)
          again.armed = false;
      }
      onClicked: {
        again.armed = false;
        root.pane = -1;
      }
    }
  }

  ToolActions {
    id: tools
    onDismiss: root.close()
    onPanelRequested: name => root.request(name)
  }
}
