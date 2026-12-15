
"""Toplu tarama regresyonlari; dis servis ve veritabani gerekmez."""
import unittest

from durak_eslestirme import kayitlarda_ara
from yer_aramasi import YerIndeksi


class TopluAramaRegresyonTestleri(unittest.TestCase):
    def kodlar(self, sorgu, satirlar):
        return {str(s[0]) for s in kayitlarda_ara(sorgu, satirlar)}

    def test_uni_kisaltmasi_spor_kompleksini_one_gecirmez(self):
        satirlar = [
            ('10951', 'INONU UNIVERSITESI', 38.33821, 38.43563),
            ('13008', 'INONU UNI SPOR KOMPLEKSI', 38.3, 38.4),
        ]
        for q in ('inonu uni', 'inonu univ', 'inonu universite'):
            with self.subTest(q=q):
                self.assertEqual(self.kodlar(q, satirlar), {'10951'})

    def test_bitisik_duragi_eki(self):
        satirlar = [('10001', '10001- MALIYE DURAGI', 38.3, 38.3)]
        self.assertEqual(self.kodlar('MALIYEDURAGI', satirlar), {'10001'})

    def test_bitisik_kisaltma(self):
        satirlar = [('10075', '10075- DEMOKRASI CAD.', 38.3, 38.3)]
        self.assertEqual(self.kodlar('DEMOKRASICAD.', satirlar), {'10075'})

    def test_bitisik_sirali_sayi(self):
        satirlar = [('11716', 'YUZUNCU YIL KENT PARKI 2', 38.3, 38.3)]
        self.assertEqual(self.kodlar('YUZUNCUYILKENTPARKI2', satirlar), {'11716'})

    def test_numarali_duraklar_karismaz(self):
        satirlar = [
            ('11716', 'YUZUNCU YIL KENT PARKI 2', 38.3, 38.3),
            ('11717', 'YUZUNCU YIL KENT PARKI 3', 38.3, 38.3),
        ]
        self.assertEqual(self.kodlar('YUZUNCUYILKENTPARKI2', satirlar), {'11716'})

    def test_iki_sayi_tek_sayiya_birlestirilmez(self):
        satirlar = [('10001', 'ALFA 1 2', 38.3, 38.3)]
        self.assertEqual(self.kodlar('ALFA12', satirlar), set())

    def test_bitisik_ad_diger_yazimi_gizlemez(self):
        satirlar = [
            ('10393', 'ALTIYOL', 38.3, 38.3),
            ('10688', 'ALTI YOL', 38.4, 38.4),
        ]
        self.assertEqual(self.kodlar('ALTIYOL', satirlar), {'10393', '10688'})

    def test_kod_secimi_genisletilmez(self):
        satirlar = [
            ('10947', 'BATTALGAZI ERKEK YURDU', 38.3, 38.3),
            ('11028', 'BATTALGAZI ERKEK YURDU', 38.3, 38.3),
        ]
        self.assertEqual(self.kodlar('10947', satirlar), {'10947'})

    def test_farkli_kurum_uydurulmaz(self):
        satirlar = [('10951', 'INONU UNIVERSITESI', 38.3, 38.3)]
        self.assertEqual(self.kodlar('Inonu Universitesi Hukuk Fakultesi', satirlar), set())

    def test_myo_acilimi(self):
        satirlar = [('12502', 'INONU UNIVERSITESI OSB MYO', 38.3, 38.3)]
        self.assertEqual(self.kodlar('Inonu Universitesi OSB Meslek Yuksek Okulu', satirlar), {'12502'})

    def test_cami_yazimlari(self):
        satirlar = [('10001', 'ALFA CAMII', 38.3, 38.3)]
        self.assertEqual(self.kodlar('Alfa Cami', satirlar), {'10001'})

    def test_bosluksuz_alternatif_yer_adi(self):
        indeks = YerIndeksi([(5, 'Inonu Universitesi', 'universite', 38.3, 38.3, 'Inonu Uni')])
        self.assertEqual(indeks.ara('InonuUni')['yerler'][0]['yer_id'], 5)

    def test_bosluksuz_hastane_alternatif_adi(self):
        indeks = YerIndeksi([(15, 'Turgut Ozal Tip Merkezi', 'hastane', 38.3, 38.3, 'Universite Hastanesi')])
        self.assertEqual(indeks.ara('UniversiteHastanesi')['yerler'][0]['yer_id'], 15)

    def test_yer_numaralari_karismaz(self):
        indeks = YerIndeksi([(1, 'Alfa 1 2', 'yer', 38.3, 38.3, 'Alfa 1 2')])
        self.assertEqual(indeks.ara('Alfa12')['yerler'], [])

    def test_ayni_adli_yerlerde_secim_korunur(self):
        indeks = YerIndeksi([
            (i, 'Alfa Yurdu', 'yurt', 38.3, 38.3, 'Alfa Yurdu')
            for i in (1, 2)
        ])
        sonuc = indeks.ara('AlfaYurdu')
        self.assertEqual(sonuc['durum'], 'secim_gerekli')
        self.assertEqual({x['yer_id'] for x in sonuc['yerler']}, {1, 2})

    def test_bosluksuz_sirali_sayili_yer(self):
        indeks = YerIndeksi([(1, 'Yuzuncu Yil Parki', 'park', 38.3, 38.3, 'Yuzuncu Yil Parki')])
        self.assertEqual(indeks.ara('YuzuncuYilParki')['yerler'][0]['yer_id'], 1)


if __name__ == '__main__':
    unittest.main()
