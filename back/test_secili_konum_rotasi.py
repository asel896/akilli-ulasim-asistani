"""main.py'nin seçili kimlik/form akışı; DB, LLM ve geocoding çağrılmaz."""
import ast
from pathlib import Path
from time import perf_counter
from typing import Literal
import unittest
from unittest.mock import Mock

from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient
from pydantic import BaseModel, Field


class Koordinat(BaseModel):
    enlem: float
    boylam: float


class SeciliKonumTestleri(unittest.TestCase):
    def setUp(self):
        agac = ast.parse(Path(__file__).with_name('main.py').read_text(encoding='utf-8-sig'))
        dugumler = [n for n in agac.body if isinstance(n, (ast.ClassDef, ast.FunctionDef))
                    and n.name in {'DogalDilRotaIstegi', 'dogal_dilden_rota'}]
        app = FastAPI()
        self.coz = Mock(side_effect=lambda ad, tur, kimlik: ({
            'anlasilan_yer': ad, 'cozum_turu': 'bulunamadi', 'durak_eslesmeleri': [],
        }, 'Kontrollü test sonu'))
        self.llm = Mock(return_value={'baslangic': 'Eski başlangıç', 'hedef': 'Eski hedef'})
        ns = {'BaseModel': BaseModel, 'Field': Field, 'Literal': Literal,
              'Koordinat': Koordinat, 'app': app, 'HTTPException': HTTPException,
              'perf_counter': perf_counter, 'konumu_coz': self.coz, 'adresleri_coz': self.llm}
        exec(compile(ast.Module(body=dugumler, type_ignores=[]), 'main.py', 'exec'), ns)
        self.client = TestClient(app)
        # Endpoint'in yerel importunu etkisiz saf fonksiyonlarla karşıla.
        import sys
        import types
        from unittest.mock import patch
        motor = types.ModuleType('rota_motoru')
        motor.adaylari_bul = Mock(side_effect=AssertionError('Motor çağrılmamalı'))
        motor.rota_bul = Mock(side_effect=AssertionError('Motor çağrılmamalı'))
        self.yama = patch.dict(sys.modules, {'rota_motoru': motor})
        self.yama.start()
        self.addCleanup(self.yama.stop)
        self.addCleanup(self.client.close)

    def post(self, **ek):
        return self.client.post('/rota/dogal-dil', json={
            'soru': 'Başlangıçtan hedefe',
            'baslangic_metni': 'Nikah Sarayı', 'hedef_metni': 'Yurt', **ek,
        })

    def test_form_alanlari_llm_ile_yeniden_yorumlanmaz(self):
        self.assertEqual(self.post().status_code, 200)
        self.llm.assert_not_called()
        self.assertEqual(self.coz.call_args_list[0].args, ('Nikah Sarayı', 'otomatik', None))

    def test_hedef_durak_kodu_aynen_korunur(self):
        self.post(hedef_durak_kodu='13008', hedef_turu='durak')
        self.assertEqual(self.coz.call_args_list[1].args, ('13008 kodlu durak', 'durak', None))

    def test_iki_durak_kodu_da_korunur(self):
        self.post(baslangic_durak_kodu='12493', hedef_durak_kodu='13008')
        self.assertEqual(self.coz.call_args_list[0].args[0], '12493 kodlu durak')
        self.assertEqual(self.coz.call_args_list[1].args[0], '13008 kodlu durak')

    def test_yer_kimligi_korunur(self):
        self.post(hedef_yer_id=16, hedef_turu='adres')
        self.assertEqual(self.coz.call_args_list[1].args, ('Yurt', 'adres', 16))

    def test_cihaz_konumu_hedef_durak_seciminde_korunur(self):
        yanit = self.post(baslangic_koordinati={'enlem': 38.33, 'boylam': 38.27},
                          hedef_durak_kodu='13008', hedef_turu='durak')
        self.assertEqual(yanit.status_code, 200)
        self.assertEqual(yanit.json()['baslangic']['adres_koordinati']['kaynak'], 'cihaz_konumu')
        self.coz.assert_called_once_with('13008 kodlu durak', 'durak', None)
        self.llm.assert_not_called()

    def test_celisen_kimlikler_reddedilir(self):
        self.assertEqual(self.post(hedef_durak_kodu='13008', hedef_yer_id=16).status_code, 422)
        self.assertEqual(self.post(baslangic_durak_kodu='12493',
                         baslangic_koordinati={'enlem': 38, 'boylam': 38}).status_code, 422)
        self.coz.assert_not_called()

    def test_gecersiz_durak_kodu_ve_bos_metin(self):
        self.assertEqual(self.post(hedef_durak_kodu='13008 OR 1=1').status_code, 422)
        self.assertEqual(self.post(baslangic_metni='   ').status_code, 422)

    def test_eski_soru_only_akisi_korunur(self):
        yanit = self.client.post('/rota/dogal-dil', json={'soru': 'Eski doğal dil sorgusu'})
        self.assertEqual(yanit.status_code, 200)
        self.llm.assert_called_once()
        self.assertEqual(self.coz.call_args_list[1].args[0], 'Eski hedef')


if __name__ == '__main__':
    unittest.main()
