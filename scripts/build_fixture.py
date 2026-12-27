"""Generate one fixed, hand-authored test vector; NOT a DTS or DTB parser."""
from pathlib import Path
from struct import pack

HERE = Path(__file__).resolve().parent.parent
BE = lambda *x: pack(">" + "I"*len(x), *x)
def aligned(raw):
    return raw + b"\0" * (-len(raw) % 4)
strings = b""
offsets = {}
def prop(name, value):
    global strings
    if name not in offsets:
        offsets[name] = len(strings)
        strings += name.encode() + b"\0"
    return BE(3, len(value), offsets[name]) + aligned(value)
def node(name, *parts):
    return BE(1) + aligned(name.encode()+b"\0") + b"".join(parts) + BE(2)
def fixed(name, voltage, phandle, *extra):
    return node(name, prop("compatible", b"regulator-fixed\0"),
                prop("phandle", BE(phandle)),
                prop("regulator-name", (name+"\0").encode()),
                prop("regulator-min-microvolt", BE(voltage)),
                prop("regulator-max-microvolt", BE(voltage)), *extra)
structure = node("", fixed("source", 5000000, 1, prop("status", b"disabled\0")),
                 fixed("regulator", 3300000, 2, prop("vin-supply", BE(1))),
                 node("example-load", prop("vdd-supply", BE(2)))) + BE(9)
reserve = bytes(16)
off_struct = 40 + len(reserve)
off_strings = off_struct + len(structure)
header = BE(0xd00dfeed, off_strings+len(strings), off_struct, off_strings,
            40, 17, 16, 0, len(strings), len(structure))
(HERE / "fixtures/disabled-source.dtb").write_bytes(header+reserve+structure+strings)
