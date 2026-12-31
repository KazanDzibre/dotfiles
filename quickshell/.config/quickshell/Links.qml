pragma Singleton

// Links.qml — the Wi-Fi network and Bluetooth devices in use, as the control
// centers spell them out.

import Quickshell
import Quickshell.Networking
import Quickshell.Bluetooth
import QtQuick

Singleton {
  id: root

  // ------------------------------------------------------------------- wi-fi
  readonly property bool wifiOn: Networking.wifiEnabled
  readonly property var wifiDevice: {
    const devices = Networking.devices ? Array.from(Networking.devices.values) : [];
    return devices.find(d => d.type === DeviceType.Wifi) ?? null;
  }
  readonly property var network: {
    if (!wifiDevice || !wifiDevice.networks)
      return null;
    return Array.from(wifiDevice.networks.values).find(n => n.connected) ?? null;
  }
  // Signal strength, NetworkManager's 0–100 (or 0–1 on some backends).
  readonly property int wifiSignal: {
    if (!network)
      return 0;
    const raw = network.signalStrength;
    return Math.round(raw <= 1.0 ? raw * 100 : raw);
  }
  readonly property string wifiGlyph: !wifiOn ? Icons.wifiOff : network ? Icons.wifiRamp[4] : Icons.noNetwork
  readonly property string wifiSummary: !wifiOn ? "Off" : network ? network.name + " · " + wifiSignal + "%" : "Not connected"

  function toggleWifi() {
    Networking.wifiEnabled = !Networking.wifiEnabled;
  }

  // --------------------------------------------------------------- bluetooth
  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property bool btOn: adapter ? adapter.enabled : false
  readonly property var btDevices: Bluetooth.devices ? Array.from(Bluetooth.devices.values).filter(d => d.connected) : []
  readonly property string btGlyph: !btOn ? Icons.bluetoothOff : btDevices.length > 0 ? Icons.bluetoothConnected : Icons.bluetooth
  // "Headphones · 80%" for the first connected device, battery if it reports one.
  readonly property string btSummary: {
    if (!btOn)
      return "Off";
    if (btDevices.length === 0)
      return "On";
    const d = btDevices[0];
    const name = d.name || d.deviceName || "Device";
    const extra = btDevices.length > 1 ? " +" + (btDevices.length - 1) : "";
    return d.batteryAvailable ? name + " · " + Math.round(d.battery * 100) + "%" + extra : name + extra;
  }

  function toggleBluetooth() {
    if (root.adapter)
      root.adapter.enabled = !root.adapter.enabled;
  }
}
