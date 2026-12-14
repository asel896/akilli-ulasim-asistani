"""Durak grubu kontrolleri; gerçek veritabanı bağlantısı açılmaz."""

import unittest
from unittest.mock import MagicMock, patch

from fastapi import HTTPException

import durak_grubu


class DurakGrubuTestleri(unittest.TestCase):
    def setUp(self):
        self.baglanti = MagicMock()

        self.baglanti_ac = self.enterContext(
            patch.object(durak_grubu, "baglanti_ac")
        )
        self.baglanti_ac.return_value.__enter__.return_value = (
            self.baglanti
        )

        self.satirlari_ayarla([
            (
                "10947",
                "10947- ORNEK ERKEK YURDU",
                38.3463,
                38.4039,
            ),
            (
                "11028",
                "11028- ORNEK ERKEK YURDU",
                38.3465,
                38.4040,
            ),
        ])

    def satirlari_ayarla(self, satirlar):
        self.baglanti.execute.return_value.fetchall.return_value = (
            satirlar
        )

    def hata_bekle(self, kodlar, durum=422):
        with self.assertRaises(HTTPException) as yakalanan:
            durak_grubu.durak_grubunu_coz(kodlar)

        self.assertEqual(
            yakalanan.exception.status_code,
            durum,
        )

    def test_ayni_adli_iki_durak_birlikte_korunur(self):
        sonuc, hata = durak_grubu.durak_grubunu_coz(
            ["10947", "11028"]
        )

        self.assertIsNone(hata)
        self.assertEqual(
            sonuc["cozum_turu"],
            "durak_eslesmesi",
        )
        self.assertTrue(sonuc["durak_grubu_secildi"])
        self.assertEqual(sonuc["eslesme_sayisi"], 2)
        self.assertIsNone(sonuc["adres_koordinati"])

        adaylar = sonuc["durak_eslesmeleri"]

        self.assertEqual(len(adaylar), 2)
        self.assertEqual(
            {d["durak_kodu"] for d in adaylar},
            {"10947", "11028"},
        )
        self.assertEqual(
            {
                d["durak_kodu"]: (d["enlem"], d["boylam"])
                for d in adaylar
            },
            {
                "10947": (38.3463, 38.4039),
                "11028": (38.3465, 38.4040),
            },
        )

    def test_gecersiz_gruplar_veritabanina_gitmeden_reddedilir(self):
        gecersizler = [
            None,
            [],
            ["10947"],
            ["10947", "10947"],
            ["10947", "11028 OR 1=1"],
            ["10947", "abcde"],
            ["10947", None],
            ["10947", 11028],
            "10947,11028",
            [str(10000 + i) for i in range(51)],
        ]

        for kodlar in gecersizler:
            with self.subTest(kodlar=kodlar):
                self.hata_bekle(kodlar)

        self.baglanti_ac.assert_not_called()

    def test_bulunamayan_kod_sessizce_atilmaz(self):
        self.satirlari_ayarla([
            (
                "10947",
                "10947- ORNEK ERKEK YURDU",
                38.3463,
                38.4039,
            ),
        ])

        self.hata_bekle(["10947", "11028"])

    def test_farkli_adli_duraklar_birlestirilmez(self):
        self.satirlari_ayarla([
            ("10947", "10947- ALFA YURDU", 38.30, 38.30),
            ("11028", "11028- BETA YURDU", 38.31, 38.31),
        ])

        self.hata_bekle(["10947", "11028"])

    def test_farkli_numarali_duraklar_birlestirilmez(self):
        self.satirlari_ayarla([
            ("10947", "10947- ORNEK DURAK 1", 38.30, 38.30),
            ("11028", "11028- ORNEK DURAK 2", 38.31, 38.31),
        ])

        self.hata_bekle(["10947", "11028"])

    def test_veritabani_hatasi_bulunamadi_gibi_gizlenmez(self):
        self.baglanti_ac.side_effect = RuntimeError(
            "Kontrollu baglanti hatasi"
        )

        self.hata_bekle(
            ["10947", "11028"],
            durum=503,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)