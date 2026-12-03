import unittest
from unittest.mock import patch

from fastapi import FastAPI
from fastapi.testclient import TestClient
import konum_onerileri as k


def yer(kimlik, ad, tur='yurt', alternatifler=()):
    return {'tur': 'yer', 'yer_id': kimlik, 'ad': ad, 'aciklama': 'Yer',
            '_arama': [k.normalize(ad), k.normalize(tur), *(k.normalize(a) for a in alternatifler)]}


def durak(kod, ad):
    return {'tur': 'durak', 'durak_kodu': kod, 'ad': ad, 'aciklama': 'Durak',
            '_arama': [k.normalize(ad), k.normalize(kod)]}


class OneriTestleri(unittest.TestCase):
    def test_turkce_karakterler(self):
        self.assertEqual(k.normalize('İnönü ŞİRE Çığ ÖĞÜ'), 'inonu sire cig ogu')

    def test_yurt_turu_yurdu_adini_da_bulur(self):
        kayitlar = [yer(1, 'Eşref Bitlis Kız Öğrenci Yurdu')]
        self.assertEqual(k.onerileri_bul('yurt', kayitlar)[0]['yer_id'], 1)
        self.assertEqual(k.onerileri_bul('yurtlar', kayitlar)[0]['yer_id'], 1)

    def test_bitisik_yazim_ve_kisaltma(self):
        self.assertEqual(k.onerileri_bul('malatyapark', [yer(1, 'Malatya Park AVM', 'avm')])[0]['yer_id'], 1)
        self.assertEqual(k.onerileri_bul('inonu uni', [yer(2, 'İnönü Üniversitesi', 'universite')])[0]['yer_id'], 2)

    def test_alternatif_ad(self):
        self.assertEqual(k.onerileri_bul('kyk', [yer(1, 'Öğrenci Yurdu', alternatifler=['KYK'])])[0]['yer_id'], 1)

    def test_ozel_hedef_kelimesi_atilmaz(self):
        self.assertEqual(k.onerileri_bul('İnönü Olmayan Fakülte', [yer(1, 'İnönü Üniversitesi', 'universite')]), [])

    def test_ayni_adli_farkli_durak_kodlari_korunur(self):
        sonuc = k.onerileri_bul('Yurt', [durak('10001', 'Yurt'), durak('10002', 'Yurt')])
        self.assertEqual({x['durak_kodu'] for x in sonuc}, {'10001', '10002'})

    def test_ayni_kimlik_tekrarlanmaz(self):
        d = durak('10001', 'Yurt')
        self.assertEqual(len(k.onerileri_bul('yurt', [d, d])), 1)

    def test_yer_ve_durak_birbirini_gizlemez(self):
        kayitlar = [*(durak(str(10000+i), 'Yurt') for i in range(20)), yer(1, 'Yurt')]
        sonuc = k.onerileri_bul('yurt', kayitlar, 4)
        self.assertEqual(len(sonuc), 4)
        self.assertIn('yer', [x['tur'] for x in sonuc])
        self.assertIn('durak', [x['tur'] for x in sonuc])

    def test_koordinat_ve_dahili_arama_donmez(self):
        sonuc = k.onerileri_bul('yurt', [yer(1, 'Yurt')])[0]
        self.assertNotIn('_arama', sonuc)
        self.assertNotIn('enlem', sonuc)

    def test_durak_koduyla_oneri(self):
        self.assertEqual(k.onerileri_bul('13008', [durak('13008', 'Spor Kompleksi')])[0]['durak_kodu'], '13008')

    def test_kisa_sorgu_veritabanina_gitmez(self):
        with patch.object(k, '_kayitlari_yukle', side_effect=AssertionError('DB çağrılmamalı')):
            self.assertEqual(k.konum_onerileri('y', 12)['oneriler'], [])

    def test_endpoint_parametre_kontrolu(self):
        app = FastAPI()
        app.include_router(k.router)
        with TestClient(app) as client, patch.object(k, '_kayitlari_yukle', return_value=[yer(1, 'Yurt')]):
            self.assertEqual(client.get('/konum/oneriler', params={'q': 'yurt'}).status_code, 200)
            self.assertEqual(client.get('/konum/oneriler', params={'q': 'x'*101}).status_code, 422)
            self.assertEqual(client.get('/konum/oneriler', params={'q': 'yurt', 'limit': 30}).status_code, 422)


if __name__ == '__main__':
    unittest.main()
