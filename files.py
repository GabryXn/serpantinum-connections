import ipaddress
import os
import re
import tempfile

CERTS = os.path.expanduser("~/.cert/nm-openvpn")
OPENVPN = "org.freedesktop.NetworkManager.openvpn"
VALUES = {
    "cipher": "cipher", "data-ciphers": "data-ciphers", "ncp-ciphers": "data-ciphers", "data-ciphers-fallback": "data-ciphers-fallback", "auth": "auth",
    "tun-mtu": "tunnel-mtu", "fragment": "fragment-size", "reneg-sec": "reneg-seconds", "ping": "ping", "ping-exit": "ping-exit", "ping-restart": "ping-restart",
    "connect-timeout": "connect-timeout", "tls-cipher": "tls-cipher", "remote-cert-tls": "remote-cert-tls", "ns-cert-type": "ns-cert-type", "max-routes": "max-routes",
    "keysize": "keysize", "port": "port", "rport": "port",
}
PATHS = {"ca": "ca", "cert": "cert", "key": "key", "tls-crypt": "tls-crypt", "tls-crypt-v2": "tls-crypt-v2", "tls-auth": "ta", "secret": "static-key"}
SWITCHES = {"float": "float", "remote-random": "remote-random", "remote-random-hostname": "remote-random-hostname", "tun-ipv6": "tun-ipv6", "push-peer-info": "push-peer-info", "allow-pull-fqdn": "allow-pull-fqdn"}


class Unreadable(Exception):
    pass


def store(path, text):
    path = os.path.realpath(path)
    handle, made = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".")
    try:
        with os.fdopen(handle, "w") as target:
            target.write(text)
        os.replace(made, path)
    except OSError:
        os.unlink(made)
        raise


def unused(name):
    base = re.sub(r"[^\w.-]", "_", name)
    taken = os.listdir(CERTS)
    names = [base] + [f"{base}-{count}" for count in range(2, len(taken) + 3)]
    return next(name for name in names if not any(entry == f"{name}-{kind}.pem" for entry in taken for kind in PATHS.values()))


def read(path):
    if not os.path.isfile(path) or os.path.getsize(path) > 1 << 20:
        raise Unreadable("size")
    with open(path, encoding="utf-8", errors="replace") as source:
        text = source.read().lstrip("\ufeff")
    name = os.path.splitext(os.path.basename(path))[0]
    if re.search(r"^\s*\[Interface\]", text, re.M | re.I):
        return wireguard(name, text)
    if re.search(r"^\s*(remote|client|dev|<connection>)(\s|$)", text, re.M):
        return openvpn(name, text, os.path.dirname(os.path.abspath(path)))
    raise Unreadable("format")


def networks(text):
    for part in text.split(","):
        if part.strip():
            try:
                yield ipaddress.ip_interface(part.strip())
            except ValueError:
                raise Unreadable(part.strip())


def number(text):
    try:
        return int(text, 0)
    except ValueError:
        raise Unreadable(text)


def wireguard(name, text):
    interface = {}
    peers = []
    current = interface
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if re.fullmatch(r"\[peer\]", line, re.I):
            current = {}
            peers.append(current)
        elif re.fullmatch(r"\[interface\]", line, re.I):
            current = interface
        elif "=" in line:
            key, value = (part.strip() for part in line.split("=", 1))
            key = key.lower()
            current[key] = current[key] + "," + value if key in current and key in ("address", "dns", "allowedips") else value
    if "privatekey" not in interface:
        raise Unreadable("PrivateKey")
    device = re.sub(r"[^A-Za-z0-9_=+.-]", "", name)[:15] or "wg0"
    changes = {
        "connection.id": name, "connection.type": "wireguard", "connection.interface-name": device, "connection.autoconnect": False,
        "wireguard.private-key": interface["privatekey"],
    }
    for key, target in (("listenport", "listen-port"), ("mtu", "mtu")):
        if key in interface:
            changes["wireguard." + target] = number(interface[key])
    if interface.get("fwmark", "off") != "off":
        changes["wireguard.fwmark"] = number(interface["fwmark"])
    rows = {4: [], 6: []}
    for address in networks(interface.get("address", "")):
        rows[address.version].append({"address": str(address.ip), "prefix": address.network.prefixlen})
    servers = {4: [], 6: []}
    search = []
    for server in (part.strip() for part in interface.get("dns", "").split(",")):
        if server:
            try:
                servers[ipaddress.ip_address(server).version].append(server)
            except ValueError:
                search.append(server)
    found = []
    everything = set()
    for peer in peers:
        if "publickey" not in peer:
            raise Unreadable("PublicKey")
        allowed = [str(address.network) for address in networks(peer.get("allowedips", ""))]
        everything |= {ipaddress.ip_network(entry).version for entry in allowed if entry.endswith("/0")}
        row = {"public-key": peer["publickey"], "allowed-ips": allowed}
        if peer.get("endpoint"):
            row["endpoint"] = peer["endpoint"]
        if peer.get("persistentkeepalive", "off") != "off":
            row["persistent-keepalive"] = number(peer["persistentkeepalive"])
        if peer.get("presharedkey"):
            row["preshared-key"] = peer["presharedkey"]
            row["preshared-key-flags"] = 0
        found.append(row)
    changes["wireguard.peers"] = found
    table = interface.get("table", "auto").lower()
    if table == "off":
        changes["wireguard.peer-routes"] = False
    for version, section in ((4, "ipv4"), (6, "ipv6")):
        changes[section + ".method"] = "manual" if rows[version] else "disabled"
        if not rows[version]:
            continue
        changes[section + ".address-data"] = rows[version]
        if servers[version]:
            changes[section + ".dns-data"] = servers[version]
        if servers[version] or search:
            changes[section + ".dns-search"] = search or (["~"] if version in everything else [])
            if version in everything:
                changes[section + ".dns-priority"] = -50
        if table not in ("auto", "off"):
            changes[section + ".route-table"] = number(table)
    return changes


def words(line):
    return [next(part for part in found if part) if any(found) else "" for found in re.findall(r'"((?:[^"\\]|\\.)*)"|\'([^\']*)\'|([^\s"\']+)', line)]


def route(parts):
    mask = parts[1] if len(parts) > 1 and parts[1] != "default" else "255.255.255.255"
    try:
        target = ipaddress.IPv4Network(f"{parts[0]}/{mask}", strict=False)
    except ValueError:
        return None
    found = {"dest": str(target.network_address), "prefix": target.prefixlen}
    if len(parts) > 2 and re.fullmatch(r"[\d.]+", parts[2]):
        found["next-hop"] = parts[2]
    if len(parts) > 3 and parts[3].isdigit():
        found["metric"] = int(parts[3])
    return found


def openvpn(name, text, folder):
    data = {}
    remotes = []
    routes = []
    blocks = {}
    asks = False
    tcp = False
    nopull = False
    block = None
    for line in text.splitlines():
        if block:
            if line.strip() == f"</{block}>":
                block = None
            else:
                blocks[block].append(line)
            continue
        line = line.strip()
        opened = re.fullmatch(r"<([a-z0-9-]+)>", line)
        if opened and opened[1] != "connection":
            block = opened[1]
            blocks[block] = []
            continue
        if not line or line[0] in "#;<":
            continue
        key, *rest = words(line) or [""]
        value = rest[0] if rest else ""
        if key == "remote" and value:
            remotes.append(":".join(([f"[{value}]" if ":" in value else value] + rest[1:3])))
        elif key == "proto":
            tcp = value.startswith("tcp")
        elif key == "auth-user-pass":
            asks = True
        elif key == "dev" and value:
            data["dev"] = value
            data["dev-type"] = "tap" if value.startswith("tap") else "tun"
        elif key == "dev-type" and value:
            data["dev-type"] = value
        elif key == "pkcs12" and value:
            for target in ("ca", "cert", "key"):
                data[target] = os.path.join(folder, os.path.expanduser(value))
        elif key in PATHS and value and value != "[inline]":
            data[PATHS[key]] = os.path.join(folder, os.path.expanduser(value))
            if key in ("tls-auth", "secret") and len(rest) > 1:
                data["ta-dir" if key == "tls-auth" else "static-key-direction"] = rest[1]
        elif key == "route" and value:
            routes.append(route(rest))
        elif key == "route-nopull":
            nopull = True
        elif key == "ifconfig" and len(rest) == 2:
            data["local-ip"], data["remote-ip"] = rest
        elif key == "key-direction" and value:
            data["ta-dir"] = value
        elif key == "comp-lzo":
            data["comp-lzo"] = {"no": "no-by-default", "": "adaptive"}.get(value, value)
        elif key == "compress":
            data["compress"] = value or "yes"
        elif key == "mssfix":
            data["mssfix"] = value or "yes"
        elif key == "keepalive" and len(rest) == 2:
            data["ping"], data["ping-restart"] = rest
        elif key == "verify-x509-name" and value:
            data["verify-x509-name"] = (rest[1] if len(rest) > 1 else "subject") + ":" + value
        elif key == "tls-version-min" and value:
            data["tls-version-min"] = value
        elif key == "http-proxy" and len(rest) > 1:
            data.update({"proxy-type": "http", "proxy-server": rest[0], "proxy-port": rest[1]})
        elif key == "socks-proxy" and value:
            data.update({"proxy-type": "socks", "proxy-server": value, "proxy-port": rest[1] if len(rest) > 1 else "1080"})
        elif key in SWITCHES:
            data[SWITCHES[key]] = "yes"
        elif key in VALUES and value:
            data[VALUES[key]] = value
    if not remotes:
        raise Unreadable("remote")
    data["remote"] = ", ".join(remotes)
    if tcp:
        data["proto-tcp"] = "yes"
    inline = {PATHS[block]: "\n".join(lines).strip() + "\n" for block, lines in blocks.items() if block in PATHS and any(line.strip() for line in lines)}
    if inline:
        os.makedirs(CERTS, mode=0o700, exist_ok=True)
        base = unused(name)
        for kind, content in inline.items():
            data[kind] = os.path.join(CERTS, f"{base}-{kind}.pem")
            store(data[kind], content)
    if "ta" not in data:
        data.pop("ta-dir", None)
    asks = asks or "auth-user-pass" in blocks
    if "static-key" in data:
        kind = "static-key"
    elif "cert" in data:
        kind = "password-tls" if asks else "tls"
    else:
        kind = "password"
    data["connection-type"] = kind
    if "password" in kind:
        data["password-flags"] = "0"
    key = data.get("key")
    if key and os.path.isfile(key):
        with open(key, "rb") as source:
            if b"ENCRYPTED" in source.read(65536):
                data["cert-pass-flags"] = "0"
    if kind != "static-key":
        data.pop("local-ip", None)
        data.pop("remote-ip", None)
    changes = {"connection.id": name, "connection.type": "vpn", "connection.autoconnect": False, "vpn.service-type": OPENVPN, "vpn.data": data}
    login = [line for line in blocks.get("auth-user-pass", []) if line.strip()]
    if login:
        data["username"] = login[0].strip()
    if len(login) > 1:
        changes["vpn.secrets"] = {"password": login[1]}
    routes = [entry for entry in routes if entry]
    if routes:
        changes["ipv4.route-data"] = routes
    if routes or nopull:
        changes["ipv4.method"] = "auto"
    if nopull:
        changes.update({"ipv4.ignore-auto-routes": True, "ipv4.never-default": True, "ipv4.ignore-auto-dns": True})
    return changes


def write(path, settings):
    kind = settings["connection"]["type"]
    service = settings.get("vpn", {}).get("service-type")
    if kind == "wireguard":
        text = export_wireguard(settings)
    elif service == OPENVPN:
        text = export_openvpn(settings["vpn"]["data"], settings.get("ipv4", {}))
    else:
        raise Unreadable("format")
    store(path, text)


def export_wireguard(settings):
    section = settings["wireguard"]
    lines = ["[Interface]", "PrivateKey = " + section.get("private-key", "")]
    lines += [f"{label} = {section[key]}" for key, label in (("listen-port", "ListenPort"), ("fwmark", "FwMark"), ("mtu", "MTU")) if section.get(key)]
    ips = [settings.get("ipv4", {}), settings.get("ipv6", {})]
    addresses = [f"{row['address']}/{row['prefix']}" for ip in ips for row in ip.get("address-data", [])]
    servers = [server for ip in ips for server in ip.get("dns-data", [])] + [name for name in dict.fromkeys(name for ip in ips for name in ip.get("dns-search", [])) if name != "~"]
    if addresses:
        lines.append("Address = " + ", ".join(addresses))
    if servers:
        lines.append("DNS = " + ", ".join(servers))
    if section.get("peer-routes") is False:
        lines.append("Table = off")
    for peer in section.get("peers", []):
        lines += ["", "[Peer]", "PublicKey = " + peer["public-key"]]
        if peer.get("preshared-key"):
            lines.append("PresharedKey = " + peer["preshared-key"])
        if peer.get("allowed-ips"):
            lines.append("AllowedIPs = " + ", ".join(peer["allowed-ips"]))
        if peer.get("endpoint"):
            lines.append("Endpoint = " + peer["endpoint"])
        if peer.get("persistent-keepalive"):
            lines.append(f"PersistentKeepalive = {peer['persistent-keepalive']}")
    return "\n".join(lines) + "\n"


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"' if re.search(r"[\s\"'\\#;]", text) else text


def export_openvpn(data, ip):
    kind = data.get("connection-type", "tls")
    lines = ["client"] if kind != "static-key" else []
    lines.append("dev " + data.get("dev", data.get("dev-type", "tun")))
    lines.append("proto " + ("tcp-client" if data.get("proto-tcp") == "yes" else "udp"))
    for remote in re.split(r"[,\s]+", data.get("remote", "").strip()):
        host, _, rest = remote[1:].partition("]") if remote.startswith("[") else remote.partition(":")
        if host:
            lines.append(" ".join(["remote", host] + rest.strip(":").split(":")).strip())
    files = PATHS if data.get("ca") != data.get("key") or not data.get("key") else {key: value for key, value in PATHS.items() if key not in ("ca", "cert", "key")}
    if files is not PATHS:
        lines.append("pkcs12 " + quoted(data["key"]))
    for key, name in files.items():
        if data.get(name):
            way = {"tls-auth": "ta-dir", "secret": "static-key-direction"}.get(key)
            lines.append(" ".join(filter(None, [key, quoted(data[name]), data.get(way) if way else ""])))
    for key, name in VALUES.items():
        if data.get(name) and key not in ("ncp-ciphers", "rport"):
            lines.append(f"{key} {quoted(data[name])}")
    for key, name in SWITCHES.items():
        if data.get(name) == "yes":
            lines.append(key)
    for row in ip.get("route-data", []):
        mask = ipaddress.IPv4Network(f"0.0.0.0/{row['prefix']}").netmask
        lines.append(" ".join(["route", row["dest"], str(mask)] + ([row["next-hop"]] if row.get("next-hop") else []) + ([str(row["metric"])] if row.get("next-hop") and "metric" in row else [])))
    if ip.get("ignore-auto-routes"):
        lines.append("route-nopull")
    if kind == "static-key" and data.get("local-ip") and data.get("remote-ip"):
        lines.append(f"ifconfig {data['local-ip']} {data['remote-ip']}")
    if "password" in kind:
        lines.append("auth-user-pass")
    if data.get("comp-lzo"):
        lines.append("comp-lzo " + {"no-by-default": "no", "adaptive": ""}.get(data["comp-lzo"], data["comp-lzo"]))
    if data.get("compress"):
        lines.append("compress " + (data["compress"] if data["compress"] != "yes" else ""))
    if data.get("mssfix"):
        lines.append("mssfix " + (data["mssfix"] if data["mssfix"] != "yes" else ""))
    if data.get("tls-version-min"):
        lines.append("tls-version-min " + data["tls-version-min"])
    if ":" in data.get("verify-x509-name", ""):
        way, name = data["verify-x509-name"].split(":", 1)
        lines.append(f"verify-x509-name {quoted(name)} {way}")
    if data.get("proxy-type"):
        lines.append(f"{data['proxy-type']}-proxy {data.get('proxy-server', '')} {data.get('proxy-port', '')}")
    lines += ["persist-key", "persist-tun", "nobind"]
    return "\n".join(line.strip() for line in lines) + "\n"
