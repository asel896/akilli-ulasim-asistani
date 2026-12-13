"""Çoklu durak adayları kaybolmamalı ve otomatik seçilmemeli.

Veritabanına, Gemini'ye veya harita servisine bağlanmaz.
main.py içindeki gerçek çözümleme işlevini ayrı çalıştırır.
"""

import ast
import re
import unittest
from pathlib import Path
from unittest.mock import Mock

from fastapi import HTTPException

from durak_eslestirme import eslestirme_metni


class DurakAdayRegresyonTestleri(unittest.TestCase):
    def setUp(self):
        kaynak = Path(__file__).with_name("main.py").read_text(
            encoding="utf-8-sig"
        )
        agac = ast.parse(kaynak)

        gerekenler = {
            "_konumu_coz_onceki",
            "durak_eslesmelerini_jsona_cevir",
        }

        dugumler = [
            dugum
            for dugum in agac.body
            if isinstance(dugum, ast.FunctionDef)
            and dugum.name in gerekenler
        ]

        self.assertEqual(
            {dugum.name for dugum in dugumler},
            gerekenler,
            "Testin çalıştıracağı işlevler main.py içinde bulunamadı.",
        )

        self.durak_ara = Mock()
        self.veritabani = Mock(
            side_effect=AssertionError(
                "Bu testte gerçek veritabanı açılmamalı."
            )
        )
        self.geocode = Mock(
            side_effect=AssertionError(
                "Açık durak aramasında harita servisi çağrılmamalı."
            )
        )
        self.katalog = Mock(
            side_effect=AssertionError(
                "Açık durak aramasında yer kataloğu çağrılmamalı."
            )
        )

        ortam = {
            "re": re,
            "HTTPException": HTTPException,
            "konum_turunu_belirle": Mock(return_value="durak"),
            "yer_cok_genel_mi": Mock(return_value=False),
            "metni_normalize_et": eslestirme_metni,
            "eslesme_metin_temizle": eslestirme_metni,
            "durak_ara": self.durak_ara,
            "baglanti_ac": self.veritabani,
            "adresi_geocode_et": self.geocode,
            "yer_ara": self.katalog,
        }

        exec(
            compile(
                ast.Module(body=dugumler, type_ignores=[]),
                "main.py",
                "exec",
            ),
            ortam,
        )

        self.coz = ortam["_konumu_coz_onceki"]

    def test_ayni_adli_duraklar_secime_sunulur(self):
        self.durak_ara.return_value = [
            (
                "10013",
                "VAKIFLAR BOLGE MUDURLUGU",
                38.30,
                38.25,
            ),
            (
                "10157",
                "VAKIFLAR BOLGE MUDURLUGU",
                38.31,
                38.26,
            ),
        ]

        sonuc, hata = self.coz(
            "Vakiflar Bolge Mudurlugu duragi",
            "durak",
        )

        self.assertEqual(
            sonuc["cozum_turu"],
            "yer_secimi_gerekli",
        )
        self.assertIsNotNone(hata)
        self.assertEqual(sonuc["eslesme_sayisi"], 2)
        self.assertTrue(sonuc["birden_fazla_eslesme"])

        adaylar = sonuc["durak_onerileri"]

        self.assertEqual(len(adaylar), 2)
        self.assertEqual(
            {aday["durak_kodu"] for aday in adaylar},
            {"10013", "10157"},
        )

        # Seçim ekranı ve harita için koordinatlar da korunmalı.
        self.assertEqual(
            {
                aday["durak_kodu"]: (
                    aday["enlem"],
                    aday["boylam"],
                )
                for aday in adaylar
            },
            {
                "10013": (38.30, 38.25),
                "10157": (38.31, 38.26),
            },
        )

        # Adaylar henüz seçilmiş durak veya adres değildir.
        self.assertEqual(sonuc["durak_eslesmeleri"], [])
        self.assertIsNone(sonuc["adres_koordinati"])

        self.veritabani.assert_not_called()
        self.geocode.assert_not_called()
        self.katalog.assert_not_called()

    def test_numarali_ayni_adli_adaylar_kaybolmaz(self):
        self.durak_ara.return_value = [
            ("10062", "YAZIHAN 10", 38.30, 38.20),
            ("10063", "YAZIHAN 10", 38.31, 38.21),
            ("10106", "YAZIHAN 10", 38.32, 38.22),
        ]

        sonuc, hata = self.coz(
            "Yazihan 10 duragi",
            "durak",
        )

        self.assertEqual(
            sonuc["cozum_turu"],
            "yer_secimi_gerekli",
        )
        self.assertIsNotNone(hata)
        self.assertEqual(sonuc["eslesme_sayisi"], 3)
        self.assertEqual(
            {
                aday["durak_kodu"]
                for aday in sonuc["durak_onerileri"]
            },
            {"10062", "10063", "10106"},
        )
        self.assertEqual(sonuc["durak_eslesmeleri"], [])
        self.assertIsNone(sonuc["adres_koordinati"])


if __name__ == "__main__":
    unittest.main(verbosity=2)