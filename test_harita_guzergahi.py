import ast
import math
from pathlib import Path
from typing import Literal
from unittest.mock import Mock
import unittest
from fastapi import FastAPI, APIRouter, Query, HTTPException
from fastapi.testclient import TestClient


class GuzergahTestleri(unittest.TestCase):
    def setUp(self):
        agac = ast.parse(Path(__file__).with_name('rota_api.py').read_text(encoding='utf-8'))
        dugum = next(n for n in agac.body if getattr(n, 'name', '') == 'harita_guzergahi')
        self.sorgu = Mock(return_value=[(1, '17A', True, 1, 38.3, 38.2),
                                       (1, '17A', True, 2, 38.4, 38.3)])
        router = APIRouter()
        ns = {'router': router, 'Literal': Literal, 'math': math, '_sorgula': self.sorgu, 'Query': Query, 'HTTPException': HTTPException}
        exec(compile(ast.Module(body=[dugum], type_ignores=[]), 'guzergah_test', 'exec'), ns)
        app = FastAPI()
        app.include_router(router)
        self.client = TestClient(app)

    def test_gidis_kaynak_yonu(self):
        r = self.client.get('/hatlar/17a/harita-guzergahi?yon=gidis')
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json()['durum'], 'bulundu')
        self.assertEqual(self.sorgu.call_args.args[1], ('17A', 'departure'))

    def test_donus_kaynak_yonu(self):
        self.client.get('/hatlar/17A/harita-guzergahi?yon=donus')
        self.assertEqual(self.sorgu.call_args.args[1], ('17A', 'arrival'))

    def test_bos_yon_ters_yone_dusmez(self):
        self.sorgu.return_value = []
        self.assertEqual(self.client.get('/hatlar/17A/harita-guzergahi?yon=donus').json()['durum'], 'bulunamadi')
        self.assertEqual(self.sorgu.call_count, 1)

    def test_belirsiz_ana_guzergah_secilmez(self):
        self.sorgu.return_value += [(2, 'Alternatif', True, 1, 38.5, 38.4), (2, 'Alternatif', True, 2, 38.6, 38.5)]
        r = self.client.get('/hatlar/17A/harita-guzergahi?yon=gidis').json()
        self.assertEqual(r['durum'], 'belirsiz')
        self.assertEqual(r['noktalar'], [])

    def test_gecersiz_koordinatta_cizgi_birlestirilmez(self):
        self.sorgu.return_value += [(1, '17A', True, 3, float('nan'), 38)]
        self.assertEqual(self.client.get('/hatlar/17A/harita-guzergahi?yon=gidis').json()['durum'], 'bulunamadi')

    def test_gecersiz_yon_reddedilir(self):
        self.assertEqual(self.client.get('/hatlar/17A/harita-guzergahi?yon=ring').status_code, 422)
        self.sorgu.assert_not_called()

    def test_yolculuk_bolumu_api(self):
        geometri = self.sorgu.return_value
        self.sorgu.side_effect = [geometri,
            [(1,'a',38.3,38.2),(2,'b',38.4,38.3)]]
        r = self.client.get('/hatlar/17A/harita-guzergahi?yon=gidis&binis_sirasi=1&inis_sirasi=2')
        self.assertEqual(r.status_code,200)
        self.assertEqual(r.json()['kapsam'],'binis_inis_araligi')
        self.assertEqual(self.sorgu.call_args.args[1],('17A','gidis'))

    def test_tek_sira_reddedilir(self):
        self.assertEqual(self.client.get('/hatlar/17A/harita-guzergahi?yon=gidis&binis_sirasi=1').status_code,422)
        self.sorgu.assert_not_called()

    def test_ters_aralik_sorgu_yapmaz(self):
        self.assertEqual(self.client.get('/hatlar/17A/harita-guzergahi?yon=gidis&binis_sirasi=3&inis_sirasi=2').status_code,422)
        self.sorgu.assert_not_called()

    def test_dogrulanamayan_bolum_tam_hat_olarak_etiketlenir(self):
        geometri = self.sorgu.return_value
        self.sorgu.side_effect = [geometri,[(1,'a',39,39),(2,'b',39.1,39.1)]]
        r = self.client.get('/hatlar/17A/harita-guzergahi?yon=gidis&binis_sirasi=1&inis_sirasi=2').json()
        self.assertEqual(r['durum'],'bolum_dogrulanamadi')
        self.assertEqual(r['kapsam'],'hattin_tum_yonu')
        self.assertEqual(len(r['noktalar']),2)

    def test_ring_basligi_api_tarafindan_kullanilir(self):
        import json
        v = json.loads(Path(__file__).with_name('ring_test_verisi.json').read_text(encoding='utf-8'))['sql_kopyasi']
        geometri = [(1207,'17A_RİNG',True,i,p['enlem'],p['boylam'])
                    for i,p in enumerate(v['noktalar'],1)]
        self.sorgu.side_effect = [geometri,v['duraklar']]
        r = self.client.get('/hatlar/17A/harita-guzergahi?yon=gidis&binis_sirasi=3&inis_sirasi=34').json()
        self.assertEqual(r['durum'],'bulundu')
        self.assertTrue(r['ring_baslangici_kaydirildi'])
        self.assertEqual(len(r['parcalar']),2)
        self.assertEqual(r['noktalar'],[])


if __name__ == '__main__':
    unittest.main()
