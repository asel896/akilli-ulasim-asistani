import unittest
from guzergah_kesme import yolculuk_bolumu, BolumEslesmeHatasi


def hat(noktalar):
    return [{'enlem': lat, 'boylam': lon} for lat, lon in noktalar]


class BolumTestleri(unittest.TestCase):
    def test_yalniz_secilen_aralik(self):
        p = hat([(38,38), (38,38.01), (38,38.02), (38,38.03)])
        d = [(1,'a',38,38), (2,'b',38,38.01), (3,'c',38,38.02), (4,'d',38,38.03)]
        r = yolculuk_bolumu(p, d, 2, 3)
        self.assertAlmostEqual(r['noktalar'][0]['boylam'], 38.01)
        self.assertAlmostEqual(r['noktalar'][-1]['boylam'], 38.02)
        self.assertEqual(r['kapsam'], 'binis_inis_araligi')

    def test_ters_sira_reddedilir(self):
        with self.assertRaises(BolumEslesmeHatasi):
            yolculuk_bolumu([], [], 3, 2)

    def test_ring_tekrarinda_durak_sirasi_kullanilir(self):
        p = hat([(38,38), (38,38.01), (38.01,38.01), (38.01,38), (38,38), (38,37.99)])
        d = [(1,'a',38,38), (2,'b',38,38.01), (3,'c',38.01,38.01),
             (4,'d',38.01,38), (5,'a',38,38), (6,'e',38,37.99)]
        r = yolculuk_bolumu(p, d, 5, 6)
        self.assertTrue(all(n['boylam'] <= 38 for n in r['noktalar']))

    def test_bitisik_ayni_geometri_noktalari(self):
        p = hat([(38,38), (38,38), (38,38.01)])
        r = yolculuk_bolumu(p, [(1,'a',38,38), (2,'b',38,38.01)], 1, 2)
        self.assertEqual(len(r['noktalar']), 2)

    def test_uzak_durak_reddedilir(self):
        with self.assertRaises(BolumEslesmeHatasi):
            yolculuk_bolumu(hat([(38,38),(38,38.01)]),
                            [(1,'a',39,39),(2,'b',39,39.01)], 1, 2)

    def test_olmayan_sira_reddedilir(self):
        with self.assertRaises(BolumEslesmeHatasi):
            yolculuk_bolumu(hat([(38,38),(38,38.01)]),
                            [(1,'a',38,38),(2,'b',38,38.01)], 1, 3)

    def test_gecersiz_nokta_atlanip_yeni_cizgi_uretilmez(self):
        with self.assertRaises(BolumEslesmeHatasi):
            yolculuk_bolumu(hat([(38,38),(float('nan'),38.01),(38,38.02)]),
                            [(1,'a',38,38),(2,'b',38,38.02)], 1, 2)

    def test_sira_tekrari_reddedilir(self):
        with self.assertRaises(BolumEslesmeHatasi):
            yolculuk_bolumu(hat([(38,38),(38,38.01)]),
                            [(1,'a',38,38),(1,'b',38,38.01)], 1, 2)

    def test_durak_noktasi_segment_icinden_kesilir(self):
        r = yolculuk_bolumu(hat([(38,38),(38,38.03)]),
                [(1,'a',38,38), (2,'b',38,38.01), (3,'c',38,38.02), (4,'d',38,38.03)], 2, 3)
        self.assertAlmostEqual(r['noktalar'][0]['boylam'],38.01)
        self.assertAlmostEqual(r['noktalar'][-1]['boylam'],38.02)

    def test_ayni_yolu_iki_kez_gecen_belirsiz_ring_reddedilir(self):
        p = hat([(38,38),(38,38.01),(38,38),(38,38.01)])
        with self.assertRaises(BolumEslesmeHatasi):
            yolculuk_bolumu(p,[(1,'a',38,38),(2,'b',38,38.01)],1,2)

    def test_farkli_noktadan_baslayan_ring_kesilir(self):
        p = hat([(38,38.01),(38.01,38.01),(38.01,38),(38,38),(38,38.01)])
        d = [(1,'a',38,38),(2,'b',38,38.01),(3,'c',38.01,38.01),
             (4,'d',38.01,38),(5,'a',38,38)]
        r = yolculuk_bolumu(p,d,1,3,ring_mi=True)
        self.assertTrue(r['ring_baslangici_kaydirildi'])
        self.assertEqual(len(r['parcalar']),2)
        self.assertEqual(r['parcalar'][0][0],{'enlem':38.0,'boylam':38.0})
        self.assertEqual(r['parcalar'][-1][-1],{'enlem':38.01,'boylam':38.01})

    def test_ring_olmadan_sira_basa_sarilmaz(self):
        p = hat([(38,38.01),(38.01,38.01),(38.01,38),(38,38),(38,38.01)])
        d = [(1,'a',38,38),(2,'b',38,38.01),(3,'c',38.01,38.01),
             (4,'d',38.01,38),(5,'a',38,38)]
        with self.assertRaises(BolumEslesmeHatasi):
            yolculuk_bolumu(p,d,1,3)

    def test_kaynak_birlesim_boslugu_cizilmez(self):
        p = hat([(38,38.01),(38.01,38.01),(38.01,38),(38,38),(38,38.009)])
        d = [(1,'a',38,38),(2,'b',38,38.008),(3,'c',38.01,38.01),
             (4,'d',38.01,38),(5,'a',38,38)]
        r = yolculuk_bolumu(p,d,1,3,ring_mi=True)
        self.assertEqual(len(r['parcalar']),2)
        self.assertGreater(r['cizilmeyen_birlesim_mesafesi_metre'],50)
        self.assertEqual(r['noktalar'],[])
        self.assertNotEqual(r['parcalar'][0][-1],r['parcalar'][1][0])

    def test_17a_kaynak_kopyalarinda_gercek_senaryolar(self):
        import json
        from pathlib import Path
        veri = json.loads(Path(__file__).with_name('ring_test_verisi.json').read_text(encoding='utf-8'))
        for ad, v in veri.items():
            for bas, son in [(3,34),(5,38),(39,71)]:
                with self.subTest(kaynak=ad,bas=bas,son=son):
                    r = yolculuk_bolumu(v['noktalar'],v['duraklar'],bas,son,ring_mi=True)
                    self.assertEqual(r['kapsam'],'binis_inis_araligi')
                    self.assertLess(r['en_buyuk_durak_cizgi_uzakligi_metre'],30)
                    self.assertTrue(r['parcalar'])

    def test_17a_belirsiz_uzun_bolum_hala_reddedilir(self):
        import json
        from pathlib import Path
        veri = json.loads(Path(__file__).with_name('ring_test_verisi.json').read_text(encoding='utf-8'))
        for v in veri.values():
            with self.assertRaises(BolumEslesmeHatasi):
                yolculuk_bolumu(v['noktalar'],v['duraklar'],3,75,ring_mi=True)


if __name__ == '__main__':
    unittest.main()
