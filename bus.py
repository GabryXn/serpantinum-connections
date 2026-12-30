import os
import socket
import struct

FIXED = {"y": ("B", 1), "n": ("h", 2), "q": ("H", 2), "i": ("i", 4), "u": ("I", 4), "x": ("q", 8), "t": ("Q", 8), "d": ("d", 8)}
ALIGN = {**{code: size for code, (_, size) in FIXED.items()}, "b": 4, "s": 4, "o": 4, "g": 1, "v": 1, "a": 4, "(": 8, "{": 8}


class Variant:
    __slots__ = ("sig", "value")

    def __init__(self, sig, value):
        self.sig = sig
        self.value = value


class BusError(Exception):
    def __init__(self, name, text=""):
        super().__init__(text or name)
        self.name = name
        self.text = text


def split(sig):
    parts = []
    at = 0
    while at < len(sig):
        start = at
        while sig[at] == "a":
            at += 1
        if sig[at] in "({":
            depth = 0
            while True:
                depth += sig[at] in "({"
                depth -= sig[at] in ")}"
                at += 1
                if depth == 0:
                    break
        else:
            at += 1
        parts.append(sig[start:at])
    return parts


def plain(value):
    if isinstance(value, Variant):
        return plain(value.value)
    if isinstance(value, dict):
        return {key: plain(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [plain(item) for item in value]
    return value


class Writer:
    def __init__(self):
        self.data = bytearray()

    def pad(self, size):
        self.data += b"\0" * (-len(self.data) % size)

    def put(self, sig, value):
        code = sig[0]
        self.pad(ALIGN[code])
        if code in FIXED:
            self.data += struct.pack("<" + FIXED[code][0], value)
        elif code == "b":
            self.data += struct.pack("<I", 1 if value else 0)
        elif code in "so":
            raw = value.encode("utf-8", "surrogateescape")
            self.data += struct.pack("<I", len(raw)) + raw + b"\0"
        elif code == "g":
            self.data += bytes([len(value)]) + value.encode() + b"\0"
        elif code == "v":
            self.put("g", value.sig)
            self.put(value.sig, value.value)
        elif code == "(":
            for part, item in zip(split(sig[1:-1]), value):
                self.put(part, item)
        elif code == "a":
            at = len(self.data)
            self.data += b"\0\0\0\0"
            inner = sig[1:]
            self.pad(ALIGN[inner[0]])
            start = len(self.data)
            if inner == "y":
                self.data += bytes(value)
            elif inner[0] == "{":
                key, item = split(inner[1:-1])
                for name, entry in value.items():
                    self.pad(8)
                    self.put(key, name)
                    self.put(item, entry)
            else:
                for item in value:
                    self.put(inner, item)
            self.data[at:at + 4] = struct.pack("<I", len(self.data) - start)


class Reader:
    def __init__(self, data, order):
        self.data = data
        self.order = order
        self.at = 0

    def take(self, size):
        start = self.at
        self.at += size
        if self.at > len(self.data):
            raise ValueError("short message")
        return self.data[start:self.at]

    def pad(self, size):
        self.at += -self.at % size

    def number(self, code, size):
        return struct.unpack(self.order + code, self.take(size))[0]

    def get(self, sig):
        code = sig[0]
        self.pad(ALIGN[code])
        if code in FIXED:
            return self.number(*FIXED[code])
        if code == "b":
            return self.number("I", 4) != 0
        if code in "so":
            text = self.take(self.number("I", 4)).decode("utf-8", "replace")
            self.take(1)
            return text
        if code == "g":
            text = self.take(self.number("B", 1)).decode()
            self.take(1)
            return text
        if code == "v":
            inner = self.get("g")
            return Variant(inner, self.get(inner))
        if code == "(":
            return tuple(self.get(part) for part in split(sig[1:-1]))
        size = self.number("I", 4)
        inner = sig[1:]
        self.pad(ALIGN[inner[0]])
        end = self.at + size
        if inner == "y":
            return bytes(self.take(size))
        if inner[0] == "{":
            key, item = split(inner[1:-1])
            found = {}
            while self.at < end:
                self.pad(8)
                name = self.get(key)
                found[name] = self.get(item)
            return found
        found = []
        while self.at < end:
            found.append(self.get(inner))
        return found


class Bus:
    def __init__(self):
        address = os.environ.get("DBUS_SYSTEM_BUS_ADDRESS", "unix:path=/run/dbus/system_bus_socket")
        options = dict(part.split("=", 1) for part in address.split(";")[0].removeprefix("unix:").split(",") if "=" in part)
        self.socket = socket.socket(socket.AF_UNIX)
        self.socket.connect(options["path"] if "path" in options else "\0" + options["abstract"])
        self.socket.sendall(b"\0AUTH EXTERNAL " + str(os.getuid()).encode().hex().encode() + b"\r\n")
        if not self.socket.recv(512).startswith(b"OK"):
            raise BusError("refused")
        self.socket.sendall(b"BEGIN\r\n")
        self.serial = 0
        self.waiting = {}
        self.buffer = bytearray()
        self.on_signal = None
        self.on_call = None
        self.name = self.ask("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "Hello")[0]

    def send(self, kind, headers, sig="", args=(), flags=0):
        self.serial += 1
        body = Writer()
        for part, value in zip(split(sig), args):
            body.put(part, value)
        if sig:
            headers = {**headers, 8: Variant("g", sig)}
        head = Writer()
        head.data += b"l" + bytes([kind, flags, 1]) + struct.pack("<II", len(body.data), self.serial)
        head.put("a(yv)", list(headers.items()))
        head.pad(8)
        self.socket.sendall(bytes(head.data + body.data))
        return self.serial

    def call(self, dest, path, iface, member, sig="", args=(), done=None, failed=None):
        headers = {1: Variant("o", path), 2: Variant("s", iface), 3: Variant("s", member), 6: Variant("s", dest)}
        serial = self.send(1, headers, sig, args, 4)
        self.waiting[serial] = (done, failed)

    def ask(self, *message):
        result = []
        self.call(*message, done=lambda *values: result.append(values), failed=result.append)
        while not result:
            self.read()
        if isinstance(result[0], BusError):
            raise result[0]
        return result[0]

    def reply(self, message, sig="", args=()):
        self.send(2, {5: Variant("u", message["serial"]), 6: Variant("s", message["sender"])}, sig, args)

    def refuse(self, message, name, text=""):
        self.send(3, {4: Variant("s", name), 5: Variant("u", message["serial"]), 6: Variant("s", message["sender"])}, "s", (text,))

    def read(self):
        data = self.socket.recv(262144)
        if not data:
            raise BusError("closed")
        self.buffer += data
        while len(self.buffer) >= 16:
            order = "<" if self.buffer[0] == ord("l") else ">"
            body, serial, fields = struct.unpack(order + "III", self.buffer[4:16])
            start = 16 + fields + (-fields % 8)
            if len(self.buffer) < start + body:
                break
            message = bytes(self.buffer[:start + body])
            del self.buffer[:start + body]
            self.handle(message, order, serial, start)

    def handle(self, message, order, serial, start):
        head = Reader(message, order)
        head.at = 12
        headers = {code: item.value for code, item in head.get("a(yv)")}
        reader = Reader(message[start:], order)
        args = [reader.get(part) for part in split(headers.get(8, ""))]
        kind = message[1]
        if kind in (2, 3):
            done, failed = self.waiting.pop(headers.get(5), (None, None))
            if kind == 2 and done:
                done(*args)
            elif kind == 3 and failed:
                failed(BusError(headers.get(4, ""), args[0] if args and isinstance(args[0], str) else ""))
        elif kind == 4 and self.on_signal:
            self.on_signal(headers.get(1), headers.get(2), headers.get(3), args)
        elif kind == 1:
            info = {"serial": serial, "sender": headers.get(7), "path": headers.get(1), "iface": headers.get(2), "member": headers.get(3)}
            if self.on_call:
                self.on_call(info, args)
