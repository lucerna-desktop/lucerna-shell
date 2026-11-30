"""Testes do ci/vkms-card.sh com um sysfs e um /dev falsos: o card do vkms
achado pelo driver, qualquer que seja o número (no runner do GitHub, o
hyperv_drm da VM fica ao lado)."""

import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "vkms-card.sh"


class VkmsCardTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.sys = self.root / "sys"
        self.dev = self.root / "dev"
        (self.sys / "class/drm").mkdir(parents=True)
        (self.dev / "dri").mkdir(parents=True)

    def tearDown(self):
        self.tmp.cleanup()

    def node(self, name, driver, dev=True, device_name=None):
        """Um nó do DRM no sysfs falso, ligado ao driver; com `dev`, o nó em
        /dev/dri também. `device_name`: o nome do dispositivo (o vkms dos
        kernels novos é um dispositivo faux, /sys/devices/faux/vkms, com o
        driver faux_driver)."""
        drv = self.sys / "bus/platform/drivers" / driver
        drv.mkdir(parents=True, exist_ok=True)
        device = self.sys / "devices" / name / (device_name or name)
        device.mkdir(parents=True)
        (device / "driver").symlink_to(drv)
        (self.sys / "class/drm" / name).mkdir()
        (self.sys / "class/drm" / name / "device").symlink_to(device)
        if dev:
            (self.dev / "dri" / name).touch()

    def run_card_full(self):
        r = subprocess.run(["bash", str(SCRIPT), str(self.sys), str(self.dev)], capture_output=True, text=True)
        return r.returncode, r.stdout, r.stderr

    def run_card(self):
        code, out, _ = self.run_card_full()
        # Os caminhos saem com o /dev de verdade ("/dev/dri/<nó>").
        return code, out

    def test_vkms_depois_do_hyperv(self):
        self.node("card0", "hyperv_drm")
        self.node("card1", "vkms")
        self.assertEqual(self.run_card(), (0, "/dev/dri/card1\n"))

    def test_vkms_faux(self):  # o do runner: card0 faux/vkms, card1 hyperv_drm
        self.node("card0", "faux_driver", device_name="vkms")
        self.node("card1", "hyperv_drm")
        self.assertEqual(self.run_card(), (0, "/dev/dri/card0\n"))

    def test_faux_de_outro(self):
        self.node("card0", "faux_driver", device_name="outro")
        self.assertEqual(self.run_card()[0], 1)

    def test_vkms_com_render(self):
        self.node("renderD128", "vkms")
        self.node("card0", "vkms")
        self.assertEqual(self.run_card(), (0, "/dev/dri/card0\n/dev/dri/renderD128\n"))

    def test_conector_ignorado(self):
        self.node("card1", "vkms")
        (self.sys / "class/drm/card1-Virtual-1").mkdir()
        self.assertEqual(self.run_card(), (0, "/dev/dri/card1\n"))

    def test_ordem_numerica(self):
        self.node("card10", "vkms")
        self.node("card2", "vkms")
        self.assertEqual(self.run_card(), (0, "/dev/dri/card2\n/dev/dri/card10\n"))

    def test_sem_no_em_dev(self):
        self.node("card1", "vkms", dev=False)
        self.assertEqual(self.run_card()[0], 1)

    def test_nenhum(self):
        self.node("card0", "hyperv_drm")
        code, _, err = self.run_card_full()
        self.assertEqual(code, 1)
        self.assertIn("nenhum card do vkms", err)


if __name__ == "__main__":
    unittest.main()
