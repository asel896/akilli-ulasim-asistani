
"""Kayitli durak ve yerleri topluca kontrol eder; VT'ye yazmaz."""
import json
import math
import os
import re
import unicodedata
from collections import Counter, defaultdict
from datetime import datetime
from functools import lru_cache
from pathlib import Path

import durak_eslestirme as eslestirici
from yer_aramasi import YerIndeksi


def ascii_metin(metin):
    metin = unicodedata.normalize(
        'NFKD', metin.casefold().replace('\u0131', 'i')
    )
    return ''.join(
        c for c in metin
        if not unicodedata.combining(c)
    )


def tara(veri):
    satirlar = [
        (d['durak_kodu'], d['durak_adi'], d['enlem'], d['boylam'])
        for d in veri['duraklar']
    ]
    eski = eslestirici.eslestirme_metni
    eslestirici.eslestirme_metni = lru_cache(maxsize=50000)(eski)

    try:
        norm = eslestirici.eslestirme_metni
        gruplar = defaultdict(set)

        for kod, ad, _, _ in satirlar:
            gruplar[norm(ad)].add(str(kod))

        sonuclar = {}
        sayilar = Counter()
        hatalar = []

        for kod, ad, _, _ in satirlar:
            ad = re.sub(
                r'^\s*\d{4,}\s*[-\u2013]\s*', '', ad
            ).strip()

            sorgular = {
                'kod': str(kod),
                'tam_ad': ad,
                'ascii': ascii_metin(ad),
                'duragi_eki': ad + ' dura\u011f\u0131',
                'bosluksuz': ad.replace(' ', ''),
            }

            for tur, sorgu in sorgular.items():
                if sorgu not in sonuclar:
                    sonuclar[sorgu] = {
                        str(r[0])
                        for r in eslestirici.kayitlarda_ara(
                            sorgu, satirlar
                        )
                    }

                bulunan = sonuclar[sorgu]
                beklenen = (
                    {str(kod)}
                    if tur == 'kod'
                    else gruplar[norm(ad)]
                )
                sayilar['durak_' + tur] += 1

                uygun = (
                    bulunan == beklenen
                    if tur == 'kod'
                    else beklenen <= bulunan
                )

                if not uygun:
                    hatalar.append({
                        'tur': tur,
                        'sorgu': sorgu,
                        'beklenen': sorted(beklenen),
                        'bulunan': sorted(bulunan),
                    })

        yerler = {
            y['yer_id']: y
            for y in veri['yerler']
        }

        adlar = [
            (y['yer_id'], y['ad'])
            for y in yerler.values()
        ]
        adlar.extend(
            (a['yer_id'], a['ad'])
            for a in veri['yer_adlari']
        )

        indeks = YerIndeksi([
            (
                i, yerler[i]['ad'], yerler[i]['tur'],
                yerler[i]['enlem'], yerler[i]['boylam'], ad,
            )
            for i, ad in adlar
        ])

        for kimlik, ad in adlar:
            sorgular = {
                'tam_ad': ad,
                'ascii': ascii_metin(ad),
                'bosluksuz': ad.replace(' ', ''),
            }

            for tur, sorgu in sorgular.items():
                bulunan = {
                    y['yer_id']
                    for y in indeks.ara(
                        sorgu,
                        limit=max(len(yerler), 8),
                    )['yerler']
                }
                sayilar['yer_' + tur] += 1

                if kimlik not in bulunan:
                    hatalar.append({
                        'tur': 'yer_' + tur,
                        'sorgu': sorgu,
                        'beklenen_yer_id': kimlik,
                        'bulunan': sorted(bulunan),
                    })

        durak_kodlari = {
            str(d['durak_kodu'])
            for d in veri['duraklar']
        }
        hat_kodlari = {
            str(h['hat_kodu'])
            for h in veri['hatlar']
        }

        yollar = defaultdict(list)
        kullanim = Counter()

        for r in veri['hat_duraklar']:
            hat = str(r['hat_kodu'])
            durak = str(r['durak_kodu'])

            if (
                hat not in hat_kodlari
                or durak not in durak_kodlari
            ):
                hatalar.append({
                    'tur': 'kopuk_hat_durak',
                    'kayit': r,
                })

            yollar[(hat, r['yon'])].append(r['sira'])
            kullanim[durak] += 1

        for (hat, yon), siralar in yollar.items():
            if sorted(siralar) != list(
                range(1, len(siralar) + 1)
            ):
                hatalar.append({
                    'tur': 'durak_sirasi',
                    'hat': hat,
                    'yon': yon,
                })

        for d in veri['duraklar']:
            lat, lon = d['enlem'], d['boylam']

            if not (
                isinstance(lat, (int, float))
                and isinstance(lon, (int, float))
                and math.isfinite(lat)
                and math.isfinite(lon)
                and -90 <= lat <= 90
                and -180 <= lon <= 180
                and (lat != 0 or lon != 0)
            ):
                hatalar.append({
                    'tur': 'durak_koordinati',
                    'kod': d['durak_kodu'],
                })

        return {
            'kontroller': dict(sayilar),
            'hata_sayisi': len(hatalar),
            'hatalar': hatalar,
            'hat_baglantisi_olmayan_duraklar': sorted(
                k for k in durak_kodlari
                if not kullanim[k]
            ),
            'kapsam': (
                'Kayitlardan uretilen arama kontrolleri ve '
                'baglanti/sira tutarliligi. Canli harita kapsamasi, '
                'tum yazim hatalari, en iyi rota ve saha '
                'dogrulugu olculmez.'
            ),
        }
    finally:
        eslestirici.eslestirme_metni = eski


def main():
    from db import baglanti_ac

    sorgular = {
        'duraklar': (
            'SELECT durak_kodu, durak_adi, enlem, boylam '
            'FROM public.duraklar ORDER BY durak_kodu'
        ),
        'hatlar': (
            'SELECT hat_kodu, hat_adi '
            'FROM public.hatlar ORDER BY hat_kodu'
        ),
        'hat_duraklar': (
            'SELECT hat_kodu, yon, sira, durak_kodu '
            'FROM public.hat_duraklar '
            'ORDER BY hat_kodu, yon, sira'
        ),
        'yerler': (
            'SELECT yer_id, ad, tur, enlem, boylam '
            'FROM public.yerler ORDER BY yer_id'
        ),
        'yer_adlari': (
            'SELECT yer_id, ad '
            'FROM public.yer_adlari ORDER BY yer_id, ad'
        ),
    }

    veri = {}

    with baglanti_ac() as conn:
        with conn.cursor() as cur:
            cur.execute(
                'SET TRANSACTION ISOLATION LEVEL '
                'REPEATABLE READ, READ ONLY'
            )

            for ad, sql in sorgular.items():
                cur.execute(sql)
                alanlar = [
                    sutun.name
                    for sutun in cur.description
                ]
                veri[ad] = [
                    dict(zip(alanlar, r))
                    for r in cur.fetchall()
                ]

        conn.rollback()

    rapor = tara(veri)

    klasor = (
        Path(os.environ.get(
            'LOCALAPPDATA', str(Path.home())
        ))
        / 'akilli-ulasim-inceleme'
    )
    klasor.mkdir(parents=True, exist_ok=True)

    dosya = klasor / (
        'toplu_arama_'
        + datetime.now().strftime('%Y%m%d_%H%M%S_%f')
        + '.json'
    )

    dosya.write_text(
        json.dumps(rapor, ensure_ascii=False, indent=2),
        encoding='utf-8',
    )

    for tur, adet in rapor['kontroller'].items():
        print(tur + ':', adet)

    print('Hata:', rapor['hata_sayisi'])
    print(
        'Hatta bagli olmayan durak (uyari):',
        len(rapor['hat_baglantisi_olmayan_duraklar']),
    )
    print('Veritabani degistirilmedi.')
    print('Rapor:', dosya)

    if rapor['hata_sayisi']:
        raise SystemExit(1)




def harita_kaynaklarini_kontrol_et():
    import json
    import os
    from datetime import datetime
    from pathlib import Path

    from db import baglanti_ac
    from geocoding import (
        adres_adaylarini_bul,
        GeocodingError,
    )
    from yer_aramasi import resmi_yer_ara
    from konum_cozumu import _duraklar

    with baglanti_ac() as conn:
        with conn.cursor() as cur:
            cur.execute("SET TRANSACTION READ ONLY")
            cur.execute(
                "SELECT yer_id, ad, kaynak "
                "FROM public.yerler ORDER BY yer_id"
            )
            yerler = cur.fetchall()
        conn.rollback()

    onbellek = {}
    sonuclar = []

    for sira, (yer_id, ad, kaynak) in enumerate(yerler, 1):
        anahtar = " ".join(ad.casefold().split())

        if anahtar not in onbellek:
            try:
                resmi = resmi_yer_ara(ad)

                adaylar = (
                    [resmi]
                    if resmi
                    else adres_adaylarini_bul(ad)
                )

                duraklar = (
                    []
                    if adaylar
                    else _duraklar(ad)
                )

                durum = (
                    "resmi_kaynakta_bulundu" if resmi else
                    "harita_adayi_bulundu" if adaylar else
                    "durak_secimi_gerekli" if duraklar else
                    "konum_dogrulanamadi"
                )

                onbellek[anahtar] = {
                    "durum": durum,
                    "adaylar": adaylar,
                    "durak_onerileri": duraklar,
                }

            except GeocodingError as hata:
                onbellek[anahtar] = {
                    "durum": "servis_hatasi",
                    "hata": str(hata),
                }

            except Exception as hata:
                onbellek[anahtar] = {
                    "durum": "teknik_hata",
                    "hata_turu": type(hata).__name__,
                    "hata": str(hata),
                }

        sonuc = {
            "yer_id": yer_id,
            "ad": ad,
            "katalog_kaynagi": kaynak,
            **onbellek[anahtar],
        }
        sonuclar.append(sonuc)

        print(
            f"{sira:02}/{len(yerler)} "
            f"{ad}: {sonuc['durum']}",
            flush=True,
        )

    ozet = {}

    for r in sonuclar:
        ozet[r["durum"]] = (
            ozet.get(r["durum"], 0) + 1
        )

    klasor = (
        Path(os.environ.get(
            "LOCALAPPDATA", str(Path.home())
        ))
        / "akilli-ulasim-inceleme"
    )
    klasor.mkdir(parents=True, exist_ok=True)

    dosya = klasor / (
        "kaynak_kontrol_"
        + datetime.now().strftime("%Y%m%d_%H%M%S_%f")
        + ".json"
    )

    dosya.write_text(
        json.dumps(
            {
                "ozet": ozet,
                "sonuclar": sonuclar,
                "kapsam": (
                    "Kaynak ve aday durak kontroludur. "
                    "Saha dogrulugu, yurunebilirlik ve "
                    "sefer uyumu olculmez."
                ),
            },
            ensure_ascii=False,
            indent=2,
            default=str,
        ),
        encoding="utf-8",
    )

    print(json.dumps(
        ozet,
        ensure_ascii=False,
        indent=2,
    ))
    print("Veritabani degistirilmedi.")
    print("Rapor:", dosya)


if __name__ == '__main__':
    import sys
    if '--kaynak' in sys.argv:
        harita_kaynaklarini_kontrol_et()
    else:
        main()
