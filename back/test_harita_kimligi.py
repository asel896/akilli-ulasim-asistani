
"""Harita kimligi ve kampus kapsam regresyonlari."""
import unittest
from unittest.mock import Mock, patch
from shapely.geometry import Polygon

import geocoding as g
import yer_aramasi as y
import konum_cozumu as k


def aday(
    ad,
    tur="university",
    kategori="building",
    ilce="Battalgazi",
    alan=True,
):
    return {
        "name": ad,
        "category": kategori,
        "type": tur,
        "lat": "38.3",
        "lon": "38.4",
        "address": {
            "town": ilce,
            "province": "Malatya",
            "country_code": "tr",
        },
        "geojson": {
            "type": "Polygon",
            "coordinates": [[
                [38.39, 38.29],
                [38.41, 38.29],
                [38.41, 38.31],
                [38.39, 38.29],
            ]],
        } if alan else None,
    }


class HaritaKimligiTestleri(unittest.TestCase):
    def test_fakulte_camii_fakulte_sayilmaz(self):
        self.assertIsNone(g._ad_uyumu(
            "Alfa Universitesi Ilahiyat Fakultesi",
            aday(
                "Alfa Universitesi Ilahiyat Fakultesi Camii",
                "place_of_worship", "amenity",
            ),
        ))

    def test_kisa_ad_camiyi_fakulteye_donusturmez(self):
        a = aday(
            "Alfa Universitesi Ilahiyat Fakultesi Camii",
            "place_of_worship", "amenity",
        )
        a["namedetails"] = {
            "short_name": "Alfa Universitesi Ilahiyat Fakultesi",
        }
        self.assertIsNone(g._ad_uyumu(
            "Alfa Universitesi Ilahiyat Fakultesi", a,
        ))

    def test_hastane_eczanesi_hastane_sayilmaz(self):
        self.assertIsNone(g._ad_uyumu(
            "Alfa Hastanesi",
            aday(
                "Alfa Hastanesi Eczanesi",
                "pharmacy", "amenity",
            ),
        ))

    def test_fakulte_otoparki_reddedilir(self):
        self.assertIsNone(g._ad_uyumu(
            "Alfa Universitesi Hukuk Fakultesi",
            aday(
                "Alfa Universitesi Hukuk Fakultesi Otoparki",
                "parking", "amenity",
            ),
        ))

    def test_spor_salonu_fakulte_sayilmaz(self):
        self.assertIsNone(g._ad_uyumu(
            "Spor Bilimleri Fakultesi",
            aday(
                "Spor Bilimleri Fakultesi Kapali Spor Salonu",
                "sports_centre", "leisure",
            ),
        ))

    def test_hastane_universitenin_yerine_kullanilmaz(self):
        self.assertIsNone(g._ad_uyumu(
            "Alfa Universitesi",
            aday(
                "Alfa Universitesi Hastanesi",
                "hospital", "amenity",
            ),
        ))

    def test_hospital_hastanesi_esdegerdir(self):
        self.assertEqual(g._ad_uyumu(
            "Ozel Malatya Park Hospital",
            aday(
                "Ozel Malatya Park Hastanesi",
                "hospital", "amenity",
            ),
        ), "tam")

    def test_gar_tren_gari_esdegerdir(self):
        self.assertEqual(g._ad_uyumu(
            "Malatya Tren Gari",
            aday("Malatya Gari", "train_station"),
        ), "tam")

    def test_adliye_adalet_sarayi_esdegerdir(self):
        self.assertEqual(g._ad_uyumu(
            "Malatya Adliyesi",
            aday(
                "Malatya Adalet Sarayi",
                "courthouse", "amenity",
            ),
        ), "tam")

    def test_valilik_eki_esdegerdir(self):
        self.assertEqual(g._ad_uyumu(
            "Malatya Valiligi",
            aday(
                "Malatya Valilik",
                "government", "office",
            ),
        ), "tam")

    def test_katalog_koordinati_bilgiye_katilmaz(self):
        indeks = y.YerIndeksi([(
            1, "Alfa Universitesi Hukuk Fakultesi",
            "fakulte", 1, 2, "Hukuk Fakultesi",
        )])
        with patch.object(
            y, "indeksi_yukle", return_value=indeks,
        ):
            bilgi = y.harita_arama_bilgisi(
                "Hukuk Fakultesi"
            )
        self.assertNotIn("enlem", bilgi)
        self.assertNotIn("boylam", bilgi)
        self.assertEqual(
            bilgi["ust_yer"], "Alfa Universitesi",
        )

    def test_paylasilan_alias_baska_kurumlari_birlestirmez(self):
        indeks = y.YerIndeksi([
            (1, "Alfa Hastanesi", "hastane", 1, 2, "Devlet Hastanesi"),
            (2, "Beta Hastanesi", "hastane", 1, 2, "Devlet Hastanesi"),
        ])
        with patch.object(
            y, "indeksi_yukle", return_value=indeks,
        ):
            self.assertEqual(
                y.harita_arama_bilgisi("Devlet Hastanesi"),
                {},
            )

    def test_akademi_sube_adi_dusurulmez(self):
        indeks = y.YerIndeksi([
            (1, "Alfa Akademi Hastanesi", "hastane", 1, 2, "Alfa Hastanesi"),
            (1, "Alfa Akademi Hastanesi", "hastane", 1, 2, "Alfa Akademi"),
        ])
        with patch.object(
            y, "indeksi_yukle", return_value=indeks,
        ):
            bilgi = y.harita_arama_bilgisi(
                "Alfa Akademi"
            )
        self.assertNotIn(
            "Alfa Hastanesi", bilgi["adlar"],
        )

    def test_kampus_icindeki_fakulte_bulunur(self):
        bilgi = {
            "asil_ad": "Alfa Universitesi Hukuk Fakultesi",
            "adlar": ["Hukuk Fakultesi"],
            "ust_yer": "Alfa Universitesi",
        }
        alan = Polygon([
            (38, 38), (39, 38), (39, 39), (38, 39),
        ])
        with patch.object(
            g, "_ust_yer_alani", return_value=[alan],
        ):
            self.assertEqual(g._ad_uyumu(
                bilgi["asil_ad"],
                aday("Hukuk Fakultesi"),
                bilgi,
            ), "katalog_alternatifi")

    def test_baska_kampusteki_ayni_adli_fakulte_reddedilir(self):
        bilgi = {
            "asil_ad": "Alfa Universitesi Hukuk Fakultesi",
            "adlar": ["Hukuk Fakultesi"],
            "ust_yer": "Alfa Universitesi",
        }
        alan = Polygon([
            (36, 36), (37, 36), (37, 37), (36, 37),
        ])
        with patch.object(
            g, "_ust_yer_alani", return_value=[alan],
        ):
            self.assertIsNone(g._ad_uyumu(
                bilgi["asil_ad"],
                aday("Hukuk Fakultesi"),
                bilgi,
            ))

    def test_kampus_alani_yoksa_merkez_koordinati_kullanilmaz(self):
        bilgi = {
            "asil_ad": "Alfa Universitesi Hukuk Fakultesi",
            "adlar": ["Hukuk Fakultesi"],
            "ust_yer": "Alfa Universitesi",
        }
        with patch.object(
            g, "_ust_yer_alani", return_value=[],
        ):
            self.assertIsNone(g._ad_uyumu(
                bilgi["asil_ad"],
                aday("Hukuk Fakultesi"),
                bilgi,
            ))

    def test_fakulte_yerine_ana_universite_kullanilmaz(self):
        bilgi = {
            "asil_ad": "Alfa Universitesi Hukuk Fakultesi",
            "adlar": ["Hukuk Fakultesi"],
            "ust_yer": "Alfa Universitesi",
        }
        self.assertIsNone(g._ad_uyumu(
            bilgi["asil_ad"],
            aday("Alfa Universitesi", "university", "amenity"),
            bilgi,
        ))

    def test_kampus_ilcesi_korunur(self):
        bilgi = {
            "asil_ad": "Alfa Universitesi Yesilyurt Yerleskesi",
            "adlar": ["Alfa Universitesi"],
        }
        self.assertIsNone(g._ad_uyumu(
            bilgi["asil_ad"],
            aday("Alfa Universitesi", ilce="Battalgazi"),
            bilgi,
        ))
        self.assertEqual(g._ad_uyumu(
            bilgi["asil_ad"],
            aday("Alfa Universitesi", ilce="Yesilyurt"),
            bilgi,
        ), "katalog_onerisi")

    def test_blok_koordinati_otomatik_kesinlestirilmez(self):
        bilgi = {
            "asil_ad": "Alfa Universitesi Egitim Fakultesi",
            "adlar": ["Egitim Fakultesi"],
            "ust_yer": "Alfa Universitesi",
        }
        alan = Polygon([
            (38, 38), (39, 38), (39, 39), (38, 39),
        ])
        with patch.object(
            g, "_ust_yer_alani", return_value=[alan],
        ):
            self.assertEqual(g._ad_uyumu(
                bilgi["asil_ad"],
                aday("Egitim Fakultesi C Blok"),
                bilgi,
            ), "katalog_onerisi")

    def test_otogar_duragi_terminal_yerine_kullanilmaz(self):
        self.assertIsNone(g._uygun_sonuc(
            aday("MASTI Otogar", "bus_stop", "highway")
        ))

    def test_sorgularda_katalog_aliaslari_kullanilir(self):
        sorgular = list(g._sorgular(
            "Alfa Uzun Ad",
            {"adlar": ["Alfa Kisa Ad"]},
        ))
        self.assertTrue(any(
            "Alfa Kisa Ad" in s.get("q", "")
            for s in sorgular
        ))

    def test_manuel_secimde_bulunan_harita_adaylari_secime_sunulur(self):
        eski = Mock(return_value=(
            {"cozum_turu": "konum_dogrulanamadi"},
            "Bulunamadi",
        ))
        with (
            patch.object(k, "harita_yerini_getir", return_value=None),
            patch.object(k, "yer_getir", return_value={"ad": "Ornek Yer"}),
            patch.object(k, "adres_adaylarini_bul", return_value=[{"ad": "Ornek Yer"}]),
            patch.object(k, "harita_adaylarini_kaydet", return_value=[{"yer_id": 42, "ad": "Ornek Yer"}]),
        ):
            sonuc, hata = k.konumu_coz_genel(
                "Ornek Yer", "adres", 1, eski,
            )
        self.assertEqual(
            sonuc["cozum_turu"], "yer_secimi_gerekli",
        )
        self.assertEqual(
            sonuc["yer_adaylari"][0]["yer_id"], 42,
        )
        self.assertIsNotNone(hata)

    def test_yurt_cinsiyeti_alt_adla_atlanmaz(self):
        a = aday(
            "Alfa Erkek Ogrenci Yurdu",
            "dormitory",
        )
        a["namedetails"] = {
            "alt_name": "Alfa Kiz Ogrenci Yurdu",
        }
        self.assertIsNone(g._ad_uyumu(
            "Alfa Kiz Ogrenci Yurdu", a,
        ))

    def test_ana_addaki_farkli_numara_alt_adla_atlanmaz(self):
        a = aday("Alfa Fakultesi 2")
        a["namedetails"] = {
            "alt_name": "Alfa Fakultesi 1",
        }
        self.assertIsNone(g._ad_uyumu(
            "Alfa Fakultesi 1", a,
        ))

    def test_ayni_adli_otobus_duragi_bina_sayilmaz(self):
        self.assertIsNone(g._ad_uyumu(
            "Alfa Fakultesi",
            aday("Alfa Fakultesi", "bus_stop", "highway"),
        ))

    def test_alternatif_duraklar_kampus_disina_tasmaz(self):
        bilgi = {
            "asil_ad": "Alfa Universitesi Spor Bilimleri Fakultesi",
            "adlar": ["Spor Kompleksi"],
            "ust_yer": "Alfa Universitesi",
        }
        alan = Polygon([
            (38, 38), (39, 38), (39, 39), (38, 39),
        ])
        with (
            patch.object(k, "harita_arama_bilgisi", return_value=bilgi),
            patch.object(k, "durak_ara", side_effect=[
                [],
                [
                    ("10001", "Kampus ici", 38.3, 38.4),
                    ("10002", "Baska kampus", 36.3, 36.4),
                ],
            ]),
            patch.object(g, "_ust_yer_alani", return_value=[alan]),
        ):
            sonuc = k._duraklar(
                "Alfa Universitesi Spor Bilimleri Fakultesi"
            )
        self.assertEqual(
            [x["durak_kodu"] for x in sonuc],
            ["10001"],
        )
        self.assertEqual(
            sonuc[0]["eslesme_turu"],
            "katalog_durak_onerisi",
        )

    def test_bulunan_durak_kodu_aliaslarla_genisletilmez(self):
        with (
            patch.object(
                k, "durak_ara",
                return_value=[
                    ("10001", "Ornek Durak", 38.3, 38.4),
                ],
            ),
            patch.object(k, "harita_arama_bilgisi") as bilgi,
        ):
            sonuc = k._duraklar("10001")
        self.assertEqual(
            [x["durak_kodu"] for x in sonuc],
            ["10001"],
        )
        bilgi.assert_not_called()


if __name__ == "__main__":
    unittest.main()
