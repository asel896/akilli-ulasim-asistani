import unittest
from copy import deepcopy
from unittest.mock import Mock, patch

import konum_cozumu as akisi
from yer_aramasi import YerIndeksi
from motas_raporunu_uygula import uygulanabilir_plan


class GenelYerRegresyonTestleri(unittest.TestCase):
    def setUp(self):
        self.eski = Mock(
            return_value=(
                {"cozum_turu": "bulunamadi"},
                "Bulunamadi",
            )
        )

        self.yer_ara = self.enterContext(
            patch.object(
                akisi,
                "yer_ara",
                return_value={
                    "durum": "bulunamadi",
                    "yerler": [],
                },
            )
        )

        self.harita = self.enterContext(
            patch.object(
                akisi,
                "adres_adaylarini_bul",
                return_value=[
                    {"ad": "Ornek Kurum"},
                ],
            )
        )

        self.durak = self.enterContext(
            patch.object(
                akisi,
                "durak_ara",
                return_value=[
                    (
                        "10001",
                        "ORNEK KURUM",
                        38.3,
                        38.3,
                    ),
                ],
            )
        )

        self.kaydet = self.enterContext(
            patch.object(
                akisi,
                "harita_adaylarini_kaydet",
                return_value=[
                    {
                        "yer_id": 42,
                        "ad": "Ornek Kurum",
                        "adres": "Ornek adres",
                    },
                ],
            )
        )

        self.getir = self.enterContext(
            patch.object(
                akisi,
                "harita_yerini_getir",
                return_value=None,
            )
        )

    def coz(self, tercih="otomatik", yer_id=None):
        return akisi.konumu_coz_genel(
            "Ornek Kurum",
            tercih,
            yer_id,
            self.eski,
        )

    def test_yer_ve_durak_ayri_secime_sunulur(self):
        sonuc, hata = self.coz()

        self.assertEqual(
            sonuc["cozum_turu"],
            "yer_secimi_gerekli",
        )
        self.assertEqual(
            sonuc["yer_adaylari"][0]["yer_id"],
            42,
        )
        self.assertEqual(
            sonuc["durak_onerileri"][0]["durak_kodu"],
            "10001",
        )
        self.assertEqual(
            sonuc["eslesme_sayisi"],
            2,
        )
        self.assertIsNone(
            sonuc["adres_koordinati"]
        )
        self.eski.assert_not_called()

    def test_harita_yokken_durak_otomatik_secilmez(self):
        self.harita.return_value = []

        sonuc, hata = self.coz()

        self.assertEqual(
            sonuc["cozum_turu"],
            "konum_secimi_gerekli",
        )
        self.assertEqual(
            sonuc["durak_eslesmeleri"],
            [],
        )
        self.assertEqual(
            len(sonuc["durak_onerileri"]),
            1,
        )
        self.kaydet.assert_not_called()

    def test_acik_durak_ve_kod_harita_aramaz(self):
        for metin, tercih in (
            ("Ornek Kurum", "durak"),
            ("10001", "otomatik"),
        ):
            with self.subTest(metin=metin):
                self.eski.reset_mock()

                akisi.konumu_coz_genel(
                    metin,
                    tercih,
                    None,
                    self.eski,
                )

                self.eski.assert_called_once_with(
                    metin,
                    tercih,
                    None,
                )

        self.harita.assert_not_called()
        self.kaydet.assert_not_called()

    def test_secilen_harita_kimligi_ve_koordinati_korunur(self):
        self.getir.return_value = {
            "ad": "Ornek Kurum",
            "yer_id": 42,
            "guncel": True,
            "enlem": 38.3,
            "boylam": 38.4,
        }

        sonuc, hata = self.coz("adres", 42)

        self.assertIsNone(hata)
        self.assertEqual(
            sonuc["adres_koordinati"]["yer_id"],
            42,
        )
        self.assertEqual(
            sonuc["adres_koordinati"]["boylam"],
            38.4,
        )
        self.harita.assert_not_called()
        self.eski.assert_not_called()

    def test_manuel_kayit_dogrulamayi_atlamaz(self):
        self.coz("adres", 9)

        self.eski.assert_called_once_with(
            "Ornek Kurum",
            "adres",
            9,
        )
        self.harita.assert_not_called()

    def test_servis_hatasi_bulunamadi_gibi_gizlenmez(self):
        self.harita.side_effect = akisi.GeocodingError(
            "Deneme servis hatasi"
        )

        sonuc, hata = self.coz()

        self.assertEqual(
            sonuc["cozum_turu"],
            "servis_hatasi",
        )
        self.assertIsNotNone(hata)
        self.assertEqual(
            sonuc["durak_eslesmeleri"],
            [],
        )
        self.kaydet.assert_not_called()

    def test_coklu_yazim_hatasi_otomatik_kesin_sayilmaz(self):
        indeks = YerIndeksi([
            (
                1,
                "Yeşilyurt Belediyesi",
                "resmi_kurum",
                38.3,
                38.3,
                "Yeşilyurt Belediyesi",
            ),
        ])

        sonuc = indeks.ara("yeşiltyr beldyesi")

        self.assertEqual(
            sonuc["durum"],
            "secim_gerekli",
        )
        self.assertEqual(
            [
                yer["yer_id"]
                for yer in sonuc["yerler"]
            ],
            [1],
        )

    def test_olmayan_fakulte_universiteye_indirgenmez(self):
        indeks = YerIndeksi([
            (
                1,
                "Alfa Üniversitesi",
                "universite",
                38.3,
                38.3,
                "Alfa Üniversitesi",
            ),
        ])

        sonuc = indeks.ara(
            "Alfa Üniversitesi Olmayan Fakülte"
        )

        self.assertEqual(
            sonuc["yerler"],
            [],
        )

    def test_kod_adi_atlanirken_koordinat_farki_korunur(self):
        plan = {
            "A": [
                {
                    "tur": "durak_adi",
                    "kod": "10001",
                    "motas": "DK10001",
                },
                {
                    "tur": "durak_adi",
                    "kod": "10002",
                    "motas": "10002",
                },
                {
                    "tur": "koordinat",
                    "kod": "10001",
                    "motas": [38.3, 38.4],
                },
            ],
        }

        once = deepcopy(plan)
        sonuc = uygulanabilir_plan(plan)

        self.assertEqual(
            [
                fark["tur"]
                for fark in sonuc["A"]
            ],
            ["koordinat"],
        )
        self.assertEqual(plan, once)

    def test_kaynaktaki_gercek_ad_guncellemesi_korunur(self):
        plan = {
            "A": [
                {
                    "tur": "durak_adi",
                    "kod": "10001",
                    "motas": "10001- ORNEK DURAK",
                },
            ],
        }

        self.assertEqual(
            uygulanabilir_plan(plan),
            plan,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)