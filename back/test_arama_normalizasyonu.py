import unittest

from arama_normalizasyonu import sayi_yazimini_birlestir
from durak_eslestirme import kayitlarda_ara
from geocoding import _ad_eslesiyor
from yer_aramasi import YerIndeksi


class AramaNormalizasyonuTestleri(unittest.TestCase):
    def test_sayi_yazimlari_ayni_yeri_belirtir(self):
        ifadeler = [
            "100. Yıl Kent Parkı",
            "100.Yıl Kent Parkı",
            "100’üncü Yıl Kent Parkı",
            "Yüzüncü Yıl Kent Parkı",
            "yuzuncu yil kent parki",
        ]

        for ifade in ifadeler:
            with self.subTest(ifade=ifade):
                self.assertEqual(
                    sayi_yazimini_birlestir(ifade),
                    "100 yil kent parki",
                )

    def test_diger_sira_sayilari(self):
        for ifade, beklenen in [
            ("Üçüncü Sokak", "3 sokak"),
            ("Ellinci Yıl", "50 yil"),
            ("Yüz yirmi üçüncü sokak", "123 sokak"),
        ]:
            with self.subTest(ifade=ifade):
                self.assertEqual(
                    sayi_yazimini_birlestir(ifade),
                    beklenen,
                )

    def test_farkli_durak_numaralari_karismaz(self):
        satirlar = [
            ("12481", "ABDURRAHMAN GAZİ SOK 1", 38.3, 38.3),
            ("12482", "ABDURRAHMAN GAZİ SOK 2", 38.3, 38.3),
        ]

        bulunan = kayitlarda_ara(
            "Abdurrahman Gazi Sok 1",
            satirlar,
        )

        self.assertEqual([s[0] for s in bulunan], ["12481"])

    def test_harita_adinda_sayi_yazimi_eslesir(self):
        aday = {
            "name": "100.Yıl Kent Parkı",
            "category": "leisure",
            "type": "park",
        }

        self.assertTrue(
            _ad_eslesiyor("Yüzüncü Yıl Kent Parkı", aday)
        )

    def test_ayni_adli_otobus_duragi_park_sayilmaz(self):
        aday = {
            "name": "100.Yıl Kent Parkı",
            "category": "highway",
            "type": "bus_stop",
        }

        self.assertFalse(
            _ad_eslesiyor("Yüzüncü Yıl Kent Parkı", aday)
        )

    def test_ogrenci_kelimesi_eksik_tek_yurt_eslesir(self):
        indeks = YerIndeksi([
            (
                1, "Alfa Erkek Öğrenci Yurdu", "yurt",
                38.3, 38.3, "Alfa Erkek Öğrenci Yurdu",
            ),
        ])

        self.assertEqual(
            indeks.ara("Alfa Erkek Yurdu")["durum"],
            "kesin",
        )

    def test_ayni_adli_yurtlar_otomatik_secilmez(self):
        indeks = YerIndeksi([
            (
                kimlik, "Alfa Erkek Öğrenci Yurdu", "yurt",
                38.3, 38.3, "Alfa Erkek Öğrenci Yurdu",
            )
            for kimlik in (1, 2)
        ])

        sonuc = indeks.ara("Alfa Erkek Yurdu")

        self.assertEqual(sonuc["durum"], "secim_gerekli")
        self.assertEqual(sonuc["toplam_aday"], 2)

    def test_olmayan_fakulte_universiteye_indirgenmez(self):
        indeks = YerIndeksi([
            (
                1, "Alfa Üniversitesi", "universite",
                38.3, 38.3, "Alfa Üniversitesi",
            ),
        ])

        self.assertEqual(
            indeks.ara("Alfa Üniversitesi Hukuk Fakültesi")["yerler"],
            [],
        )


if __name__ == "__main__":
    unittest.main()