#!/usr/bin/env python3
"""Um teclado virtual (zwp_virtual_keyboard_v1, que o sway e o Hyprland têm),
falando o protocolo Wayland direto no socket, como o ci/vclick.py: a fumaça e
o job hypr digitam e mandam atalhos sem ferramenta de fora. Só a biblioteca
padrão; o keymap "us" completo vem do `xkbcli compile-keymap` (libxkbcommon).

Por que não o `wtype`: o Hyprland casa os binds pelo keycode no layout do
teclado, e o keymap mínimo que o wtype manda (um keycode inventado por
caractere) não dispara bind nenhum; as teclas chegam só como texto. Com o
keymap "us" completo e os keycodes evdev de verdade, o compositor traduz
como num teclado físico.

    ci/vkey.py key COMBO [COMBO...]   ex.: super+Return, super+shift+1, super
    ci/vkey.py type TEXTO             letras, dígitos, espaço e - . / ,

Cada COMBO é `mod+mod+tecla` ou só modificadores (`super` aperta e solta o
Super sozinho). Modificadores: super, shift, ctrl, alt. Um nome desconhecido
ou um caractere fora da lista sai com código 2 antes de mandar qualquer tecla.
"""

import array
import os
import socket
import struct
import subprocess
import sys
import time

# Keycodes evdev (linux/input-event-codes.h) e o bit de cada modificador na
# máscara xkb do keymap "us" (Shift, Control, Mod1, Mod4).
MODIFIERS = {
    "super": (125, 0x40),
    "shift": (42, 0x01),
    "ctrl": (29, 0x04),
    "alt": (56, 0x08),
}
KEYS = {
    "Escape": 1,
    "minus": 12,
    "BackSpace": 14,
    "Tab": 15,
    "Return": 28,
    "comma": 51,
    "period": 52,
    "slash": 53,
    "space": 57,
    "Print": 99,
    "Home": 102,
    "Up": 103,
    "Left": 105,
    "Right": 106,
    "End": 107,
    "Down": 108,
    "Delete": 111,
}
KEYS.update({str(d): 2 + (d - 1) for d in range(1, 10)})
KEYS["0"] = 11
for row, first in (("qwertyuiop", 16), ("asdfghjkl", 30), ("zxcvbnm", 44)):
    KEYS.update({c: first + i for i, c in enumerate(row)})
KEYS.update({f"F{i}": 58 + i for i in range(1, 11)})
KEYS.update({"F11": 87, "F12": 88})
# O texto: o caractere e a tecla que o produz sem modificador.
CHARS = {" ": "space", "-": "minus", ".": "period", "/": "slash", ",": "comma"}


def parse_combo(text):
    """`mod+mod+tecla` -> (keycodes dos modificadores, máscara xkb, keycode
    da tecla ou None para modificador sozinho)."""
    mods, mask, key = [], 0, None
    for part in text.split("+"):
        if part in MODIFIERS:
            code, bit = MODIFIERS[part]
            mods.append(code)
            mask |= bit
        elif part in KEYS:
            if key is not None:
                raise ValueError(f"duas teclas que não são modificadores em {text!r}")
            key = KEYS[part]
        else:
            raise ValueError(f"tecla desconhecida {part!r} em {text!r}")
    return mods, mask, key


def text_strokes(text):
    """O texto -> [(keycode, máscara)]: maiúscula leva o Shift (0x01)."""
    strokes = []
    for c in text:
        if c in CHARS:
            strokes.append((KEYS[CHARS[c]], 0))
        elif c.isascii() and c.isalnum():
            strokes.append((KEYS[c.lower()], 0x01 if c.isupper() else 0))
        else:
            raise ValueError(f"caractere fora do teclado virtual: {c!r}")
    return strokes


class Wayland:
    """O mínimo do protocolo: mandar pedidos (com fd, para o keymap) e ler os
    eventos até o `done` de um wl_callback."""

    def __init__(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"]))
        self.buf = b""

    def send(self, obj, op, payload=b"", fds=None):
        msg = struct.pack("<II", obj, ((8 + len(payload)) << 16) | op) + payload
        if fds:
            self.sock.sendmsg([msg], [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", fds))])
        else:
            self.sock.sendall(msg)

    def read_events(self, until_sync):
        events = []
        while True:
            while len(self.buf) < 8:
                self.buf += self.recv()
            obj, word = struct.unpack("<II", self.buf[:8])
            size, op = word >> 16, word & 0xFFFF
            while len(self.buf) < size:
                self.buf += self.recv()
            events.append((obj, op, self.buf[8:size]))
            self.buf = self.buf[size:]
            if obj == until_sync and op == 0:
                return events

    def recv(self):
        data = self.sock.recv(4096)
        if not data:
            sys.exit("o compositor fechou a conexão")
        return data


def wstr(s):
    b = s.encode() + b"\0"
    pad = (4 - len(b) % 4) % 4
    return struct.pack("<I", len(b)) + b + b"\0" * pad


def now():
    return int(time.monotonic() * 1000) & 0xFFFFFFFF


def main(argv):
    if len(argv) < 2 or argv[0] not in ("key", "type"):
        print(__doc__, file=sys.stderr)
        return 2
    # Tudo validado antes de abrir o socket: nada sai pela metade.
    try:
        if argv[0] == "key":
            combos = [parse_combo(c) for c in argv[1:]]
        else:
            combos = [([42] if mask else [], mask, code) for code, mask in text_strokes(" ".join(argv[1:]))]
    except ValueError as e:
        print(f"ci/vkey.py: {e}", file=sys.stderr)
        return 2

    keymap = (
        subprocess.run(["xkbcli", "compile-keymap", "--layout", "us"], capture_output=True, check=True).stdout + b"\0"
    )
    fd = os.memfd_create("keymap")
    os.write(fd, keymap)

    wl = Wayland()
    wl.send(1, 1, struct.pack("<I", 2))  # get_registry -> 2
    wl.send(1, 0, struct.pack("<I", 3))  # sync -> 3
    globals_ = {}
    for obj, op, data in wl.read_events(3):
        if obj == 2 and op == 0:
            name, n = struct.unpack("<II", data[:8])
            globals_.setdefault(data[8 : 8 + n - 1].decode(), name)
    if "zwp_virtual_keyboard_manager_v1" not in globals_:
        sys.exit("sem zwp_virtual_keyboard_manager_v1")
    if "wl_seat" not in globals_:
        sys.exit("sem wl_seat")
    wl.send(2, 0, struct.pack("<I", globals_["wl_seat"]) + wstr("wl_seat") + struct.pack("<II", 1, 4))
    manager = globals_["zwp_virtual_keyboard_manager_v1"]
    wl.send(2, 0, struct.pack("<I", manager) + wstr("zwp_virtual_keyboard_manager_v1") + struct.pack("<II", 1, 5))
    wl.send(5, 0, struct.pack("<II", 4, 6))  # create_virtual_keyboard(seat 4) -> 6
    wl.send(6, 0, struct.pack("<II", 1, len(keymap)), [fd])  # keymap(XKB_V1, fd, tamanho)
    os.close(fd)
    wl.send(1, 0, struct.pack("<I", 7))
    wl.read_events(7)
    # O compositor troca o keymap do seat: um respiro antes da primeira tecla.
    time.sleep(0.2)

    def key(code, pressed):
        wl.send(6, 1, struct.pack("<III", now(), code, 1 if pressed else 0))
        time.sleep(0.05)

    def modifiers(mask):
        wl.send(6, 2, struct.pack("<IIII", mask, 0, 0, 0))
        time.sleep(0.05)

    for mods, mask, code in combos:
        for m in mods:
            key(m, True)
        modifiers(mask)
        if code is not None:
            key(code, True)
            key(code, False)
        modifiers(0)
        for m in reversed(mods):
            key(m, False)
    wl.send(1, 0, struct.pack("<I", 8))
    wl.read_events(8)
    time.sleep(0.1)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
