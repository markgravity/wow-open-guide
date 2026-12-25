#!/usr/bin/env python3
"""Open Guide share codes outside the game: a small reference decoder / encoder (Python 3, standard library only).
It is the executable version of docs/format.md: port it to JavaScript for a website.

  python3 tools/og_code.py decode '<!OG1!...>'      prints the guide as JSON
  python3 tools/og_code.py encode guide.json          prints the share code
  python3 tools/og_code.py decode -  /  encode -      read from stdin

A code is  "!OG1!" + print6( raw_deflate( libserialize( guide ) ) ).
This tool does NOT validate the guide: the addon does that at import (Guide.lua), and a website should apply the same rules.
"""
import json
import struct
import sys
import zlib

PREFIX = "!OG1!"
OLD_PREFIX = "!GPF1!"   # codes made while the addon was called Guide Path Forever: the same format
ALPHABET = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()"
VALUE = {c: i for i, c in enumerate(ALPHABET)}


# --- layer 3: LibDeflate "EncodeForPrint" (6 bits per character, least significant bits first; not base64) -------------------
def print6_decode(text: str) -> bytes:
    out, acc, bits = bytearray(), 0, 0
    for ch in text:
        acc |= VALUE[ch] << bits
        bits += 6
        while bits >= 8:
            out.append(acc & 0xFF)
            acc >>= 8
            bits -= 8
    return bytes(out)  # left-over bits (< 8) are padding


def print6_encode(data: bytes) -> str:
    out, acc, bits = [], 0, 0
    for b in data:
        acc |= b << bits
        bits += 8
        while bits >= 6:
            out.append(ALPHABET[acc & 63])
            acc >>= 6
            bits -= 6
    if bits:
        out.append(ALPHABET[acc & 63])
    return "".join(out)


# --- layer 1: LibSerialize (version byte 1, then one object) -----------------------------------------------------------------
class Reader:
    def __init__(self, data: bytes):
        self.d, self.i = data, 0
        self.strings, self.tables = [], []  # back-references, in the order they were read (1-based in the format)

    def take(self, n: int) -> bytes:
        if self.i + n > len(self.d):
            raise ValueError("truncated data")
        b = self.d[self.i:self.i + n]
        self.i += n
        return b

    def uint(self, n: int) -> int:
        return int.from_bytes(self.take(n), "big")

    def string(self, n: int) -> str:
        s = self.take(n).decode("utf-8")
        if n > 2:  # only strings longer than 2 bytes are remembered
            self.strings.append(s)
        return s

    def array(self, n: int, into=None):
        if into is None:
            into = []
            self.tables.append(into)
            for _ in range(n):
                into.append(self.obj())
        else:  # the array part of a mixed table: keys 1..n
            for k in range(1, n + 1):
                into[k] = self.obj()
        return into

    def table(self, n: int, into=None):
        if into is None:
            into = {}
            self.tables.append(into)
        for _ in range(n):
            k = self.obj()
            into[k] = self.obj()
        return into

    def mixed(self, na: int, nm: int):
        t = {}
        self.tables.append(t)
        self.array(na, t)
        self.table(nm, t)
        return t

    def obj(self):
        b = self.uint(1)
        if b & 1:  # NNNN NNN1: 0..127
            return b >> 1
        if b & 3 == 2:  # CCCC TT10: small string / table with its count in the byte
            typ, count = (b >> 2) & 3, b >> 4
            if typ == 0:
                return self.string(count)
            if typ == 1:
                return self.table(count)
            if typ == 2:
                return self.array(count)
            return self.mixed((count & 3) + 1, (count >> 2) + 1)
        if b & 7 == 4:  # NNNN S100 + one byte: 12-bit number, S = negative
            n = ((self.uint(1) << 8) | b) >> 4
            return -n if b & 8 else n
        t = b >> 3  # TTTT T000
        if t == 0:
            return None
        if 1 <= t <= 8:  # 16 / 24 / 32 / 56-bit numbers, positive then negative
            n = self.uint({1: 2, 2: 2, 3: 3, 4: 3, 5: 4, 6: 4, 7: 7, 8: 7}[t])
            return -n if t % 2 == 0 else n
        if t == 9:
            return struct.unpack(">d", self.take(8))[0]
        if t in (10, 11):  # a float written as text ("55.9"), 11 = negative
            v = float(self.take(self.uint(1)).decode("ascii"))
            return -v if t == 11 else v
        if t == 12:
            return True
        if t == 13:
            return False
        if 14 <= t <= 16:
            return self.string(self.uint(t - 13))
        if 17 <= t <= 19:
            return self.table(self.uint(t - 16))
        if 20 <= t <= 22:
            return self.array(self.uint(t - 19))
        if 23 <= t <= 25:
            n = t - 22
            na = self.uint(n)
            return self.mixed(na, self.uint(n))
        if 26 <= t <= 28:
            return self.strings[self.uint(t - 25) - 1]
        return self.tables[self.uint(t - 28) - 1]  # 29..31


def deserialize(data: bytes):
    r = Reader(data)
    if r.uint(1) > 2:
        raise ValueError("unknown LibSerialize version")
    values = []
    while r.i < len(data):  # the guide, then (since addon 1.2) a map of extras; both share the back-references
        values.append(r.obj())
    guide = values[0]
    if len(values) > 1 and isinstance(guide, dict) and isinstance(values[1], dict) and "video" in values[1]:
        guide["video"] = values[1]["video"]
    return guide


def _count(out: bytearray, embedded: int, base: int, n: int):
    """a string / table header: count in the type byte when < 16, else type index base (+1, +2) and a 1-3 byte count"""
    if n < 16:
        out.append(n * 16 + embedded * 4 + 2)
    else:
        size = 1 if n < 256 else 2 if n < 65536 else 3
        out.append((base + size - 1) * 8)
        out += n.to_bytes(size, "big")


def _write(out: bytearray, v):
    if v is None:
        out.append(0)
    elif v is True:
        out.append(12 * 8)
    elif v is False:
        out.append(13 * 8)
    elif isinstance(v, (int, float)):
        if isinstance(v, float) and v.is_integer() and abs(v) < 2 ** 53:
            v = int(v)  # Lua has one number type: 4.0 is 4
        if isinstance(v, float):
            text = repr(abs(v))
            if len(text) < 7 and float(text) == abs(v):
                out.append((11 if v < 0 else 10) * 8)
                out.append(len(text))
                out += text.encode("ascii")
            else:
                out.append(9 * 8)
                out += struct.pack(">d", v)
        elif 0 <= v < 128:
            out.append(v * 2 + 1)
        elif -4096 < v < 4096:
            n = abs(v) * 16 + (8 if v < 0 else 0) + 4
            out += bytes((n & 0xFF, n >> 8))
        else:
            a = abs(v)
            size, pos = (2, 1) if a < 65536 else (3, 3) if a < 2 ** 24 else (4, 5) if a < 2 ** 32 else (7, 7)
            out.append((pos + (1 if v < 0 else 0)) * 8)
            out += a.to_bytes(size, "big")
    elif isinstance(v, str):
        b = v.encode("utf-8")
        _count(out, 0, 14, len(b))
        out += b
    elif isinstance(v, (list, tuple)):
        _count(out, 2, 20, len(v))
        for x in v:
            _write(out, x)
    elif isinstance(v, dict):
        _count(out, 1, 17, len(v))
        for k, x in v.items():
            _write(out, k)
            _write(out, x)
    else:
        raise TypeError(f"cannot serialize {type(v).__name__}")


def serialize(value) -> bytes:
    """No back-references are written: the reader does not need them (the addon's own codes use them and are shorter)."""
    out = bytearray([1])
    if isinstance(value, dict) and "video" in value:  # after the guide, where addons before 1.2 pass over it
        _write(out, {k: v for k, v in value.items() if k != "video"})
        _write(out, {"video": value["video"]})
    else:
        _write(out, value)
    return bytes(out)


# --- the code ------------------------------------------------------------------------------------------------------------
def decode(code: str):
    code = "".join(code.split())
    head = PREFIX if code.startswith(PREFIX) else OLD_PREFIX if code.startswith(OLD_PREFIX) else None
    if not head:
        raise ValueError("not an Open Guide code (starts with !OG1!)")
    packed = print6_decode(code[len(head):])
    raw = zlib.decompress(packed, -15)  # raw DEFLATE: no zlib / gzip header
    return deserialize(raw)


def encode(guide) -> str:
    c = zlib.compressobj(9, zlib.DEFLATED, -15)
    packed = c.compress(serialize(guide)) + c.flush()
    return PREFIX + print6_encode(packed)


def main(argv):
    if len(argv) != 3 or argv[1] not in ("decode", "encode"):
        sys.exit(__doc__)
    if argv[1] == "decode":
        text = sys.stdin.read() if argv[2] == "-" else argv[2]
        print(json.dumps(decode(text), indent=2, ensure_ascii=False))
    else:
        text = sys.stdin.read() if argv[2] == "-" else open(argv[2], encoding="utf-8").read()
        print(encode(json.loads(text)))


if __name__ == "__main__":
    main(sys.argv)
