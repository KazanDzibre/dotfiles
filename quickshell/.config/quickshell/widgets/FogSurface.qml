// FogSurface.qml — the Mist skin's ground: a patch of fog in the wallpaper's
// own dark colour, dense behind the content and thinning out to nothing, with
// no edge or border anywhere.
//
// Declare it inside the surface it backs (it fills it and sits underneath), or
// beside it with `anchors.fill: thatSurface` where that surface clips. It only
// draws while Mist is on. The compositor's blur starts where the fog is
// at full density (theme-sync's fog_alpha, just under Theme.fog's own), so the
// blur's hard edge doesn't show. Change the two together.
import QtQuick
import QtQuick.Effects
import qs

RectangularShadow {
  // How far the fog reaches past the surface before it's gone.
  property real reach: 72

  anchors.fill: parent
  z: -1
  visible: Skin.mist
  radius: 26
  // The falloff is centred on the (spread) edge, so this keeps the whole
  // surface at full density and puts all of the fade outside it.
  spread: reach * 0.6
  blur: reach
  color: Theme.fog
}
