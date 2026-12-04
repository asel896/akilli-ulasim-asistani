import unittest

from yer_aramasi import YerIndeksi


class CokluYazimTestleri(unittest.TestCase):
    def indeks(self, *adlar):
        return YerIndeksi([
            (i, ad, "yer", 38.3, 38.3, ad)
            for i, ad in enumerate(adlar, 1)
        ])

    def test_iki_kelimedeki_hata_onay_ister(self):
        sonuc = self.indeks("Nikah Sarayı").ara("nihak saraxi")

        self.assertEqual(sonuc["durum"], "secim_gerekli")
        self.assertEqual(sonuc["eslesme_turu"], "benzer")
        self.assertEqual(sonuc["yerler"][0]["yer_id"], 1)

    def test_dogru_ad_kesin_eslesir(self):
        sonuc = self.indeks("Nikah Sarayı").ara("nikah sarayi")

        self.assertEqual(sonuc["durum"], "kesin")

    def test_farkli_sayilar_eslesmez(self):
        sonuc = self.indeks("Nikah Sarayı 2").ara("nihak saraxi 1")

        self.assertEqual(sonuc["yerler"], [])

    def test_esit_adaylar_otomatik_secilmez(self):
        sonuc = self.indeks(
            "Nikah Sarayı",
            "Nikah Sarayı",
        ).ara("nihak saraxi")

        self.assertEqual(sonuc["durum"], "secim_gerekli")
        self.assertEqual(sonuc["toplam_aday"], 2)

    def test_ilgisiz_ad_eslesmez(self):
        sonuc = self.indeks("Nikah Sarayı").ara("orman muzesi")

        self.assertEqual(sonuc["yerler"], [])

    def test_olmayan_fakulte_universiteye_indirgenmez(self):
        sonuc = self.indeks("Alfa Üniversitesi").ara(
            "Alfa Üniversitesi Hukuk Fakültesi"
        )

        self.assertEqual(sonuc["yerler"], [])


if __name__ == "__main__":
    unittest.main()