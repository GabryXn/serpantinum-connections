# Connections

Replaces the network popup of [Serpantinum](https://github.com/ilyamiro/serpantinum) with a clear list and every option of NetworkManager.

![Connections](preview.png)

- **Wi-Fi**: networks in one list, hidden networks, a choice of access point, sharing with a QR code, several adapters.
- **Enterprise Wi-Fi**: PEAP, TTLS, TLS, FAST and PWD, with certificates, private keys and a check of the server's domain.
- **VPN**: import and export WireGuard and OpenVPN files, edit WireGuard peers, sign in to other kinds of VPN.
- **Hotspot**: name, password, band and channel, with a QR code for your phone.
- **Ethernet and Bluetooth**: connect, disconnect, pair, 802.1X, speed, wake-on-LAN.
- **Every connection**: addresses, DNS, routes, MAC address, priority, firewall zone. Also bridges, bonds, VLANs and mobile broadband.
- **Everything else**: the `{…}` button in the editor lists all properties that NetworkManager knows.

## Install

```sh
serpantinum plugin install serpantinum.connections
```

Then open the network popup from the bar as usual, or **Connections** from the launcher. <kbd>Tab</kbd> and <kbd>Shift</kbd>+<kbd>Tab</kbd> switch between the pages.

It needs Serpantinum 2.8.3 or newer, NetworkManager and `python3`. It talks to NetworkManager directly and does not use `nmcli`. A hotspot also needs `dnsmasq`, and each kind of VPN except WireGuard needs its NetworkManager plugin, such as `networkmanager-openvpn`.

## Good to know

- Use either this plugin or [Wi-Fi adapters](https://github.com/ilyamiro/serpantinum-wifi-adapters), because both change the same popup. This one handles several adapters itself.
- Tabs that other plugins add to the network popup appear in the sidebar. Their additions to the old network details do not.
- If a certificate in your home folder is not accepted, turn on **Only for my user** for that connection, or move the certificate to `/etc`. Some systems do not let the Wi-Fi service read home folders.
- Certificates inside an OpenVPN file are saved to `~/.cert/nm-openvpn`. They stay there when you delete the connection.
- Commands in a WireGuard file, such as `PostUp`, are not run, because NetworkManager has no place for them.
- An exported VPN file holds your keys. Only your user can read it.

## What it changes

The popup is replaced only while the plugin is on. Turn it off to get the original back. Connections you save stay in NetworkManager and work without the plugin.

It asks for the network permission to show and change connections, and for the permission to run programs to start its helper, `nm.py`. The helper runs only while the popup is open or a connection is starting. Nothing is sent anywhere.
