// PanelTitle.qml — a heading in a panel: small spaced capitals, or in the Dynamic
// island plain words, as in its control center.
import QtQuick
import qs

Text {
  renderType: Theme.textRender
  font.family: Theme.textFamily
  font.features: Theme.tabular
  font.pixelSize: Skin.island ? 13 : Theme.smallSize
  font.weight: Skin.island ? Font.DemiBold : Font.Bold
  font.letterSpacing: Skin.island ? 0 : 1
  font.capitalization: Skin.island ? Font.MixedCase : Font.AllUppercase
  color: Skin.island ? Theme.fg : Theme.fgDim
}
