"""Testes do ci/vkey.py: a tradução das combinações e do texto em keycodes
evdev e máscaras xkb (o protocolo Wayland só roda no main(), na fumaça)."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import vkey  # noqa: E402


class ComboTest(unittest.TestCase):
    def test_combo_super_return(self):
        self.assertEqual(vkey.parse_combo("super+Return"), ([125], 0x40, 28))

    def test_combo_super_shift_1(self):
        self.assertEqual(vkey.parse_combo("super+shift+1"), ([125, 42], 0x41, 2))

    def test_combo_ctrl_alt_delete(self):
        self.assertEqual(vkey.parse_combo("ctrl+alt+Delete"), ([29, 56], 0x0C, 111))

    def test_combo_super_sozinho(self):
        self.assertEqual(vkey.parse_combo("super"), ([125], 0x40, None))

    def test_combo_desconhecido(self):
        with self.assertRaisesRegex(ValueError, "hyper"):
            vkey.parse_combo("hyper+q")

    def test_combo_tecla_desconhecida(self):
        with self.assertRaisesRegex(ValueError, "Menu"):
            vkey.parse_combo("super+Menu")

    def test_combo_duas_teclas(self):
        with self.assertRaisesRegex(ValueError, "a\\+b"):
            vkey.parse_combo("a+b")


class TextTest(unittest.TestCase):
    def test_texto(self):
        self.assertEqual(vkey.text_strokes("aB 1"), [(30, 0), (48, 0x01), (57, 0), (2, 0)])

    def test_texto_pontuacao(self):
        self.assertEqual(vkey.text_strokes("-./,"), [(12, 0), (52, 0), (53, 0), (51, 0)])

    def test_texto_fora(self):
        with self.assertRaisesRegex(ValueError, "ç"):
            vkey.text_strokes("fumaça")


if __name__ == "__main__":
    unittest.main()
