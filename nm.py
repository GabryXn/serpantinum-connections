import json
import os
import re
import select
import signal
import socket
import sys
import time
import uuid as uuids

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import files
import qr
from bus import Bus, BusError, Variant, Writer, plain

NM = "org.freedesktop.NetworkManager"
ROOT = "/org/freedesktop/NetworkManager"
SETTINGS = ROOT + "/Settings"
PROFILE = NM + ".Settings.Connection"
DEVICE = NM + ".Device"
ACTIVE = NM + ".Connection.Active"
POINT = NM + ".AccessPoint"
VPN = NM + ".VPN.Connection"
AGENT = NM + ".SecretAgent"
PROPS = "org.freedesktop.DBus.Properties"
DBUS = "org.freedesktop.DBus"

KINDS = {1: "ethernet", 2: "wifi", 5: "bluetooth", 6: "olpc-mesh", 8: "modem", 9: "infiniband", 10: "bond", 11: "vlan", 12: "adsl", 13: "bridge", 14: "generic", 15: "team", 16: "tun", 17: "ip-tunnel", 18: "macvlan", 19: "vxlan", 20: "veth", 21: "macsec", 22: "dummy", 23: "ppp", 24: "ovs-interface", 25: "ovs-port", 26: "ovs-bridge", 27: "wpan", 28: "6lowpan", 29: "wireguard", 30: "wifi-p2p", 31: "vrf", 32: "loopback", 33: "hsr", 34: "ipvlan", 35: "geneve"}
REASONS = {4: "config", 5: "address", 6: "address", 7: "password", 8: "refused", 9: "refused", 10: "refused", 11: "timeout", 15: "dhcp", 16: "dhcp", 17: "dhcp", 18: "shared", 19: "shared", 35: "firmware", 36: "unplugged", 38: "gone", 39: "cancelled", 40: "cable", 42: "cancelled", 45: "sim", 53: "absent", 54: "secondary", 60: "changed"}
VPN_REASONS = {2: "cancelled", 3: "cancelled", 5: "address", 6: "timeout", 7: "vpn_start", 8: "vpn_start", 9: "password", 10: "password"}
SECRETS = {
    "802-11-wireless-security": ["psk", "wep-key0", "wep-key1", "wep-key2", "wep-key3", "leap-password"],
    "802-1x": ["password", "password-raw", "private-key-password", "phase2-private-key-password", "ca-cert-password", "client-cert-password", "phase2-ca-cert-password", "phase2-client-cert-password", "pin"],
    "gsm": ["password", "pin"], "cdma": ["password"], "pppoe": ["password"], "adsl": ["password"],
    "macsec": ["mka-cak"], "wireguard": ["private-key"], "vpn": ["secrets"],
}
VPN_SECRETS = {
    "openvpn": ["password"], "vpnc": ["Xauth password", "IPSec secret"], "pptp": ["password"], "l2tp": ["password"],
    "libreswan": ["xauthpassword", "pskvalue"], "openswan": ["xauthpassword", "pskvalue"], "sstp": ["password"],
    "fortisslvpn": ["password"], "strongswan": ["password"], "iodine": ["password"], "openconnect": ["cookie", "gateway", "gwcert"],
}
MAC = {"bssid", "mac-address", "cloned-mac-address", "bdaddr", "dhcp-anycast-mac", "dhcp-anycast-address"}
TEXT = {"ssid", "mesh-id"}
LEGACY = {"ipv4": {"addresses": "address-data", "routes": "route-data", "dns": "dns-data"}, "ipv6": {"addresses": "address-data", "routes": "route-data", "dns": "dns-data"}}
ENTRIES = {
    "prefix": "u", "metric": "u", "table": "u", "mtu": "u", "window": "u", "cwnd": "u", "initcwnd": "u", "initrwnd": "u", "rto_min": "u", "advmss": "u",
    "tos": "y", "onlink": "b", "quickack": "b", "lock-mtu": "b", "lock-window": "b", "lock-cwnd": "b", "weight": "u",
    "preshared-key-flags": "u", "persistent-keepalive": "u", "allowed-ips": "as",
    "vid-start": "q", "vid-end": "q", "pvid": "b", "untagged": "b", "priority": "u", "index": "u", "trust": "b", "spoof-check": "b",
    "family": "i", "action": "y", "suppress-prefixlength": "i", "fwmark": "u", "fwmask": "u",
}
SCAN = 15
ODD_NAMES = {}

with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "properties.json")) as source:
    SCHEMA = json.load(source)


class Refused(Exception):
    pass


def say(kind, **message):
    try:
        sys.stdout.write(json.dumps({"kind": kind, **message}, ensure_ascii=False) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        sys.stdout = open(os.devnull, "w")
        sys.exit()


def secret(section, key):
    return key in SECRETS.get(section, ())


def has_secrets(settings):
    return any(plain(settings.get(section, {}).get(key)) for section, keys in SECRETS.items() for key in keys)


def is_file(section, key):
    return section == "802-1x" and re.search(r"(-cert|private-key)$", key) is not None


def show_bytes(section, key, value):
    if key in TEXT:
        try:
            return value.decode()
        except UnicodeDecodeError:
            text = value.decode("latin-1")
            ODD_NAMES[text] = value
            return text
    if key in MAC:
        return ":".join(f"{byte:02X}" for byte in value)
    if is_file(section, key):
        text = value.rstrip(b"\0").decode("utf-8", "replace")
        return text.removeprefix("file://") if text.startswith(("file://", "pkcs11:")) else "data:" + value.hex()
    return value.hex()


def read_bytes(section, key, value):
    if key in TEXT:
        return ODD_NAMES.get(value) or value.encode()
    if key in MAC:
        raw = bytes.fromhex(value.replace(":", "").replace("-", ""))
        if len(raw) not in (6, 20):
            raise ValueError
        return raw
    if is_file(section, key):
        if value.startswith("data:"):
            return bytes.fromhex(value[5:])
        if value.startswith("pkcs11:"):
            return value.encode() + b"\0"
        path = os.path.expanduser(value.removeprefix("file://"))
        if not os.path.isabs(path) or not os.path.isfile(path):
            raise Refused("file")
        return b"file://" + path.encode() + b"\0"
    return bytes.fromhex(value)


def to_json(section, key, item):
    return show_bytes(section, key, item.value) if item.sig == "ay" else plain(item)


def readable(settings):
    return {section: {key: to_json(section, key, item) for key, item in values.items() if key not in LEGACY.get(section, {})} for section, values in settings.items()}


def signature(section, key, old):
    if old:
        return old.sig
    if section == "ethtool":
        return "b" if key.startswith(("feature-", "pause-", "eee-")) else "u"
    return SCHEMA.get(section, {}).get(key)


def entry(name, value):
    if name in ENTRIES:
        return Variant(ENTRIES[name], value)
    if isinstance(value, bool):
        return Variant("b", value)
    if isinstance(value, int):
        return Variant("i" if value < 0 else "u", value)
    if isinstance(value, list):
        return Variant("as", [str(part) for part in value])
    return Variant("s", str(value))


def from_json(section, key, value, old):
    sig = signature(section, key, old)
    if not sig:
        raise Refused("property")
    try:
        if sig == "ay":
            value = read_bytes(section, key, value)
        elif sig in "ynqiuxt":
            value = int(value)
        elif sig == "b":
            value = value if isinstance(value, bool) else str(value).lower() in ("true", "yes", "1")
        elif sig == "s":
            value = str(value)
        elif sig == "as":
            value = [str(part) for part in value]
        elif sig == "au":
            value = [int(part) for part in value]
        elif sig == "a{ss}":
            value = {str(name): str(part) for name, part in value.items()}
        elif sig == "aa{sv}":
            value = [{name: entry(name, part) for name, part in row.items()} for row in value]
        Writer().put(sig, value)
    except Refused:
        raise
    except Exception:
        raise Refused("value " + section + "." + key)
    return Variant(sig, value)


def security(flags, wpa, rsn):
    both = wpa | rsn
    if both & 0x2000:
        return "eap192"
    if both & 0x200:
        return "eap"
    if both & 0x400:
        return "psk" if both & 0x100 else "sae"
    if both & 0x100:
        return "psk"
    if both & 0x1800:
        return "owe" if both & 0x800 or flags & 1 == 0 else "open"
    return "wep" if flags & 1 else "open"


def profile_security(settings):
    section = settings.get("802-11-wireless-security")
    if not section:
        return "open"
    key = plain(section.get("key-mgmt"))
    if key == "none":
        return "wep"
    if key == "ieee8021x":
        return "wep" if plain(section.get("auth-alg")) != "leap" else "leap"
    return {"wpa-psk": "psk", "sae": "sae", "owe": "owe", "wpa-eap": "eap", "wpa-eap-suite-b-192": "eap192"}.get(key, key)


def fits(saved, seen):
    return saved == seen or {saved, seen} <= {"psk", "sae"} or {saved, seen} <= {"open", "owe"} or {saved, seen} <= {"eap", "eap192"} or (saved == "leap" and seen in ("wep", "eap"))


class Manager:
    def __init__(self):
        self.bus = Bus()
        self.bus.on_signal = self.signal
        self.bus.on_call = self.called
        self.objects = {}
        self.profiles = {}
        self.jobs = []
        self.prompts = {}
        self.permissions = {}
        self.scanning = {}
        self.wants_scan = False
        self.running = False
        self.dirty = True
        for rule in (f"type='signal',sender='{NM}'", f"type='signal',sender='{DBUS}',member='NameOwnerChanged',arg0='{NM}'"):
            self.bus.ask(DBUS, "/org/freedesktop/DBus", DBUS, "AddMatch", "s", (rule,))
        if self.bus.ask(DBUS, "/org/freedesktop/DBus", DBUS, "NameHasOwner", "s", (NM,))[0]:
            self.load()

    def load(self):
        try:
            objects = self.bus.ask(NM, "/org/freedesktop", DBUS + ".ObjectManager", "GetManagedObjects")[0]
        except BusError:
            return
        self.objects = {path: {name: plain(values) for name, values in found.items()} for path, found in objects.items()}
        self.profiles = {}
        self.running = True
        self.dirty = True
        for path, found in self.objects.items():
            if PROFILE in found:
                self.load_profile(path)
        self.nm("AgentManager", "RegisterWithCapabilities", "su", (f"serpantinum.connections.{os.getpid()}", 1))
        self.load_permissions()

    def load_permissions(self):
        self.nm("", "GetPermissions", done=self.got_permissions)

    def got_permissions(self, found):
        self.permissions = {name.rpartition(NM + ".")[2]: value for name, value in found.items()}
        self.dirty = True

    def nm(self, part, member, sig="", args=(), done=None, failed=None):
        path = ROOT + ("/" + part if part else "")
        self.bus.call(NM, path, NM + ("." + part if part else ""), member, sig, args, done, failed)

    def load_profile(self, path):
        def done(settings):
            self.profiles[path] = settings
            self.dirty = True
        self.bus.call(NM, path, PROFILE, "GetSettings", done=done, failed=lambda error: self.profiles.pop(path, None))

    def get(self, path, iface, name, fallback=None):
        return self.objects.get(path, {}).get(iface, {}).get(name, fallback)

    def signal(self, path, iface, member, args):
        if member == "NameOwnerChanged" and args[0] == NM:
            self.objects = {}
            self.profiles = {}
            self.running = False
            self.dirty = True
            for job in list(self.jobs):
                self.finish(job, "stopped")
            for prompt in list(self.prompts):
                self.drop_prompt(prompt)
            if args[2]:
                self.load()
        elif member == "InterfacesAdded":
            self.objects.setdefault(args[0], {}).update({name: plain(values) for name, values in args[1].items()})
            if PROFILE in args[1]:
                self.load_profile(args[0])
            self.dirty = True
        elif member == "InterfacesRemoved":
            found = self.objects.get(args[0], {})
            for name in args[1]:
                found.pop(name, None)
            if not found:
                self.objects.pop(args[0], None)
            if PROFILE in args[1]:
                self.profiles.pop(args[0], None)
            for job in [job for job in self.jobs if job["active"] == args[0]]:
                self.finish(job, job["reason"] or "failed")
            self.dirty = True
        elif member == "PropertiesChanged" and iface == PROPS:
            if path in self.objects:
                found = self.objects[path].setdefault(args[0], {})
                changed = plain(args[1])
                if args[0] == NM and changed.get("WirelessEnabled"):
                    self.look(item for item, values in self.objects.items() if DEVICE + ".Wireless" in values)
                if args[0] == DEVICE and DEVICE + ".Wireless" in self.objects[path] and found.get("State", 0) < 30 <= changed.get("State", 0):
                    self.look([path])
                    self.bus.call(NM, path, DEVICE + ".Wireless", "RequestScan", "a{sv}", ({},))
                found.update(changed)
                self.dirty = True
        elif member == "Updated" and iface == PROFILE:
            self.load_profile(path)
        elif member == "CheckPermissions":
            self.load_permissions()
        elif member == "StateChanged" and iface == DEVICE:
            if args[0] == 120:
                for job in self.jobs:
                    if path in (job["device"], self.device_of(job["active"])):
                        job["reason"] = REASONS.get(args[2], "failed")
        elif member == "VpnStateChanged":
            for job in self.jobs:
                if job["active"] == path and args[0] in (6, 7):
                    job["reason"] = VPN_REASONS.get(args[1], "failed")
        elif member == "StateChanged" and iface == ACTIVE:
            for job in [job for job in self.jobs if job["active"] == path]:
                self.settle(job, args[0], args[1])

    def settle(self, job, state, why):
        if state == 2:
            self.finish(job)
        elif state == 4:
            self.finish(job, job["reason"] or VPN_REASONS.get(why) or "failed")

    def finish(self, job, error=None):
        if job not in self.jobs:
            return
        self.jobs.remove(job)
        for key in [key for key, prompt in self.prompts.items() if prompt["path"] == job["profile"]]:
            self.drop_prompt(key)
        if error == "absent" and self.in_range(job["profile"]):
            error = "refused"
        if error and job["fresh"] and job["profile"] in self.objects:
            self.bus.call(NM, job["profile"], PROFILE, "Delete")
        if error and job["cancelled"]:
            error = "cancelled"
        self.answer(job["id"], error, uuid=job["uuid"])

    def clean(self):
        jobs, self.jobs = self.jobs, []
        for job in jobs:
            if job["fresh"] and job["profile"] in self.profiles:
                self.bus.ask(NM, job["profile"], PROFILE, "Delete")

    def in_range(self, profile):
        name = self.profiles.get(profile, {}).get("802-11-wireless", {}).get("ssid")
        return name is not None and any(bytes(found[POINT].get("Ssid", [])) == name.value for found in self.objects.values() if POINT in found)

    def answer(self, number, error=None, **data):
        self.dirty = True
        say("answer", id=number, error=error, **data)

    def called(self, message, args):
        if message["iface"] == DBUS + ".Peer":
            return self.bus.reply(message)
        if message["iface"] != AGENT:
            return self.bus.refuse(message, DBUS + ".Error.UnknownMethod")
        if message["member"] == "GetSecrets":
            return self.asked(message, *args)
        if message["member"] == "CancelGetSecrets":
            for key in [key for key, prompt in self.prompts.items() if prompt["path"] == args[0] and prompt["section"] == args[1]]:
                self.drop_prompt(key, AGENT + ".AgentCanceled")
        self.bus.reply(message)

    def asked(self, message, settings, path, section, hints, flags):
        job = next((job for job in self.jobs if job["profile"] == path), None)
        stored = settings.get("vpn", {}).get("secrets")
        if section == "vpn" and stored and not flags & 3:
            return self.bus.reply(message, "a{sa{sv}}", ({section: {"secrets": stored}},))
        if not flags & 1 or (job and job["cancelled"]):
            return self.bus.refuse(message, AGENT + ".NoSecrets")
        fields = self.fields(settings, section, hints)
        if not fields:
            return self.bus.refuse(message, AGENT + ".NoSecrets")
        key = str(message["serial"])
        self.prompts[key] = {"message": message, "path": path, "section": section}
        say("prompt", id=key, name=plain(settings["connection"]["id"]), section=section, again=bool(flags & 2), fields=fields,
            text=next((hint.split(":", 1)[1] for hint in hints if hint.startswith("x-vpn-message:")), ""))

    def fields(self, settings, section, hints):
        found = settings.get(section, {})
        named = [hint for hint in hints if not hint.startswith("x-")]
        if section == "802-11-wireless-security":
            kind = profile_security(settings)
            names = {"psk": ["psk"], "sae": ["psk"], "leap": ["leap-password"], "wep": ["wep-key" + str(plain(found.get("wep-tx-keyidx", 0)))]}.get(kind, named)
        elif section == "802-1x":
            methods = plain(found.get("eap", []))
            names = ["private-key-password"] if methods[:1] == ["tls"] else ["identity", "password"]
            names = [name for name in names if name != "identity" or "identity" not in found] if named else names
        elif section == "vpn":
            service = plain(found.get("service-type", "")).rpartition(".")[2]
            names = named or VPN_SECRETS.get(service, ["password"])
            data = plain(found.get("data", {}))
            if service == "openvpn" and not named:
                kind = data.get("connection-type", "tls")
                names = [name for name, used in (("password", "password" in kind), ("cert-pass", kind != "password" and "cert-pass-flags" in data)) if used] or ["password"]
        else:
            names = named or [name for name in SECRETS.get(section, []) if name != "pin"]
        plain_names = {"identity", "gateway"}
        return [{"name": name, "secret": name not in plain_names, "value": plain(found.get(name, "")) if name in plain_names else ""} for name in names]

    def drop_prompt(self, key, name=AGENT + ".UserCanceled"):
        prompt = self.prompts.pop(key, None)
        if prompt:
            if self.running:
                self.bus.refuse(prompt["message"], name)
            say("closed", id=key)

    def do_answer(self, request):
        key = request["prompt"]
        prompt = self.prompts.get(key)
        if not prompt:
            return
        if request.get("values") is None:
            for job in self.jobs:
                if job["profile"] == prompt["path"]:
                    job["cancelled"] = True
            return self.drop_prompt(key)
        del self.prompts[key]
        section = prompt["section"]
        values = request["values"]
        if section == "vpn":
            reply = {"secrets": Variant("a{ss}", values)}
        elif section == "wireguard":
            reply = {name: Variant("s", value) for name, value in values.items() if not name.startswith("peers.")}
            peers = [{"public-key": Variant("s", name[6:].rpartition(".")[0]), "preshared-key": Variant("s", value)} for name, value in values.items() if name.startswith("peers.")]
            if peers:
                reply["peers"] = Variant("aa{sv}", peers)
        else:
            reply = {name: Variant("s", value) for name, value in values.items()}
        self.bus.reply(prompt["message"], "a{sa{sv}}", ({section: reply},))
        say("closed", id=key)

    def find(self, uuid):
        for path, settings in self.profiles.items():
            if plain(settings["connection"]["uuid"]) == uuid:
                return path
        raise Refused("missing")

    def active_of(self, profile):
        return [path for path, found in self.objects.items() if found.get(ACTIVE, {}).get("Connection") == profile]

    def error(self, number):
        def failed(error):
            name = error.name.rpartition(".")[2]
            text = error.text
            if "ermission" in name or "NotAuthorized" in name or "ccessDenied" in name:
                known = "permission"
            elif "service" in text and "not installed" in text or "MissingPlugin" in name:
                known = "plugin"
            elif "not available" in text:
                known = "unavailable"
            elif name in ("UnknownDevice", "UnknownConnection", "UnknownObject"):
                known = "missing"
            else:
                known = "other"
            self.answer(number, known, text=text)
        return failed

    def run(self, request):
        number = request.get("id")
        try:
            getattr(self, "do_" + request["do"])(request)
        except Refused as error:
            name, _, text = str(error).partition(" ")
            self.answer(number, name, text=text)
        except files.Unreadable as error:
            self.answer(number, "import", text=str(error))
        except OSError as error:
            self.answer(number, "other", text=error.strerror or "")
        except Exception as error:
            print(type(error).__name__, "in", request.get("do"), file=sys.stderr, flush=True)
            self.answer(number, "failed")

    def track(self, number, active, profile, device, fresh, uuid):
        job = {"id": number, "active": active, "profile": profile, "device": device, "fresh": fresh, "reason": None, "cancelled": False, "uuid": uuid}
        self.jobs.append(job)
        self.bus.call(NM, active, PROPS, "Get", "ss", (ACTIVE, "State"), lambda state: self.settle(job, state.value, 0), lambda error: self.finish(job, job["reason"] or "failed"))

    def do_connect(self, request):
        profile = self.find(request["uuid"])
        device = request.get("device") or "/"
        done = lambda active: self.track(request["id"], active, profile, self.device_of(active) or device, False, request["uuid"])
        self.nm("", "ActivateConnection", "ooo", (profile, device, request.get("point") or "/"), done, self.error(request["id"]))

    def device_of(self, active):
        return (self.get(active, ACTIVE, "Devices") or [None])[0]

    def do_disconnect(self, request):
        for job in self.jobs:
            if job["profile"] in self.profiles and plain(self.profiles[job["profile"]]["connection"]["uuid"]) == request["uuid"]:
                job["cancelled"] = True
        actives = self.active_of(self.find(request["uuid"]))
        if not actives:
            return self.answer(request["id"])
        for active in actives[1:]:
            self.nm("", "DeactivateConnection", "o", (active,))
        self.nm("", "DeactivateConnection", "o", (actives[0],), lambda: self.answer(request["id"]), self.error(request["id"]))

    def overlay(self, settings, changes):
        for name, value in changes.items():
            section, _, key = name.partition(".")
            if not key:
                if value is None:
                    settings.pop(section, None)
                else:
                    settings.setdefault(section, {})
            elif value is None:
                settings.get(section, {}).pop(key, None)
            else:
                if section not in SCHEMA:
                    raise Refused("property")
                found = settings.setdefault(section, {})
                found[key] = from_json(section, key, value, found.get(key))
        for section, names in LEGACY.items():
            for old, new in names.items():
                if section in settings and (new in settings[section] or f"{section}.{new}" in changes):
                    settings[section].pop(old, None)
        if "802-11-wireless" in settings:
            settings["802-11-wireless"].pop("security", None)
        return settings

    def with_secrets(self, path, settings, done, failed):
        wanted = [section for section in settings if section in SECRETS and (section != "802-11-wireless-security" or profile_security(settings) not in ("owe", "eap", "eap192"))]
        left = set(wanted)
        merged = {section: dict(values) for section, values in settings.items()}
        problems = []

        def part(section):
            def got(found):
                for name, item in found.get(section, {}).items():
                    if section == "wireguard" and name == "peers":
                        keys = {plain(peer["public-key"]): peer for peer in item.value}
                        for peer in merged[section]["peers"].value if "peers" in merged[section] else []:
                            peer.update({key: value for key, value in keys.get(plain(peer["public-key"]), {}).items() if key == "preshared-key"})
                    else:
                        merged[section][name] = item
                finished(section)
            return got

        def finished(section, error=None):
            left.discard(section)
            if error and "NoSecrets" not in error.name and "InvalidSetting" not in error.name and "SettingNotFound" not in error.name:
                problems.append(error)
            if not left:
                failed(problems[0]) if problems else done(merged)

        for section in wanted:
            self.bus.call(NM, path, PROFILE, "GetSecrets", "s", (section,), part(section), lambda error, section=section: finished(section, error))
        if not wanted:
            done(merged)

    def do_get(self, request):
        path = self.find(request["uuid"])
        settings = self.profiles[path]
        done = lambda found: self.answer(request["id"], settings=readable(found))
        if request.get("secrets"):
            self.with_secrets(path, settings, done, self.error(request["id"]))
        else:
            done(settings)

    def do_schema(self, request):
        self.answer(request["id"], schema=SCHEMA)

    def do_save(self, request):
        uuid = request.get("uuid")
        changes = request["changes"]
        if not uuid:
            settings = {"connection": {"uuid": Variant("s", str(uuids.uuid4()))}}
            self.overlay(settings, changes)
            return self.add(request, settings)
        path = self.find(uuid)

        def merged(settings):
            had = has_secrets(settings)
            try:
                self.overlay(settings, changes)
            except Refused as error:
                name, _, text = str(error).partition(" ")
                return self.answer(request["id"], name, text=text)
            flags = 2 if request.get("temporary") else 1
            done = lambda *result: self.saved(request, uuid)
            clear = lambda result: self.bus.call(NM, path, PROFILE, "ClearSecrets", done=done, failed=self.error(request["id"]))
            self.bus.call(NM, path, PROFILE, "Update2", "a{sa{sv}}ua{sv}", (settings, flags, {}), clear if had and not has_secrets(settings) else done, self.error(request["id"]))
        self.with_secrets(path, self.profiles[path], merged, self.error(request["id"]))

    def saved(self, request, uuid):
        if request.get("activate"):
            self.do_connect({"id": request["id"], "uuid": uuid, "device": request.get("device"), "point": request.get("point")})
        else:
            self.answer(request["id"], uuid=uuid)

    def add(self, request, settings):
        uuid = plain(settings["connection"]["uuid"])
        if request.get("activate"):
            device = request.get("device") or "/"
            options = {"persist": Variant("s", "memory" if request.get("temporary") else "disk")}
            done = lambda profile, active, result: self.track(request["id"], active, profile, device, request.get("fresh", False), uuid)
            self.nm("", "AddAndActivateConnection2", "a{sa{sv}}ooa{sv}", (settings, device, request.get("point") or "/", options), done, self.error(request["id"]))
        else:
            flags = 2 if request.get("temporary") else 1
            self.nm("Settings", "AddConnection2", "a{sa{sv}}ua{sv}", (settings, flags, {}), lambda path, result: self.answer(request["id"], uuid=uuid), self.error(request["id"]))

    def do_delete(self, request):
        self.bus.call(NM, self.find(request["uuid"]), PROFILE, "Delete", done=lambda: self.answer(request["id"]), failed=self.error(request["id"]))

    def do_clone(self, request):
        path = self.find(request["uuid"])

        def done(settings):
            settings["connection"]["uuid"] = Variant("s", str(uuids.uuid4()))
            settings["connection"]["id"] = Variant("s", request["name"])
            settings["connection"].pop("timestamp", None)
            self.overlay(settings, {})
            self.add({"id": request["id"]}, settings)
        self.with_secrets(path, self.profiles[path], done, self.error(request["id"]))

    def do_share(self, request):
        path = self.find(request["uuid"])

        def done(found):
            wifi = found["802-11-wireless"]
            kind = profile_security(found)
            section = found.get("802-11-wireless-security", {})
            password = plain(section.get("psk" if kind in ("psk", "sae") else "wep-key0", ""))
            name = show_bytes("802-11-wireless", "ssid", wifi["ssid"].value)
            escape = lambda text: re.sub(r'([\\;,:"])', r"\\\1", text)
            code = {"psk": "WPA", "sae": "WPA", "wep": "WEP"}.get(kind, "nopass")
            text = f"WIFI:T:{code};S:{escape(name)};" + (f"P:{escape(password)};" if password else "") + ("H:true;" if plain(wifi.get("hidden")) else "") + ";"
            self.answer(request["id"], name=name, password=password, code=qr.encode(text.encode()) if kind in ("psk", "sae", "wep", "open", "owe") else [])
        self.with_secrets(path, self.profiles[path], done, self.error(request["id"]))

    def do_import(self, request):
        changes = files.read(request["path"])
        settings = {"connection": {"uuid": Variant("s", str(uuids.uuid4()))}}
        self.add(request, self.overlay(settings, changes))

    def do_export(self, request):
        path = self.find(request["uuid"])

        def done(found):
            try:
                files.write(request["path"], readable(found))
            except files.Unreadable as error:
                return self.answer(request["id"], "export", text=str(error))
            except OSError as error:
                return self.answer(request["id"], "other", text=error.strerror or "")
            self.answer(request["id"])
        self.with_secrets(path, self.profiles[path], done, self.error(request["id"]))

    def do_scan(self, request):
        self.wants_scan = request.get("on", self.wants_scan)
        if self.wants_scan or request.get("now"):
            self.scan(request.get("hidden"))

    def scan(self, name=None, quiet=False):
        options = {"ssids": Variant("aay", [name.encode()])} if name else {}
        for path, found in self.objects.items():
            if DEVICE + ".Wireless" in found and found.get(DEVICE, {}).get("State", 0) >= 30:
                wifi = found[DEVICE + ".Wireless"]
                self.scanning[path] = (None if quiet and wifi.get("AccessPoints") else wifi.get("LastScan"), time.monotonic())
                self.bus.call(NM, path, DEVICE + ".Wireless", "RequestScan", "a{sv}", (options,), failed=lambda error, path=path: self.scanned(path))
        self.dirty = True

    def look(self, paths):
        if self.wants_scan:
            for path in paths:
                self.scanning[path] = (self.get(path, DEVICE + ".Wireless", "LastScan"), time.monotonic())

    def scanned(self, path):
        self.scanning[path] = (None, self.scanning[path][1])
        self.dirty = True

    def is_scanning(self, path):
        before, since = self.scanning.get(path, (None, 0))
        return before is not None and before == self.get(path, DEVICE + ".Wireless", "LastScan") and time.monotonic() - since < SCAN

    def set(self, request, path, iface, name, sig, value):
        def done():
            self.answer(request["id"])
        self.bus.call(NM, path, PROPS, "Set", "ssv", (iface, name, Variant(sig, value)), done, self.error(request["id"]))

    def do_radio(self, request):
        self.set(request, ROOT, NM, {"wifi": "WirelessEnabled", "wwan": "WwanEnabled"}[request["name"]], "b", request["on"])

    def do_networking(self, request):
        self.nm("", "Enable", "b", (request["on"],), lambda: self.answer(request["id"]), self.error(request["id"]))

    def do_checking(self, request):
        self.set(request, ROOT, NM, "ConnectivityCheckEnabled", "b", request["on"])

    def do_check(self, request):
        self.nm("", "CheckConnectivity", done=lambda state: self.answer(request["id"]), failed=self.error(request["id"]))

    def do_hostname(self, request):
        self.nm("Settings", "SaveHostname", "s", (request["name"],), lambda: self.answer(request["id"]), self.error(request["id"]))

    def do_device(self, request):
        path = request["device"]
        action = request["action"]
        if action in ("managed", "auto"):
            return self.set(request, path, DEVICE, {"managed": "Managed", "auto": "Autoconnect"}[action], "b", request["on"])
        done = lambda *values: self.answer(request["id"])
        if action == "connect":
            return self.nm("", "ActivateConnection", "ooo", ("/", path, "/"), lambda active: self.track(request["id"], active, self.get(active, ACTIVE, "Connection"), path, False, ""), self.error(request["id"]))
        if action == "reapply":
            return self.bus.call(NM, path, DEVICE, "Reapply", "a{sa{sv}}tu", ({}, 0, 0), done, self.error(request["id"]))
        self.bus.call(NM, path, DEVICE, {"disconnect": "Disconnect", "delete": "Delete"}[action], done=done, failed=self.error(request["id"]))

    def addresses(self, path, iface):
        found = self.objects.get(path, {}).get(iface)
        if not found:
            return None
        return {
            "addresses": [f"{row.get('address')}/{row.get('prefix')}" for row in found.get("AddressData", [])],
            "gateway": found.get("Gateway", ""),
            "dns": [row.get("address", "") for row in found.get("NameserverData", [])] if "NameserverData" in found else [socket.inet_ntop(socket.AF_INET6, bytes(row)) for row in found.get("Nameservers", [])],
            "domains": found.get("Domains", []) + found.get("Searches", []),
            "routes": [f"{row.get('dest')}/{row.get('prefix')}" + (f" {row['next-hop']}" if "next-hop" in row else "") for row in found.get("RouteData", [])],
        }

    def device(self, path):
        base = self.objects[path][DEVICE]
        kind = KINDS.get(base.get("DeviceType"), "generic")
        wired = self.objects[path].get(DEVICE + ".Wired", {})
        active = base.get("ActiveConnection", "/")
        return {
            "path": path, "name": base.get("Interface", ""), "kind": kind, "state": base.get("State", 0),
            "managed": base.get("Managed", False), "auto": base.get("Autoconnect", False), "driver": base.get("Driver", ""),
            "mac": base.get("HwAddress", ""), "mtu": base.get("Mtu", 0), "real": base.get("Real", True),
            "virtual": base.get("Capabilities", 0) & 4 != 0, "carrier": wired.get("Carrier", True), "speed": wired.get("Speed", 0),
            "usb": "/usb" in base.get("Udi", ""), "uuid": self.get(active, ACTIVE, "Uuid", ""), "connection": self.get(active, ACTIVE, "Id", ""),
            "available": [plain(self.profiles[item]["connection"]["uuid"]) for item in base.get("AvailableConnections", []) if item in self.profiles],
            "ip4": self.addresses(base.get("Ip4Config"), NM + ".IP4Config"), "ip6": self.addresses(base.get("Ip6Config"), NM + ".IP6Config"),
            "neighbours": [{"port": str(row.get("port-id", "")), "name": str(row.get("system-name", "") or row.get("chassis-id", "")), "text": str(row.get("system-description", ""))} for row in base.get("LldpNeighbors", [])],
        }

    def networks(self, path, device):
        wifi = self.objects[path].get(DEVICE + ".Wireless", {})
        current = wifi.get("ActiveAccessPoint", "/")
        saved = []
        for settings in self.profiles.values():
            if "802-11-wireless" not in settings or plain(settings["802-11-wireless"].get("mode", "infrastructure")) not in ("infrastructure", ""):
                continue
            bound = plain(settings["connection"].get("interface-name", ""))
            if not bound or bound == device["name"]:
                saved.append((settings["802-11-wireless"]["ssid"].value, profile_security(settings), plain(settings["connection"].get("timestamp", 0)), plain(settings["connection"]["uuid"])))
        saved.sort(key=lambda row: -row[2])
        found = {}
        for point in wifi.get("AccessPoints", []):
            info = self.objects.get(point, {}).get(POINT)
            if not info or not info.get("Ssid"):
                continue
            raw = bytes(info["Ssid"])
            if not raw.strip(b"\0"):
                continue
            kind = security(info.get("Flags", 0), info.get("WpaFlags", 0), info.get("RsnFlags", 0))
            network = found.setdefault((raw, kind), {
                "id": raw.hex() + kind, "name": show_bytes("", "ssid", raw), "security": kind, "strength": 0, "points": [], "active": False,
                "saved": [row[3] for row in saved if row[0] == raw and fits(row[1], kind)],
            })
            network["active"] = network["active"] or point == current
            network["points"].append({"path": point, "bssid": info.get("HwAddress", ""), "frequency": info.get("Frequency", 0), "strength": info.get("Strength", 0), "rate": info.get("MaxBitrate", 0) // 1000, "width": info.get("Bandwidth", 0), "active": point == current})
        for network in found.values():
            network["points"].sort(key=lambda point: (not point["active"], -point["strength"]))
            network["strength"] = network["points"][0]["strength"]
        return {"rate": wifi.get("Bitrate", 0) // 1000, "scanning": self.is_scanning(path), "ap": bool(wifi.get("WirelessCapabilities", 0) & 0x40), "networks": sorted(found.values(), key=lambda network: (network["name"].lower(), network["id"]))}

    def profile(self, path):
        settings = self.profiles[path]
        base = {key: plain(item) for key, item in settings["connection"].items()}
        info = self.objects.get(path, {}).get(PROFILE, {})
        actives = [self.objects[item][ACTIVE] for item in self.active_of(path)]
        active = next((item for item in actives if item.get("State") in (1, 2)), None)
        service = plain(settings.get("vpn", {}).get("service-type", ""))
        return {
            "uuid": base["uuid"], "name": base["id"], "type": base.get("type", ""), "auto": base.get("autoconnect", True), "interface": base.get("interface-name", ""),
            "used": base.get("timestamp", 0), "service": service.rpartition(".")[2], "mode": plain(settings.get("802-11-wireless", {}).get("mode", "")), "controller": base.get("controller", base.get("master", "")),
            "temporary": info.get("Flags", 0) & 1 != 0, "file": info.get("Filename", ""),
            "state": active.get("State") if active else 0, "device": next(iter(active.get("Devices", [])), "") if active else "",
            "external": bool(active and active.get("StateFlags", 0) & 0x80), "ip4": self.addresses(active.get("Ip4Config"), NM + ".IP4Config") if active else None,
            "ip6": self.addresses(active.get("Ip6Config"), NM + ".IP6Config") if active else None,
        }

    def emit(self):
        self.dirty = False
        if not self.running:
            return say("state", running=False)
        base = self.objects.get(ROOT, {}).get(NM, {})
        settings = self.objects.get(SETTINGS, {}).get(NM + ".Settings", {})
        devices = []
        for path, found in self.objects.items():
            if DEVICE in found and KINDS.get(found[DEVICE].get("DeviceType")) not in ("loopback", "wifi-p2p"):
                device = self.device(path)
                if device["kind"] == "wifi":
                    device["wifi"] = self.networks(path, device)
                devices.append(device)
        say("state", running=True, version=base.get("Version", ""), networking=base.get("NetworkingEnabled", True),
            wifi=base.get("WirelessEnabled", False), wifiSwitch=base.get("WirelessHardwareEnabled", True), wwan=base.get("WwanEnabled", False),
            connectivity=base.get("Connectivity", 0), checks=base.get("ConnectivityCheckAvailable", False), checking=base.get("ConnectivityCheckEnabled", False),
            primary=self.get(base.get("PrimaryConnection", "/"), ACTIVE, "Uuid", ""), hostname=settings.get("Hostname", ""), editable=settings.get("CanModify", True),
            permissions=self.permissions,
            devices=sorted(devices, key=lambda device: (device["usb"], device["name"])),
            profiles=sorted((self.profile(path) for path in self.profiles if path in self.objects), key=lambda profile: profile["name"].lower()))

    def rescan(self):
        if self.wait() == 0:
            self.scan(quiet=True)

    def wait(self):
        if not self.wants_scan or not self.running:
            return None
        last = [self.scanning.get(path, (None, 0))[1] for path, found in self.objects.items() if DEVICE + ".Wireless" in found and found.get(DEVICE, {}).get("State", 0) >= 30]
        return max(0, SCAN - time.monotonic() + min(last)) if last else None


def listen(manager):
    pending = b""
    while True:
        ready = select.select([manager.bus.socket, 0], [], [], 0 if manager.dirty else manager.wait())[0]
        if manager.bus.socket in ready:
            manager.bus.read()
        if 0 in ready:
            data = os.read(0, 1 << 20)
            if not data:
                return
            pending += data
            *lines, pending = pending.split(b"\n")
            for line in lines:
                manager.run(json.loads(line))
        manager.rescan()
        if not ready and manager.dirty:
            manager.emit()


def main():
    signal.signal(signal.SIGTERM, lambda *args: sys.exit())
    try:
        manager = Manager()
    except (OSError, BusError):
        return say("state", running=False)
    try:
        listen(manager)
    finally:
        manager.clean()


main()
