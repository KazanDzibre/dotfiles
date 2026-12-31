// SoundStrip.qml — the Dynamic island's sound panel, in the manner of its control
// center (ControlStrip.qml): the output, the microphone and every app making
// sound as a dial each, and beside them what to play through.
//
// Drag a dial, up or to the right for louder, or scroll over it; click to mute.
// The lit ticks of an output or an app grow with what is coming out of it.
// The apps and outputs come from Mixer.qml, as for the sound drops. The other
// skins have VolumePopup.qml.
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import qs

MorphPanel {
  id: root

  readonly property int bigWidth: 124
  readonly property int smallWidth: 90
  readonly property int listWidth: 226
  readonly property int shownApps: Math.min(3, Mixer.apps.length)

  cardWidth: 28 + bigWidth + smallWidth * (1 + shownApps) + 18 + listWidth

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource

  // Everything to play through: what is there, then the paired headphones and
  // speakers that are not connected yet. Without pactl to say what is plugged in,
  // every output counts as there.
  readonly property var ready: Mixer.plugged.length > 0 ? Mixer.sinks.filter(n => Mixer.plugged.includes(n.name)) : Mixer.sinks
  readonly property var asleep: !Links.btOn || !Bluetooth.devices ? [] : Array.from(Bluetooth.devices.values).filter(d => (d.paired || d.bonded) && (d.icon ?? "").startsWith("audio") && !root.sinkOf(d.address))
  readonly property var choices: ready.map(n => ({
        id: n.name,
        label: Mixer.outputLabel(n),
        glyph: Mixer.outputGlyph(n),
        note: root.sink?.name === n.name ? "In use" : "",
        current: root.sink?.name === n.name
      })).concat(asleep.map(d => ({
          id: d.address,
          label: d.deviceName || d.name || d.address,
          glyph: Icons.forBluetoothDevice(d.icon),
          note: root.waitingFor === d.address ? "Connecting…" : root.failed === d.address ? "Not reachable" : "Connect",
          current: false
        })))
  readonly property int unplugged: Mixer.sinks.length - ready.length

  // Headphones on their way: once their output appears, it is the one to use.
  property string waitingFor: ""
  property string failed: ""

  function sinkOf(address) {
    return Mixer.sinks.find(n => n.name.startsWith("bluez") && n.name.includes(address.replace(/:/g, "_"))) ?? null;
  }

  function choose(id) {
    root.failed = "";
    const node = Mixer.sinks.find(n => n.name === id);
    if (node) {
      root.waitingFor = "";
      Pipewire.preferredDefaultAudioSink = node;
      return;
    }
    const device = root.asleep.find(d => d.address === id);
    if (!device || root.waitingFor === id)
      return;
    root.waitingFor = id;
    giveUp.restart();
    if (!device.connected)
      device.connect();
  }

  Timer {
    id: giveUp
    interval: 15000
    onTriggered: {
      root.failed = root.waitingFor;
      root.waitingFor = "";
    }
  }

  // Outputs come and go: headphones connect, a cable goes in.
  Connections {
    target: Mixer
    function onSinksChanged() {
      if (root.opened)
        Mixer.lookUp();
      const node = root.waitingFor ? root.sinkOf(root.waitingFor) : null;
      if (node) {
        giveUp.stop();
        root.waitingFor = "";
        Pipewire.preferredDefaultAudioSink = node;
      }
    }
  }
  Timer {
    interval: 2500
    repeat: true
    running: root.opened
    onTriggered: Mixer.lookUp()
  }

  Connections {
    target: root
    function onOpenedChanged() {
      Mixer.watched = root.opened;
      if (root.opened)
        Mixer.lookUp();
    }
  }

  PwObjectTracker {
    objects: [root.sink, root.source].filter(n => n)
  }

  // --------------------------------------------------------------- loudness
  property real loudness: 0
  property var appLevels: ({})

  PwNodePeakMonitor {
    id: ear
    node: root.sink
    enabled: root.opened
  }
  // Rises at once and falls slowly. The odd reading that was never a sound (NaN,
  // 1e37) counts as silence.
  function follow(was, now) {
    const heard = now >= 0 && now <= 1.5 ? Math.sqrt(Math.min(1, now)) : 0;
    const next = Math.max(heard, was * 0.82);
    return next < 0.01 ? 0 : next;
  }
  Timer {
    interval: 50
    repeat: true
    running: root.opened
    onTriggered: {
      root.loudness = root.follow(root.loudness, ear.peak);
      if (Mixer.apps.length === 0)
        return;
      const now = Mixer.levels(), out = {};
      for (const key of Mixer.keys)
        out[key] = root.follow(root.appLevels[key] ?? 0, now[key] ?? 0);
      root.appLevels = out;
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

  component Knob: Item {
    id: knob

    property string name
    property real volume: 0
    property bool muted: false
    property string glyph: ""
    property string mutedGlyph: Icons.volMute
    property string icon: ""
    property real level: 0
    property int order: 0
    property bool big: false
    property var tint: Ticks.loud
    signal moved(real v)
    signal toggled

    height: 128
    opacity: enabled ? 1 : 0.5

    TickDial {
      id: dial
      anchors.horizontalCenter: parent.horizontalCenter
      y: knob.big ? 0 : 14
      radius: knob.big ? 43 : 32
      ticks: knob.big ? 41 : 33
      tickLength: knob.big ? 7 : 5
      reachIn: knob.big ? 7 : 5
      numberSize: knob.big ? 28 : 19
      glyphSize: knob.big ? 28 : 21
      out: root.opened
      delay: 120 + knob.order * 60
      value: knob.muted ? 0 : knob.volume
      number: Math.round(knob.volume * 100)
      glyph: knob.muted ? knob.mutedGlyph : ""
      ink: knob.muted ? Theme.fgDim : Theme.fg
      tint: knob.tint
      level: knob.muted ? 0 : knob.level
      scale: area.pressed ? 0.97 : 1

      Behavior on scale {
        NumberAnimation {
          duration: 160
          easing.type: Easing.OutCubic
        }
      }
    }

    // What it is: the app's own icon, or a glyph. In the dial's gap.
    IconImage {
      id: appIcon
      visible: knob.icon !== ""
      anchors.horizontalCenter: parent.horizontalCenter
      y: dial.y + dial.height - 15
      implicitSize: 16
      source: knob.icon
      asynchronous: true
      opacity: knob.muted ? 0.5 : 1
    }
    Text {
      renderType: Theme.textRender
      visible: knob.icon === "" && !knob.muted
      anchors.horizontalCenter: parent.horizontalCenter
      y: dial.y + dial.height - height + (knob.big ? 0 : 2)
      text: knob.glyph
      font.family: Theme.iconFamily
      font.pixelSize: knob.big ? 18 : 16
      color: Theme.fgDim
    }
    Label {
      width: parent.width - 6
      x: 3
      y: 98
      horizontalAlignment: Text.AlignHCenter
      text: knob.name
      color: area.containsMouse ? Theme.fg : Theme.fgDim
    }

    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      preventStealing: true
      cursorShape: Qt.PointingHandCursor

      property real fromX: 0
      property real fromY: 0
      property real from: 0
      property bool turning: false

      onPressed: mouse => {
        fromX = mouse.x;
        fromY = mouse.y;
        from = knob.volume;
        turning = false;
      }
      onPositionChanged: mouse => {
        if (!pressed)
          return;
        const by = mouse.x - fromX - (mouse.y - fromY);
        if (!turning && Math.abs(mouse.x - fromX) + Math.abs(mouse.y - fromY) < 5)
          return;
        turning = true;
        knob.moved(Math.max(0, Math.min(1, from + by / 160)));
      }
      onClicked: if (!turning)
        knob.toggled()
      onWheel: wheel => knob.moved(Math.max(0, Math.min(1, knob.volume + (wheel.angleDelta.y > 0 ? 0.02 : -0.02))))
    }
  }

  // ----------------------------------------------------------------- the row
  Row {
    height: 128

    Knob {
      width: root.bigWidth
      big: true
      name: "Volume"
      glyph: Icons.volHigh
      enabled: root.sink?.audio != null
      volume: root.sink?.audio?.volume ?? 0
      muted: root.sink?.audio?.muted ?? false
      level: root.loudness
      onMoved: v => Volume.set(root.sink, v)
      onToggled: Volume.toggleMute(root.sink)
    }

    Knob {
      width: root.smallWidth
      order: 1
      name: "Microphone"
      glyph: Icons.mic
      mutedGlyph: Icons.micOff
      tint: Ticks.plain
      enabled: root.source?.audio != null
      volume: root.source?.audio?.volume ?? 0
      muted: root.source?.audio?.muted ?? false
      onMoved: v => Volume.set(root.source, v)
      onToggled: Volume.toggleMute(root.source)
    }

    // More than three: swipe or drag between them.
    ListView {
      width: root.smallWidth * root.shownApps
      height: parent.height
      orientation: ListView.Horizontal
      boundsBehavior: Flickable.StopAtBounds
      clip: contentWidth > width
      model: Mixer.keys

      delegate: Knob {
        required property string modelData
        required property int index
        readonly property var app: Mixer.app(modelData)

        width: root.smallWidth
        order: 2 + index
        name: app?.name ?? ""
        icon: app ? Icons.themeIconFor(app.icon) || Icons.themeIconFor(app.key) || Icons.themeIconFor(app.name) : ""
        glyph: Icons.volHigh
        volume: Mixer.volume(modelData)
        muted: Mixer.muted(modelData)
        level: root.appLevels[modelData] ?? 0
        onMoved: v => Mixer.setVolume(modelData, v)
        onToggled: Mixer.setMuted(modelData, !muted)
      }
    }

    Item {
      width: 18
      height: 1
    }

    Column {
      width: root.listWidth
      anchors.verticalCenter: parent.verticalCenter

      Label {
        height: 24
        text: "Play through"
        font.pixelSize: 13
      }

      // More than fit: scroll.
      ListView {
        width: root.listWidth
        height: Math.min(contentHeight, 104 - (idle.visible ? 24 : 0))
        clip: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        model: root.choices.length

        delegate: Item {
          id: out
          required property int index
          readonly property var about: root.choices[index] ?? ({})
          readonly property bool current: about.current ?? false

          width: root.listWidth
          height: 26

          GlyphSwap {
            anchors.verticalCenter: parent.verticalCenter
            text: out.about.glyph ?? ""
            font.pixelSize: 17
            filled: out.current
            color: out.current ? Theme.accent : outArea.containsMouse ? Theme.fg : Theme.fgDim
          }
          Label {
            x: 27
            width: parent.width - x - outNote.width - 8
            anchors.verticalCenter: parent.verticalCenter
            text: out.about.label ?? ""
            color: out.current || outArea.containsMouse ? Theme.fg : Theme.fgDim
          }
          Label {
            id: outNote
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: out.about.note || (outArea.containsMouse ? "Use" : "")
            font.pixelSize: 11
            font.weight: Font.Medium
            color: out.current || outArea.containsMouse ? Theme.accent : Theme.fgDim
          }
          MouseArea {
            id: outArea
            anchors.fill: parent
            enabled: !out.current
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.choose(out.about.id)
          }
        }
      }

      Label {
        id: idle
        visible: root.unplugged > 0
        width: root.listWidth
        height: 24
        verticalAlignment: Text.AlignVCenter
        text: root.unplugged + " more with nothing plugged in"
        font.pixelSize: 11
        font.weight: Font.Medium
        color: Theme.fgDim
      }
    }
  }
}
