import unittest

from durak_secimi import yer_duraklarini_sec


class DurakSecimiTestleri(unittest.TestCase):
    def setUp(self):
        self.konum = {
            "cozum_turu": "geocoding",
            "anlasilan_yer": "Nikah Sarayı",
            "adres_koordinati": {"kaynak": "OpenStreetMap Nominatim"},
        }
        self.adaylar = [
            {
                "durak_kodu": "1",
                "durak_adi": "NİKAH SARAYI",
                "alan_icinde": False,
            },
            {
                "durak_kodu": "2",
                "durak_adi": "NİKAH SARAYI ANA DURAK",
                "alan_icinde": False,
            },
            {
                "durak_kodu": "3",
                "durak_adi": "MESCİDİ TAKVA CAMİİ",
                "alan_icinde": False,
            },
        ]

    def test_yakin_baska_durak_varsayilan_olarak_kullanilmaz(self):
        sonuc = yer_duraklarini_sec(self.konum, self.adaylar)
        self.assertEqual(
            [d["durak_kodu"] for d in sonuc],
            ["1", "2"],
        )

    def test_kullanici_acarsa_yakin_duraklar_kullanilir(self):
        self.assertEqual(
            yer_duraklarini_sec(self.konum, self.adaylar, True),
            self.adaylar,
        )

    def test_eslesme_yoksa_cevreye_kendiliginden_gecilmez(self):
        self.assertEqual(
            yer_duraklarini_sec(self.konum, self.adaylar[2:]),
            [],
        )

    def test_alan_icindeki_duraklar_korunur(self):
        aday = {**self.adaylar[2], "alan_icinde": True}
        self.assertEqual(
            yer_duraklarini_sec(self.konum, [aday]),
            [aday],
        )

    def test_kodla_secilen_durak_korunur(self):
        konum = {"cozum_turu": "durak_eslesmesi"}
        self.assertEqual(
            yer_duraklarini_sec(konum, self.adaylar[2:]),
            self.adaylar[2:],
        )

    def test_cihaz_konumunda_yakin_duraklar_kullanilir(self):
        konum = {
            **self.konum,
            "adres_koordinati": {"kaynak": "cihaz_konumu"},
        }
        self.assertEqual(
            yer_duraklarini_sec(konum, self.adaylar),
            self.adaylar,
        )


if __name__ == "__main__":
    unittest.main()