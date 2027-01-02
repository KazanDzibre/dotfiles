// CreamTab.qml — the Cream skin's one shape: a tab hanging from the line across
// the top of the screen, joined to it by a small curve on each side so the two
// read as a single piece of paper. The bar's groups, the island and the panels
// all sit on one. The Dynamic island's pill hangs the same way, in that
// skin's own colour.
//
// Put its top at the screen's top edge; `height` is measured from there. It
// draws `fillet` px past its own left and right, where the joints are, unless
// that side is flush with the screen's edge.
//
// Frosted, it starts below the line rather than behind it, or the two
// see-through layers would show darker where they cross. For the same reason,
// tabs that overlap share a layered parent that carries the opacity.
import QtQuick
import QtQuick.Shapes
import qs

Shape {
  id: root

  property color fill: Skin.island ? Theme.islandBody : Theme.cream
  property real radius: 14
  // With its border on, the Dynamic island runs straight up into the screen
  // edge, with no joints.
  property real fillet: Skin.island && Skin.islandBorder ? 0 : 12
  // A hairline down the sides and round the bottom.
  property color edge: "transparent"
  // Above 0, only this much of it from the top is filled, cut off straight: what
  // shows through the rest is its body (the island terminal).
  property real hollow: 0
  property bool flushLeft: false
  property bool flushRight: false

  // Short of room (the tab is still growing out of the line), the bottom
  // corners and then the joints give way.
  readonly property real line: Theme.creamLine
  readonly property real start: Skin.frosted ? line : 0
  readonly property real room: Math.max(0, height - line)
  readonly property real r: Math.max(0, Math.min(radius, room * 0.55, width / 2))
  readonly property real f: Math.max(0, Math.min(fillet, room - r))

  visible: Skin.hanging
  preferredRendererType: Shape.CurveRenderer

  ShapePath {
    fillColor: root.fill
    strokeWidth: -1

    PathSvg {
      path: {
        const cut = root.hollow > 0 && root.hollow < root.height;
        const w = root.width, h = cut ? root.hollow : Math.max(root.height, root.line), l = root.line;
        const rl = root.flushLeft || cut ? 0 : root.r, rr = root.flushRight || cut ? 0 : root.r;
        const fl = root.flushLeft ? 0 : root.f, fr = root.flushRight ? 0 : root.f;
        // A quarter circle as a cubic; at radius 0 it is just the corner.
        const k = 0.4477;
        return `M ${-fl} ${root.start} L ${w + fr} ${root.start} L ${w + fr} ${l}` //
        + ` C ${w + fr * k} ${l} ${w} ${l + fr * k} ${w} ${l + fr}` //
        + ` L ${w} ${h - rr} C ${w} ${h - rr * k} ${w - rr * k} ${h} ${w - rr} ${h}` //
        + ` L ${rl} ${h} C ${rl * k} ${h} 0 ${h - rl * k} 0 ${h - rl}` //
        + ` L 0 ${l + fl} C 0 ${l + fl * k} ${-fl * k} ${l} ${-fl} ${l} Z`;
      }
    }
  }

  ShapePath {
    fillColor: "transparent"
    strokeColor: root.edge
    strokeWidth: root.edge.a > 0 ? 1 : -1

    PathSvg {
      path: {
        if (root.edge.a === 0)
          return "";
        const w = root.width, h = Math.max(root.height, root.line), l = root.line, r = root.r, f = root.f, k = 0.4477;
        return `M ${-f} ${l} C ${-f * k} ${l} 0 ${l + f * k} 0 ${l + f} L 0 ${h - r} C 0 ${h - r * k} ${r * k} ${h} ${r} ${h}` //
        + ` L ${w - r} ${h} C ${w - r * k} ${h} ${w} ${h - r * k} ${w} ${h - r} L ${w} ${l + f} C ${w} ${l + f * k} ${w + f * k} ${l} ${w + f} ${l}`;
      }
    }
  }
}
