.pragma library

const WIFI = "802-11-wireless";
const LOCK = "802-11-wireless-security";
const WIRED = "802-3-ethernet";
const AUTH = "802-1x";
const COMMON = [WIFI, WIRED, "wireguard", "vpn", "gsm", "pppoe", "vlan", "bridge", "bond", "macvlan", "dummy"];
const OTHERS = ["6lowpan", "adsl", "bluetooth", "cdma", "generic", "geneve", "hsr", "infiniband", "ip-tunnel", "ipvlan", "loopback", "macsec", "ovs-bridge", "ovs-interface", "ovs-port", "team", "tun", "veth", "vrf", "vxlan", "wifi-p2p", "wpan"];
const ICONS = {
    "802-11-wireless": "󰤨", "802-3-ethernet": "󰈀", "wireguard": "󰖂", "vpn": "󰖂", "gsm": "󰢾", "cdma": "󰢾", "pppoe": "󰩠", "adsl": "󰩠",
    "vlan": "󰓹", "bridge": "󰘘", "bond": "󰌷", "team": "󰌷", "bluetooth": "󰂯", "tun": "󰖂"
};
const KINDS = { "ethernet": WIRED, "wifi": WIFI, "modem": "gsm" };

function icon(type) {
    return ICONS[KINDS[type] || type] || "󰛳";
}

function typeName(type, t) {
    const names = {
        "802-11-wireless": t("wifi", "Wi-Fi"), "802-3-ethernet": t("ethernet", "Ethernet"), "vpn": "VPN", "wireguard": "WireGuard", "gsm": t("mobile", "Mobile broadband"),
        "cdma": "CDMA", "pppoe": "PPPoE", "vlan": "VLAN", "bridge": t("bridge", "Bridge"), "bond": "Bond", "macvlan": "MACVLAN", "dummy": "Dummy", "bluetooth": "Bluetooth"
    };
    const known = KINDS[type] || type;
    return names[known] || known;
}

const SERVICES = { "openvpn": "OpenVPN", "openconnect": "OpenConnect", "vpnc": "Cisco VPNC", "l2tp": "L2TP", "pptp": "PPTP", "strongswan": "strongSwan", "libreswan": "Libreswan", "sstp": "SSTP", "fortisslvpn": "Fortinet", "iodine": "iodine" };

function security(draft) {
    const manage = draft[LOCK + ".key-mgmt"];
    if (!manage) return "open";
    if (manage === "ieee8021x") return draft[LOCK + ".auth-alg"] === "leap" ? "leap" : "wep-eap";
    return { "none": "wep", "wpa-psk": "psk", "sae": "sae", "owe": "owe", "wpa-eap": "eap", "wpa-eap-suite-b-192": "eap192" }[manage] || "open";
}

function lock(kind, old) {
    const changes = {};
    changes[LOCK] = null;
    const eap = ["eap", "eap192", "wep-eap"].indexOf(kind) >= 0;
    if (!eap) changes[AUTH] = null;
    if (kind === "open") return changes;
    changes[LOCK + ".key-mgmt"] = { "psk": "wpa-psk", "sae": "sae", "owe": "owe", "eap": "wpa-eap", "eap192": "wpa-eap-suite-b-192", "wep": "none", "leap": "ieee8021x", "wep-eap": "ieee8021x" }[kind];
    if (kind === "leap") changes[LOCK + ".auth-alg"] = "leap";
    if (eap && !old[AUTH + ".eap"]) changes[AUTH + ".eap"] = [kind === "eap192" ? "tls" : "peap"];
    if (eap && !old[AUTH + ".eap"] && kind !== "eap192") changes[AUTH + ".phase2-auth"] = "mschapv2";
    return changes;
}

function template(type, name, extra) {
    const draft = { "connection.id": name, "connection.type": type, "connection.autoconnect": true };
    draft["ipv4.method"] = "auto";
    draft["ipv6.method"] = "auto";
    if (type === WIFI) draft[WIFI + ".ssid"] = "";
    if (type === "wireguard" || type === "vpn") draft["connection.autoconnect"] = false;
    if (type === "wireguard") Object.assign(draft, { "connection.interface-name": "wg0", "ipv4.method": "manual", "ipv6.method": "disabled", "wireguard.peers": [] });
    if (type === "vpn") Object.assign(draft, { "vpn.service-type": "org.freedesktop.NetworkManager.openvpn", "vpn.data": { "connection-type": "password" } });
    if (type === "vlan") Object.assign(draft, { "vlan.id": 1, "vlan.parent": "" });
    if (type === "bond") Object.assign(draft, { "connection.interface-name": "bond0", "bond.options": { "mode": "active-backup", "miimon": "100" } });
    if (type === "bridge") draft["connection.interface-name"] = "bridge0";
    if (type === "dummy") draft["connection.interface-name"] = "dummy0";
    if (type === "macvlan") Object.assign(draft, { "macvlan.mode": 2, "macvlan.parent": "", "connection.interface-name": "macvlan0" });
    if (type === "gsm") draft["gsm.auto-config"] = true;
    return Object.assign(draft, extra || {});
}

function general(draft, t, state) {
    const fields = [
        { key: "connection.id", type: "text", label: t("field_name", "Name") },
        { key: "connection.autoconnect", type: "switch", label: t("field_auto", "Connect automatically"), fallback: true }
    ];
    if (draft["connection.autoconnect"] !== false) fields.push({ key: "connection.autoconnect-priority", type: "number", label: t("field_priority", "Priority"), hint: "0" });
    fields.push({ key: "connection.interface-name", type: "text", label: t("field_interface", "Network device"), hint: t("any", "Any") });
    fields.push({ key: "connection.metered", type: "select", label: t("field_metered", "Metered connection"), options: [t("automatic", "Automatic"), t("yes", "Yes"), t("no", "No")], values: [0, 1, 2], fallback: 0 });
    fields.push({ key: "@private", type: "switch", label: t("field_private", "Only for my user") });
    fields.push({ key: "connection.zone", type: "text", label: t("field_zone", "Firewall zone"), hint: t("default", "Default") });
    if ([WIRED, WIFI, "vlan", "bond", "dummy", "macvlan", "veth", "vxlan", "tun", "infiniband"].indexOf(draft["connection.type"]) >= 0) {
        const controllers = (state.profiles || []).filter(p => ["bridge", "bond", "team", "vrf"].indexOf(p.type) >= 0 && p.uuid !== draft["connection.uuid"]);
        if (controllers.length > 0 || draft["connection.controller"]) fields.push({ key: "@controller", type: "select", label: t("field_controller", "Part of"), options: [t("none", "None")].concat(controllers.map(p => p.name)), values: [""].concat(controllers.map(p => p.uuid)), fallback: "" });
    }
    return fields;
}

function wifi(draft, t) {
    const fields = [
        { key: WIFI + ".ssid", type: "text", label: t("field_ssid", "Network name") },
        { key: WIFI + ".hidden", type: "switch", label: t("field_hidden", "Hidden network") },
        { key: WIFI + ".mode", type: "select", label: t("field_mode", "Mode"), options: [t("mode_client", "Client"), t("hotspot", "Hotspot"), "Ad-hoc", "Mesh"], values: ["infrastructure", "ap", "adhoc", "mesh"], fallback: "infrastructure" },
        { key: WIFI + ".band", type: "select", label: t("field_band", "Band"), options: [t("automatic", "Automatic"), "2.4 GHz", "5 GHz", "6 GHz"], values: ["", "bg", "a", "6GHz"], fallback: "" }
    ];
    if (draft[WIFI + ".band"]) fields.push({ key: WIFI + ".channel", type: "number", label: t("field_channel", "Channel"), hint: t("automatic", "Automatic") });
    fields.push({ key: WIFI + ".bssid", type: "text", label: t("field_bssid", "Only this access point"), hint: "00:11:22:33:44:55" });
    fields.push(address(WIFI, t));
    fields.push({ key: WIFI + ".powersave", type: "select", label: t("field_powersave", "Power saving"), options: [t("default", "Default"), t("off", "Off"), t("on", "On")], values: [0, 2, 3], fallback: 0 });
    fields.push({ key: WIFI + ".mtu", type: "number", label: "MTU", hint: t("automatic", "Automatic") });
    return fields;
}

function address(section, t) {
    return { key: section + ".assigned-mac-address", type: "choice", label: t("field_mac", "MAC address"), options: [t("default", "Default"), t("mac_real", "Real"), t("mac_stable", "Random, one per network"), t("mac_random", "Random, always new")], values: ["", "permanent", "stable", "random"], fallback: "" };
}

function locking(draft, t) {
    const kind = security(draft);
    const fields = [{
        key: "@security", type: "select", label: t("security", "Security"), fallback: "open",
        options: [t("open", "Open"), "Enhanced Open (OWE)", "WPA2 / WPA3", "WPA3", "WPA2 / WPA3 Enterprise", "WPA3 Enterprise 192-bit", "WEP", "LEAP", "WEP 802.1X"],
        values: ["open", "owe", "psk", "sae", "eap", "eap192", "wep", "leap", "wep-eap"]
    }];
    if (kind === "psk" || kind === "sae") fields.push(password(LOCK, "psk", t("password", "Password")));
    if (kind === "wep") fields.push(password(LOCK, "wep-key" + (draft[LOCK + ".wep-tx-keyidx"] || 0), t("password", "Password")));
    if (kind === "leap") fields.push({ key: LOCK + ".leap-username", type: "text", label: t("username", "Username") }, password(LOCK, "leap-password", t("password", "Password")));
    if (["psk", "sae"].indexOf(kind) >= 0) fields.push(keeping(LOCK, "psk", t));
    if (["psk", "sae", "eap"].indexOf(kind) >= 0) fields.push({ key: LOCK + ".pmf", type: "select", label: t("field_pmf", "Protected management frames"), options: [t("default", "Default"), t("off", "Off"), t("optional", "Optional"), t("required", "Required")], values: [0, 1, 2, 3], fallback: 0 });
    return fields;
}

function password(section, key, label) {
    return { key: section + "." + key, type: "secret", label: label };
}

function keeping(section, key, t) {
    return { key: section + "." + key + "-flags", type: "select", label: t("field_keep", "Save the password"), options: [t("keep_all", "For all users"), t("keep_ask", "Ask every time"), t("keep_none", "Not needed")], values: [0, 2, 4], fallback: 0 };
}

function authentication(draft, t) {
    const methods = draft[AUTH + ".eap"] || [];
    const method = methods[0] || "peap";
    const inner = draft[AUTH + ".phase2-autheap"] ? "eap-" + draft[AUTH + ".phase2-autheap"] : draft[AUTH + ".phase2-auth"] || "";
    const fields = [
        { key: "@eap", type: "select", label: t("field_eap", "Sign-in method"), options: ["PEAP", "TTLS", t("eap_tls", "Certificate (TLS)"), "PWD", "FAST", "LEAP", "MD5", "SIM", "AKA", "AKA'"], values: ["peap", "ttls", "tls", "pwd", "fast", "leap", "md5", "sim", "aka", "aka'"], fallback: "peap" },
        { key: AUTH + ".identity", type: "text", label: method === "tls" ? t("identity", "Identity") : t("username", "Username") }
    ];
    if (["peap", "ttls", "fast"].indexOf(method) >= 0) {
        fields.push(password(AUTH, "password", t("password", "Password")));
        fields.push({ key: "@inner", type: "select", label: t("field_inner", "Inner authentication"), options: [t("automatic", "Automatic"), "MSCHAPv2", "MSCHAP", "PAP", "CHAP", "GTC", "MD5", "EAP-MSCHAPv2", "EAP-GTC", "EAP-MD5", "EAP-TLS"], values: ["", "mschapv2", "mschap", "pap", "chap", "gtc", "md5", "eap-mschapv2", "eap-gtc", "eap-md5", "eap-tls"], fallback: "" });
        fields.push({ key: AUTH + ".anonymous-identity", type: "text", label: t("field_anonymous", "Anonymous identity") });
    } else if (["pwd", "leap", "md5"].indexOf(method) >= 0) fields.push(password(AUTH, "password", t("password", "Password")));
    if (method === "peap") fields.push({ key: AUTH + ".phase1-peapver", type: "select", label: t("field_peapver", "PEAP version"), options: [t("automatic", "Automatic"), "0", "1"], values: ["", "0", "1"], fallback: "" });
    if (method === "fast") fields.push({ key: AUTH + ".phase1-fast-provisioning", type: "select", label: t("field_pac", "PAC provisioning"), options: [t("off", "Off"), t("pac_anonymous", "Anonymous"), t("pac_signed", "Authenticated"), t("pac_both", "Both")], values: ["", "1", "2", "3"], fallback: "" }, { key: AUTH + ".pac-file", type: "file", label: t("field_pac_file", "PAC file") });
    if (["peap", "ttls", "tls", "fast"].indexOf(method) >= 0) {
        fields.push({ key: AUTH + ".ca-cert", type: "file", label: t("field_ca", "CA certificate") });
        fields.push({ key: AUTH + ".system-ca-certs", type: "switch", label: t("field_system_ca", "Trust the system's certificates") });
        fields.push({ key: AUTH + ".domain-suffix-match", type: "text", label: t("field_domain", "Server domain"), hint: "example.org" });
    }
    if (method === "tls") certificate(fields, "", t);
    if (inner === "eap-tls") certificate(fields, "phase2-", t);
    if (["peap", "ttls", "pwd", "fast", "leap", "md5"].indexOf(method) >= 0) fields.push(keeping(AUTH, "password", t));
    return fields;
}

function certificate(fields, prefix, t) {
    fields.push({ key: AUTH + "." + prefix + "client-cert", type: "file", label: t("field_cert", "Your certificate") });
    fields.push({ key: AUTH + "." + prefix + "private-key", type: "file", label: t("field_key", "Private key") });
    fields.push(password(AUTH, prefix + "private-key-password", t("field_key_password", "Key password")));
}

function wired(draft, t) {
    return [
        address(WIRED, t),
        { key: WIRED + ".mtu", type: "number", label: "MTU", hint: t("automatic", "Automatic") },
        { key: WIRED + ".speed", type: "number", label: t("field_speed", "Speed in Mbit/s"), hint: t("automatic", "Automatic") },
        { key: WIRED + ".wake-on-lan", type: "select", label: "Wake-on-LAN", options: [t("default", "Default"), t("off", "Off"), t("wake_magic", "Magic packet")], values: [1, 0, 64], fallback: 1 },
        { key: "@8021x", type: "switch", label: t("field_8021x", "Sign in with 802.1X") }
    ];
}

function ip(draft, t, section) {
    const six = section === "ipv6";
    const names = [t("automatic", "Automatic"), t("ip_manual", "Manual"), t("ip_link", "Link-local only"), t("ip_shared", "Shared with others"), t("off", "Off")];
    const values = ["auto", "manual", "link-local", "shared", "disabled"];
    if (six) {
        names.splice(1, 0, t("ip_dhcp", "DHCP only"));
        values.splice(1, 0, "dhcp");
        names.push(t("ip_ignore", "Ignore"));
        values.push("ignore");
    }
    const method = draft[section + ".method"] || "auto";
    const fields = [{ key: section + ".method", type: "select", label: t("field_method", "Method"), options: names, values: values, fallback: "auto" }];
    if (method === "disabled" || method === "ignore" || method === "link-local") return fields;
    fields.push({ key: section + ".address-data", type: "addresses", label: t("addresses", "Addresses"), hint: six ? "fd00::2/64" : "192.168.1.20/24" });
    if (method === "shared") return fields;
    fields.push({ key: section + ".gateway", type: "text", label: t("gateway", "Gateway"), hint: six ? "fd00::1" : "192.168.1.1" });
    fields.push({ key: section + ".dns-data", type: "list", label: "DNS", hint: six ? "2620:fe::fe" : "9.9.9.9, 1.1.1.1" });
    if (method !== "manual") fields.push({ key: section + ".ignore-auto-dns", type: "switch", label: t("field_own_dns", "Use only these DNS servers") });
    fields.push({ key: section + ".dns-search", type: "list", label: t("field_search", "Search domains"), hint: "example.org" });
    fields.push({ key: section + ".route-data", type: "routes", label: t("routes", "Routes"), hint: six ? "fd01::/64 fd00::1" : "10.0.0.0/8 192.168.1.1" });
    if (method !== "manual") fields.push({ key: section + ".ignore-auto-routes", type: "switch", label: t("field_own_routes", "Use only these routes") });
    fields.push({ key: section + ".never-default", type: "switch", label: t("field_never_default", "Only for its own network") });
    fields.push({ key: section + ".route-metric", type: "number", label: t("field_metric", "Route metric"), hint: t("automatic", "Automatic") });
    if (method !== "manual" && !six) fields.push({ key: section + ".dhcp-client-id", type: "text", label: t("field_dhcp_id", "DHCP client ID"), hint: t("default", "Default") });
    if (six) fields.push({ key: section + ".ip6-privacy", type: "select", label: t("field_privacy", "Privacy addresses"), options: [t("default", "Default"), t("off", "Off"), t("on", "On"), t("privacy_prefer", "Preferred")], values: [-1, 0, 1, 2], fallback: -1 });
    return fields;
}

function vpn(draft, t) {
    const service = String(draft["vpn.service-type"] || "").replace(/^.*\./, "");
    const services = Object.keys(SERVICES);
    const fields = [{ key: "vpn.service-type", type: "select", label: t("field_service", "VPN type"), options: Object.values(SERVICES), values: services.map(name => "org.freedesktop.NetworkManager." + name), fallback: "" }];
    const data = draft["vpn.data"] || {};
    const secret = name => ({ key: "vpn.secrets/" + name, type: "secret", label: t("password", "Password") });
    if (service === "openvpn") {
        const kind = data["connection-type"] || "tls";
        fields.push({ key: "vpn.data/remote", type: "text", label: t("server", "Server"), hint: "vpn.example.org:1194" });
        fields.push({ key: "vpn.data/connection-type", type: "select", label: t("field_eap", "Sign-in method"), options: [t("password", "Password"), t("vpn_tls", "Certificate"), t("vpn_both", "Password and certificate"), t("vpn_static", "Static key")], values: ["password", "tls", "password-tls", "static-key"], fallback: "tls" });
        if (kind.indexOf("password") >= 0) fields.push({ key: "vpn.data/username", type: "text", label: t("username", "Username") }, secret("password"));
        if (kind === "static-key") fields.push({ key: "vpn.data/static-key", type: "file", label: t("vpn_static", "Static key") });
        else fields.push({ key: "vpn.data/ca", type: "file", label: t("field_ca", "CA certificate") });
        if (kind.indexOf("tls") >= 0) fields.push({ key: "vpn.data/cert", type: "file", label: t("field_cert", "Your certificate") }, { key: "vpn.data/key", type: "file", label: t("field_key", "Private key") }, { key: "vpn.secrets/cert-pass", type: "secret", label: t("field_key_password", "Key password") });
        fields.push({ key: "vpn.data/proto-tcp", type: "select", label: t("field_protocol", "Protocol"), options: ["UDP", "TCP"], values: ["", "yes"], fallback: "" });
    } else {
        const server = { "vpnc": "IPSec gateway", "strongswan": "address", "libreswan": "right", "iodine": "topdomain" }[service] || "gateway";
        const user = { "vpnc": "Xauth username", "libreswan": "leftxauthusername", "openconnect": "username" }[service] || "user";
        fields.push({ key: "vpn.data/" + server, type: "text", label: t("server", "Server"), hint: "vpn.example.org" });
        if (service !== "iodine") fields.push({ key: "vpn.data/" + user, type: "text", label: t("username", "Username") });
        if (service === "vpnc") fields.push({ key: "vpn.data/IPSec ID", type: "text", label: t("field_group", "Group") }, { key: "vpn.secrets/IPSec secret", type: "secret", label: t("field_group_password", "Group password") });
        if (service !== "openconnect") fields.push(secret({ "vpnc": "Xauth password", "libreswan": "xauthpassword" }[service] || "password"));
    }
    fields.push({ key: "vpn.data", type: "pairs", label: t("field_options", "All options") });
    fields.push({ key: "vpn.persistent", type: "switch", label: t("field_persistent", "Reconnect when interrupted") });
    return fields;
}

function wireguard(draft, t) {
    return [
        password("wireguard", "private-key", t("field_key", "Private key")),
        { key: "wireguard.listen-port", type: "number", label: t("field_port", "Listening port"), hint: t("automatic", "Automatic") },
        { key: "wireguard.mtu", type: "number", label: "MTU", hint: t("automatic", "Automatic") },
        { key: "wireguard.peer-routes", type: "switch", label: t("field_peer_routes", "Add routes for the peers"), fallback: true },
        { key: "wireguard.fwmark", type: "number", label: t("field_fwmark", "Firewall mark"), hint: "0" }
    ];
}

function peer(at, t) {
    const key = "wireguard.peers/" + at + "/";
    return [
        { key: key + "public-key", type: "text", label: t("field_public_key", "Public key") },
        { key: key + "endpoint", type: "text", label: t("server", "Server"), hint: "vpn.example.org:51820" },
        { key: key + "allowed-ips", type: "list", label: t("field_allowed", "Allowed addresses"), hint: "0.0.0.0/0, ::/0" },
        { key: key + "preshared-key", type: "secret", label: t("field_preshared", "Preshared key") },
        { key: key + "persistent-keepalive", type: "number", label: t("field_keepalive", "Keepalive in seconds"), hint: t("off", "Off") }
    ];
}

function parent(section, t, state, uuid) {
    const names = (state.devices || []).filter(d => d.managed || d.real).map(d => d.name);
    return { key: section + ".parent", type: "select", label: t("field_parent", "Parent device"), options: names, values: names, fallback: "" };
}

function specific(draft, t, state, schema) {
    const type = draft["connection.type"];
    if (type === WIFI) return wifi(draft, t);
    if (type === WIRED) return wired(draft, t);
    if (type === "vpn") return vpn(draft, t);
    if (type === "wireguard") return wireguard(draft, t);
    if (type === "vlan") return [parent("vlan", t, state), { key: "vlan.id", type: "number", label: "VLAN ID", hint: "1" }];
    if (type === "macvlan") return [parent("macvlan", t, state), { key: "macvlan.mode", type: "select", label: t("field_mode", "Mode"), options: ["VEPA", "Bridge", "Private", "Passthru", "Source"], values: [1, 2, 3, 4, 5], fallback: 2 }];
    if (type === "bond") return [
        { key: "bond.options/mode", type: "select", label: t("field_mode", "Mode"), options: ["Round-robin", "Active backup", "XOR", "Broadcast", "802.3ad (LACP)", "Adaptive transmit", "Adaptive load"], values: ["balance-rr", "active-backup", "balance-xor", "broadcast", "802.3ad", "balance-tlb", "balance-alb"], fallback: "balance-rr" },
        { key: "bond.options", type: "pairs", label: t("field_options", "All options") }
    ];
    if (type === "bridge") return [
        { key: "bridge.stp", type: "switch", label: t("field_stp", "Spanning tree (STP)"), fallback: true },
        { key: "bridge.vlan-filtering", type: "switch", label: t("field_vlan_filter", "VLAN filtering") }
    ];
    if (type === "gsm") return [
        { key: "gsm.auto-config", type: "switch", label: t("field_gsm_auto", "Find the settings automatically") },
        { key: "gsm.apn", type: "text", label: "APN" }, { key: "gsm.username", type: "text", label: t("username", "Username") },
        password("gsm", "password", t("password", "Password")), password("gsm", "pin", "PIN"),
        { key: "gsm.home-only", type: "switch", label: t("field_home", "No roaming") }
    ];
    if (type === "pppoe") return [
        parent("pppoe", t, state), { key: "pppoe.username", type: "text", label: t("username", "Username") },
        password("pppoe", "password", t("password", "Password")), { key: "pppoe.service", type: "text", label: t("field_provider", "Service") }
    ];
    return Object.keys(schema[type] || {}).map(key => raw(type + "." + key, schema[type][key], t, true));
}

function raw(key, sig, t, short) {
    const types = { "b": "tristate", "s": "text", "ay": "text", "as": "list", "au": "list", "a{ss}": "pairs", "aa{sv}": "json" };
    const field = { key: key, type: types[sig] || "number", label: short ? key.slice(key.indexOf(".") + 1) : key, hint: "" };
    if (/(password|psk|secret|private-key|pin|wep-key\d|mka-cak|password-raw)$/.test(key) && !/^vpn/.test(key) && !(/^802-1x.*private-key$/.test(key))) field.type = "secret";
    if (key === "vpn.secrets") field.type = "secrets";
    if (sig === "b") Object.assign(field, { type: "select", options: ["—", t("yes", "Yes"), t("no", "No")], values: [null, true, false], fallback: null });
    return field;
}

function brief(draft, t, hidden) {
    const list = [];
    if (hidden) list.push({ id: "own", title: "", fields: wifi(draft, t).slice(0, 1).concat(locking(draft, t).filter(field => !/(pmf|-flags)$/.test(field.key))) });
    if (draft[AUTH + ".eap"]) list.push({ id: "auth", title: hidden ? t("sign_in", "Sign-in") : "", fields: authentication(draft, t) });
    return list;
}

function groups(draft, t, state, schema) {
    const type = draft["connection.type"];
    const list = [
        { id: "general", title: t("general", "General"), fields: general(draft, t, state) },
        { id: "own", title: typeName(type, t), fields: specific(draft, t, state, schema) }
    ];
    if (type === WIFI) list.push({ id: "security", title: t("security", "Security"), fields: locking(draft, t) });
    if (draft[AUTH + ".eap"]) list.push({ id: "auth", title: t("sign_in", "Sign-in"), fields: authentication(draft, t) });
    if (type === "wireguard") (draft["wireguard.peers"] || []).forEach((row, at) => list.push({ id: "peer" + at, peer: at, title: t("peer", "Peer {number}").replace("{number}", at + 1), fields: peer(at, t) }));
    if (!draft["connection.controller"]) {
        list.push({ id: "ipv4", title: "IPv4", fields: ip(draft, t, "ipv4") });
        list.push({ id: "ipv6", title: "IPv6", fields: ip(draft, t, "ipv6") });
    }
    return list.filter(group => group.fields.length > 0);
}

function every(draft, t, schema, section, query) {
    const words = query.toLowerCase().trim();
    const found = [];
    for (const name of words === "" ? [section] : Object.keys(schema)) {
        const keys = Object.keys(schema[name] || {});
        for (const key in draft) if (key.indexOf(name + ".") === 0 && keys.indexOf(key.slice(name.length + 1)) < 0) keys.push(key.slice(name.length + 1));
        for (const key of keys) {
            const full = name + "." + key;
            if (["connection.uuid", "connection.type", "connection.timestamp"].indexOf(full) < 0 && full.indexOf(words) >= 0) found.push(raw(full, schema[name][key] || "s", t, words === ""));
        }
    }
    return words === "" ? found : found.slice(0, 40);
}

function flat(settings) {
    const draft = {};
    for (const section in settings) for (const key in settings[section]) draft[section + "." + key] = settings[section][key];
    return draft;
}

function read(draft, key) {
    const path = key.split("/");
    let value = draft[path[0]];
    for (const part of path.slice(1)) value = value === undefined || value === null ? undefined : value[part];
    return value;
}

function write(draft, key, value) {
    const path = key.split("/");
    if (path.length === 1) {
        draft[key] = value;
        return;
    }
    const copy = JSON.parse(JSON.stringify(draft[path[0]] || {}));
    let place = copy;
    for (const part of path.slice(1, -1)) place = place[part];
    const last = path[path.length - 1];
    if (value === null || value === "" || value === undefined) delete place[last];
    else place[last] = value;
    draft[path[0]] = copy;
}

function pieces(text) {
    return String(text).split(/[,;\n]+/).map(part => part.trim()).filter(part => part !== "");
}

function toText(field, value) {
    if (value === undefined || value === null) return "";
    if (field.type === "list") return Array.from(value).join(", ");
    if (field.type === "addresses") return Array.from(value).map(row => row.address + "/" + row.prefix).join(", ");
    if (field.type === "routes") return Array.from(value).map(row => row.dest + "/" + row.prefix + (row["next-hop"] ? " " + row["next-hop"] : "") + (row.metric !== undefined ? " " + row.metric : "")).join(", ");
    if (field.type === "pairs" || field.type === "secrets") return Object.keys(value).sort().map(key => key + "=" + value[key]).join("\n");
    if (field.type === "json") return value.length > 0 ? JSON.stringify(value) : "";
    if (field.type === "number" && field.hint !== "" && (value === 0 || value === -1) && !/^-?\d/.test(field.hint || "") && field.key.indexOf("priority") < 0) return "";
    return String(value);
}

function fromText(field, text, old) {
    const clean = text.trim();
    if (field.type === "secret") return text === "" ? null : text;
    if (clean === "") return null;
    if (field.type === "number") {
        if (!/^-?\d+$/.test(clean)) throw "number";
        return Number(clean);
    }
    if (field.type === "list") return pieces(clean);
    if (field.type === "addresses") return pieces(clean).map(part => {
        const found = part.match(/^([0-9a-fA-F.:]+)(?:\/(\d{1,3}))?$/);
        if (!found || Number(found[2] || 0) > (part.indexOf(":") >= 0 ? 128 : 32)) throw "address";
        return { address: found[1], prefix: Number(found[2] || (part.indexOf(":") >= 0 ? 64 : 24)) };
    });
    if (field.type === "routes") return pieces(clean).map(part => {
        const found = part.match(/^([0-9a-fA-F.:]+)\/(\d{1,3})(?:\s+([0-9a-fA-F]*[.:][0-9a-fA-F.:]*))?(?:\s+(\d+))?$/);
        if (!found) throw "route";
        const row = Object.assign({}, Array.from(old || []).find(entry => entry.dest === found[1] && entry.prefix === Number(found[2])) || {}, { dest: found[1], prefix: Number(found[2]) });
        delete row["next-hop"];
        delete row.metric;
        if (found[3]) row["next-hop"] = found[3];
        if (found[4]) row.metric = Number(found[4]);
        return row;
    });
    if (field.type === "pairs" || field.type === "secrets") {
        const pairs = {};
        for (const line of text.split("\n")) {
            if (line.trim() === "") continue;
            const at = line.indexOf("=");
            if (at < 1) throw "pair";
            pairs[line.slice(0, at).trim()] = line.slice(at + 1).trim();
        }
        return pairs;
    }
    if (field.type === "json") return JSON.parse(clean);
    return field.type === "text" ? text : clean;
}

function changes(before, after, gone) {
    const found = {};
    for (const section of gone) found[section] = null;
    const removed = key => gone.indexOf(key.split(".")[0]) >= 0;
    for (const key in after) {
        const value = after[key];
        if (value === null || value === undefined || (value === "" && key !== WIFI + ".ssid")) {
            if (before[key] !== undefined && before[key] !== null && before[key] !== "" && !removed(key)) found[key] = null;
        } else if (removed(key) || JSON.stringify(value) !== JSON.stringify(before[key])) found[key] = value;
    }
    for (const key in before) if (!(key in after) && !removed(key)) found[key] = null;
    const type = after["connection.type"];
    if (Object.keys(before).length === 0 && type !== WIFI) found[type] = found[type] === undefined ? {} : found[type];
    return found;
}

function band(frequency) {
    return frequency >= 5925 ? "6 GHz" : (frequency >= 4900 ? "5 GHz" : "2.4 GHz");
}

function channel(frequency) {
    if (frequency === 2484) return 14;
    if (frequency >= 5955) return Math.round((frequency - 5950) / 5);
    if (frequency >= 4900) return Math.round((frequency - 5000) / 5);
    return Math.round((frequency - 2407) / 5);
}

function signal(strength) {
    return strength >= 80 ? "󰤨" : (strength >= 55 ? "󰤥" : (strength >= 30 ? "󰤢" : (strength >= 10 ? "󰤟" : "󰤯")));
}

function label(kind, t) {
    return { "open": t("open", "Open"), "owe": "OWE", "psk": "WPA2", "sae": "WPA3", "eap": "Enterprise", "eap192": "WPA3 Enterprise", "wep": "WEP", "leap": "LEAP" }[kind] || kind;
}
