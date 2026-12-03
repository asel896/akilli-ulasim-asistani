import argparse
import hashlib
import json
import math
import os
import sys
from datetime import datetime, timezone
from pathlib import Path


PLAN = {'surum': 1,
 'kaynak_zip_sha256': '23541cb6e3e424b6d301234b7e6bddcdb49f4d898175a07ea0aa80c53a64da0c',
 'kaynak_baslangic_utc': '2026-11-27T12:06:44.587973+00:00',
 'kaynak_bitis_utc': '2026-11-27T12:09:03.445182+00:00',
 'duraklar': [{'durak_kodu': '11326',
               'once': {'enlem': 38.4850785, 'boylam': 38.3507586},
               'sonra': {'enlem': 38.486748, 'boylam': 38.350171}},
              {'durak_kodu': '11709',
               'once': {'durak_adi': '11709- YENİBAHAR CAD. 3'},
               'sonra': {'durak_adi': '11709- ŞÖNİM DURAĞI'}},
              {'durak_kodu': '11892',
               'once': {'durak_adi': '11892- YEŞİLYURT KAYMAKAMLIĞI'},
               'sonra': {'durak_adi': '11892- YEŞİLYURT CADDESİ'}},
              {'durak_kodu': '13841',
               'once': {'durak_adi': '13841- ŞAHİN ORHAN ÜNSAL İ.O.'},
               'sonra': {'durak_adi': '13841- ŞEHİT ORHAN ÜNSAL İ.O.'}}],
 'yonler': [{'hat_kodu': '11B',
             'yon': 'gidis',
             'once': ['11696',
                      '11697',
                      '11698',
                      '11699',
                      '11700',
                      '11701',
                      '11702',
                      '11703',
                      '10182',
                      '10183',
                      '10184',
                      '10185',
                      '10186',
                      '10187',
                      '10920',
                      '10921',
                      '11748',
                      '11706',
                      '11707',
                      '11708',
                      '11709',
                      '11710',
                      '11711',
                      '11712',
                      '11713',
                      '11714',
                      '11715',
                      '11716',
                      '11717',
                      '11718',
                      '11719',
                      '11720',
                      '11721',
                      '11722',
                      '11723',
                      '11724',
                      '11725',
                      '11726'],
             'sonra': ['11696',
                       '11697',
                       '11698',
                       '11699',
                       '11700',
                       '11701',
                       '11702',
                       '11703',
                       '10182',
                       '10183',
                       '10184',
                       '10185',
                       '10186',
                       '10187',
                       '10920',
                       '10921',
                       '11748',
                       '11706',
                       '11707',
                       '11708',
                       '11709',
                       '11710',
                       '11711',
                       '11712',
                       '11713',
                       '11714',
                       '11715',
                       '11716',
                       '11717',
                       '11718',
                       '11719',
                       '11720',
                       '11721',
                       '11722',
                       '11723',
                       '11724',
                       '11725'],
             'kaynak_url': 'https://motas.com.tr/ulasim/hatlar/11b-cosnuk-merkez-mbb-ozalper-mihlidut-cad-bostanbasi-toki'},
            {'hat_kodu': '14B',
             'yon': 'gidis',
             'once': ['10362',
                      '10001',
                      '10170',
                      '10694',
                      '13771',
                      '13772',
                      '13773',
                      '13774',
                      '13775',
                      '14322',
                      '14321',
                      '14308',
                      '14323',
                      '14311',
                      '14312',
                      '14313',
                      '14314',
                      '14315',
                      '14316',
                      '14317',
                      '14318',
                      '14319',
                      '14320',
                      '13854',
                      '13855',
                      '13856',
                      '13857',
                      '13858',
                      '10520'],
             'sonra': ['10001',
                       '10170',
                       '10694',
                       '13771',
                       '13772',
                       '13773',
                       '13774',
                       '13775',
                       '14322',
                       '14321',
                       '14308',
                       '14323',
                       '14311',
                       '14312',
                       '14313',
                       '14314',
                       '14315',
                       '14316',
                       '14317',
                       '14318',
                       '14319',
                       '14320',
                       '13854',
                       '13855',
                       '13856',
                       '13857',
                       '13858',
                       '10520'],
             'kaynak_url': 'https://motas.com.tr/ulasim/hatlar/14b-maliye-tastepe-toki'},
            {'hat_kodu': '20A-G',
             'yon': 'donus',
             'once': ['11670',
                      '11671',
                      '11672',
                      '11673',
                      '11674',
                      '10315',
                      '11675',
                      '11676',
                      '11677',
                      '11678',
                      '11679',
                      '11680',
                      '11681',
                      '11682',
                      '11683',
                      '11684',
                      '11685',
                      '11686',
                      '11687',
                      '11688',
                      '11689',
                      '11690',
                      '11691',
                      '11692',
                      '11693',
                      '12772',
                      '10001'],
             'sonra': ['11670',
                       '11671',
                       '11672',
                       '11673',
                       '11674',
                       '10315',
                       '11675',
                       '11676',
                       '11677',
                       '11678',
                       '11679',
                       '11680',
                       '11681',
                       '11682',
                       '11683',
                       '11684',
                       '11685',
                       '11686',
                       '11687',
                       '11688',
                       '11689',
                       '11690',
                       '11691',
                       '11692',
                       '11693',
                       '12772',
                       '10169'],
             'kaynak_url': 'https://motas.com.tr/ulasim/hatlar/20a-g-maliye-pasakosku-banazi-gokce-mah'},
            {'hat_kodu': '20A-G',
             'yon': 'gidis',
             'once': ['10001',
                      '11624',
                      '11625',
                      '11626',
                      '11627',
                      '11628',
                      '11629',
                      '11630',
                      '11631',
                      '11632',
                      '11633',
                      '11634',
                      '11635',
                      '11636',
                      '11637',
                      '11638',
                      '11639',
                      '11640',
                      '11641',
                      '11642',
                      '11643',
                      '11644',
                      '14232',
                      '14233',
                      '14234',
                      '14235',
                      '14236',
                      '14237',
                      '14238',
                      '14239',
                      '11646',
                      '11647',
                      '11648',
                      '11649',
                      '13357',
                      '13358',
                      '13359',
                      '13360',
                      '13361',
                      '13362',
                      '11652',
                      '11651'],
             'sonra': ['10169',
                       '11624',
                       '11625',
                       '11626',
                       '11627',
                       '11628',
                       '11629',
                       '11630',
                       '11631',
                       '11632',
                       '11633',
                       '11634',
                       '11635',
                       '11636',
                       '11637',
                       '11638',
                       '11639',
                       '11640',
                       '11641',
                       '11642',
                       '11643',
                       '11644',
                       '14232',
                       '14233',
                       '14234',
                       '14235',
                       '14236',
                       '14237',
                       '14238',
                       '14239',
                       '11646',
                       '11647',
                       '11648',
                       '11649',
                       '13357',
                       '13358',
                       '13359',
                       '13360',
                       '13361',
                       '13362',
                       '11652',
                       '11651'],
             'kaynak_url': 'https://motas.com.tr/ulasim/hatlar/20a-g-maliye-pasakosku-banazi-gokce-mah'},
            {'hat_kodu': '253',
             'yon': 'gidis',
             'once': ['10001',
                      '10366',
                      '10367',
                      '10368',
                      '10369',
                      '10370',
                      '10371',
                      '10372',
                      '10373',
                      '10374',
                      '10375',
                      '10376',
                      '10377',
                      '10378',
                      '10379',
                      '10380',
                      '10381',
                      '10382',
                      '10383',
                      '10384',
                      '10385',
                      '10386',
                      '10387',
                      '10388',
                      '10676',
                      '11149',
                      '11286',
                      '11287',
                      '11288',
                      '11289',
                      '11290',
                      '11291',
                      '11292',
                      '11293',
                      '11294',
                      '11295',
                      '11296',
                      '11297',
                      '11298',
                      '11299',
                      '11300',
                      '11301',
                      '11302',
                      '11303',
                      '11304',
                      '11305',
                      '11306',
                      '11154',
                      '11155',
                      '11307',
                      '10414',
                      '10415',
                      '10416',
                      '10417',
                      '10418',
                      '10419',
                      '10420',
                      '10421',
                      '10422',
                      '10423',
                      '10424',
                      '10425',
                      '10426',
                      '10427',
                      '10428',
                      '10429',
                      '10430',
                      '10431',
                      '10432',
                      '10433',
                      '10434',
                      '10435',
                      '10436',
                      '10362',
                      '10437'],
             'sonra': ['10001',
                       '10366',
                       '10367',
                       '10368',
                       '10369',
                       '10370',
                       '10371',
                       '10372',
                       '10373',
                       '10374',
                       '10375',
                       '10376',
                       '10377',
                       '10378',
                       '10379',
                       '10380',
                       '10381',
                       '10382',
                       '10383',
                       '10384',
                       '10385',
                       '10386',
                       '10387',
                       '10388',
                       '10676',
                       '11149',
                       '11286',
                       '11287',
                       '11288',
                       '11289',
                       '11290',
                       '11291',
                       '11292',
                       '11293',
                       '11294',
                       '11295',
                       '11296',
                       '11297',
                       '11298',
                       '11299',
                       '11300',
                       '11301',
                       '11302',
                       '11303',
                       '11304',
                       '11305',
                       '11306',
                       '11154',
                       '11155',
                       '11307',
                       '10414',
                       '10415',
                       '10416',
                       '10417',
                       '10418',
                       '10419',
                       '10420',
                       '10421',
                       '10422',
                       '10423',
                       '10424',
                       '10425',
                       '10426',
                       '10427',
                       '10428',
                       '10429',
                       '10430',
                       '10431',
                       '10432',
                       '10433',
                       '10434',
                       '10435',
                       '10436',
                       '10437'],
             'kaynak_url': 'https://motas.com.tr/ulasim/hatlar/253-maliye-battalgazi-turgut-ozal-unv'},
            {'hat_kodu': '2C-1',
             'yon': 'donus',
             'once': ['12988',
                      '12989',
                      '12990',
                      '12991',
                      '12993',
                      '12968',
                      '12972',
                      '12973',
                      '12974',
                      '12975',
                      '12976',
                      '12977',
                      '12978',
                      '12979',
                      '12980',
                      '14228',
                      '14207',
                      '14208',
                      '12198',
                      '12199',
                      '12200',
                      '12201',
                      '12202',
                      '12592',
                      '14260',
                      '12628',
                      '14262',
                      '12601',
                      '12792',
                      '12518',
                      '12519',
                      '12520',
                      '12204',
                      '12205',
                      '12508',
                      '12207',
                      '12208',
                      '10153',
                      '10154',
                      '10155',
                      '10156',
                      '10157',
                      '10158',
                      '10159',
                      '10160',
                      '10161',
                      '10162',
                      '10163',
                      '10164',
                      '10165',
                      '10166',
                      '10167',
                      '10168',
                      '10169',
                      '10362'],
             'sonra': ['12988',
                       '12989',
                       '12990',
                       '12991',
                       '12993',
                       '12968',
                       '12972',
                       '12973',
                       '12974',
                       '12975',
                       '12976',
                       '12977',
                       '12978',
                       '12979',
                       '12980',
                       '14228',
                       '14207',
                       '14208',
                       '12198',
                       '12199',
                       '12200',
                       '12201',
                       '12202',
                       '12592',
                       '14260',
                       '12628',
                       '14262',
                       '12601',
                       '12792',
                       '12518',
                       '12519',
                       '12520',
                       '12204',
                       '12205',
                       '12508',
                       '12207',
                       '12208',
                       '10153',
                       '10154',
                       '10155',
                       '10156',
                       '10157',
                       '10158',
                       '10159',
                       '10160',
                       '10161',
                       '10162',
                       '10163',
                       '10164',
                       '10165',
                       '10166',
                       '10167',
                       '10168',
                       '10169',
                       '10001'],
             'kaynak_url': 'https://motas.com.tr/ulasim/hatlar/2c-1-maliye-masti-tozal-unv-yk-ikizce-2bolge'},
            {'hat_kodu': '80',
             'yon': 'donus',
             'once': ['12214',
                      '11023',
                      '11024',
                      '11025',
                      '11026',
                      '11027',
                      '11028',
                      '11031',
                      '11032',
                      '11033',
                      '11034',
                      '11035',
                      '11036',
                      '11037',
                      '11038',
                      '11039',
                      '10436',
                      '10437',
                      '10362',
                      '10002',
                      '10003',
                      '10004',
                      '10005',
                      '10006',
                      '10007',
                      '10008',
                      '10010',
                      '10011',
                      '12216'],
             'sonra': ['12214',
                       '11023',
                       '11024',
                       '11025',
                       '11026',
                       '11027',
                       '11028',
                       '11031',
                       '11032',
                       '11033',
                       '11034',
                       '11035',
                       '11036',
                       '11037',
                       '11038',
                       '11039',
                       '10436',
                       '10437',
                       '10001',
                       '10002',
                       '10003',
                       '10004',
                       '10005',
                       '10006',
                       '10007',
                       '10008',
                       '10010',
                       '10011',
                       '12216'],
             'kaynak_url': 'https://motas.com.tr/ulasim/hatlar/80-masti-inonu-unv-trambus-hatti'}]}

PLAN_SHA256 = 'ba8ed34374110620d36f550a76cfd8961944fb2fb1cc2cf4a9a79e1a41cdfbd1'


def plan_dogrula():
    ozet = hashlib.sha256(json.dumps(
        PLAN, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")).hexdigest()
    if ozet != PLAN_SHA256:
        raise ValueError("Güncelleme planı değişmiş; işlem durduruldu.")
    if PLAN["surum"] != 1:
        raise ValueError("Desteklenmeyen plan sürümü.")
    for d in PLAN["duraklar"]:
        if set(d["once"]) != set(d["sonra"]):
            raise ValueError("Eski ve yeni durak alanları uyuşmuyor.")
        if not set(d["once"]) <= {"durak_adi", "enlem", "boylam"}:
            raise ValueError("Beklenmeyen durak alanı.")
        for degerler in (d["once"], d["sonra"]):
            for alan, deger in degerler.items():
                if alan == "durak_adi":
                    if not isinstance(deger, str) or not deger.strip():
                        raise ValueError("Durak adı boş.")
                else:
                    sinir = 90 if alan == "enlem" else 180
                    if not math.isfinite(float(deger)) or not -sinir <= float(deger) <= sinir:
                        raise ValueError("Geçersiz plan koordinatı.")
    if len({d["durak_kodu"] for d in PLAN["duraklar"]}) != len(PLAN["duraklar"]):
        raise ValueError("Planda tekrarlanan durak var.")
    if len({(d["hat_kodu"], d["yon"]) for d in PLAN["yonler"]}) != len(PLAN["yonler"]):
        raise ValueError("Planda tekrarlanan hat/yön var.")
    for d in PLAN["yonler"]:
        if d["yon"] not in ("gidis", "donus"):
            raise ValueError("Geçersiz yön.")
        if not d["once"] or not d["sonra"]:
            raise ValueError("Boş yön listesi uygulanmaz.")
        if any(not isinstance(k, str) or not k.strip() for k in d["once"] + d["sonra"]):
            raise ValueError("Geçersiz durak kodu.")


def alanlar_ayni(kayit, beklenen):
    for alan, deger in beklenen.items():
        if alan in ("enlem", "boylam"):
            try:
                if not math.isclose(float(kayit[alan]), float(deger), rel_tol=0, abs_tol=1e-9):
                    return False
            except (TypeError, ValueError, OverflowError):
                return False
        elif kayit.get(alan) != deger:
            return False
    return True


def durumlari_oku(imlec):
    durumlar = []
    onceki = {"duraklar": [], "hat_duraklar": []}
    for d in PLAN["duraklar"]:
        imlec.execute(
            "SELECT durak_kodu, durak_adi, enlem, boylam FROM public.duraklar WHERE durak_kodu = %s",
            (d["durak_kodu"],),
        )
        satirlar = imlec.fetchall()
        if len(satirlar) != 1:
            raise ValueError(f"Durak tek kayıt olarak bulunamadı: {d['durak_kodu']}")
        kayit = dict(zip(("durak_kodu", "durak_adi", "enlem", "boylam"), satirlar[0]))
        kayit["durak_kodu"] = str(kayit["durak_kodu"])
        onceki["duraklar"].append(kayit)
        durum = "eski" if alanlar_ayni(kayit, d["once"]) else (
            "yeni" if alanlar_ayni(kayit, d["sonra"]) else "beklenmeyen"
        )
        durumlar.append((f"Durak {d['durak_kodu']}", durum))
    for d in PLAN["yonler"]:
        imlec.execute(
            "SELECT hat_kodu, yon, sira, durak_kodu FROM public.hat_duraklar WHERE hat_kodu = %s AND yon = %s ORDER BY sira",
            (d["hat_kodu"], d["yon"]),
        )
        satirlar = imlec.fetchall()
        onceki["hat_duraklar"].extend(
            dict(zip(("hat_kodu", "yon", "sira", "durak_kodu"), r)) for r in satirlar
        )
        sira_duzgun = [r[2] for r in satirlar] == list(range(1, len(satirlar) + 1))
        kodlar = [str(r[3]) for r in satirlar]
        durum = "eski" if sira_duzgun and kodlar == d["once"] else (
            "yeni" if sira_duzgun and kodlar == d["sonra"] else "beklenmeyen"
        )
        durumlar.append((f"{d['hat_kodu']}/{d['yon']}", durum))
    return durumlar, onceki


def yedek_yaz(dizin, veritabani, onceki):
    dizin = Path(dizin)
    dizin.mkdir(parents=True, exist_ok=True)
    dosya = dizin / ("motas_oncesi_" + datetime.now().strftime("%Y%m%d_%H%M%S_%f") + ".json")
    veri = {
        "surum": 1,
        "olusturuldu_utc": datetime.now(timezone.utc).isoformat(),
        "veritabani": veritabani,
        "plan_sha256": PLAN_SHA256,
        "kaynak_zip_sha256": PLAN["kaynak_zip_sha256"],
        "aciklama": "İşlem öncesi etkilenecek kayıtlar; bu dosyanın varlığı güncellemenin tamamlandığını göstermez.",
        "onceki_kayitlar": onceki,
        "plan": PLAN,
    }
    with dosya.open("x", encoding="utf-8") as f:
        json.dump(veri, f, ensure_ascii=False, indent=2, allow_nan=False)
        f.write("\n")
        f.flush()
        os.fsync(f.fileno())
    return dosya.resolve()


def guncelle(baglanti, uygula=False, yedek_dizini="rapor/motas_yedekler"):
    plan_dogrula()
    yedek = None
    try:
        with baglanti.cursor() as imlec:
            kip = "READ WRITE" if uygula else "READ ONLY"
            imlec.execute(f"SET TRANSACTION ISOLATION LEVEL SERIALIZABLE, {kip}")
            imlec.execute("SET LOCAL lock_timeout = '10s'")
            imlec.execute("SET LOCAL statement_timeout = '60s'")
            if uygula:
                imlec.execute("LOCK TABLE public.duraklar, public.hat_duraklar IN SHARE ROW EXCLUSIVE MODE")
            imlec.execute("SELECT current_database()")
            veritabani = imlec.fetchone()[0]
            durumlar, onceki = durumlari_oku(imlec)
            if all(d == "yeni" for _, d in durumlar):
                baglanti.rollback()
                return {"durum": "ZATEN_GUNCEL", "yedek": None}
            uyusmayanlar = [ad for ad, durum in durumlar if durum != "eski"]
            if uyusmayanlar:
                raise ValueError(
                    "Veritabanı rapordaki eski hâlle uyuşmuyor. Hiçbir değişiklik uygulanmadı: "
                    + ", ".join(uyusmayanlar)
                )
            imlec.execute("SELECT durak_kodu FROM public.duraklar")
            mevcut_kodlar = {str(r[0]) for r in imlec.fetchall()}
            gerekli = {k for d in PLAN["yonler"] for k in d["sonra"]}
            if gerekli - mevcut_kodlar:
                raise ValueError("Yeni sıralamadaki duraklar veritabanında eksik: " + ", ".join(sorted(gerekli-mevcut_kodlar)))
            imlec.execute("SELECT COUNT(*) FROM public.hat_duraklar")
            toplam_once = imlec.fetchone()[0]
            beklenen_toplam = toplam_once + sum(len(d["sonra"])-len(d["once"]) for d in PLAN["yonler"])
            if not uygula:
                baglanti.rollback()
                return {"durum": "ON_KONTROL_GECTI", "yedek": None, "beklenen_hat_durak_sayisi": beklenen_toplam}
            yedek = yedek_yaz(yedek_dizini, veritabani, onceki)
            print(f"Değişecek kayıtların yedeği: {yedek}", flush=True)
            for d in PLAN["duraklar"]:
                alanlar = sorted(d["sonra"])
                atamalar = ", ".join(f"{alan} = %s" for alan in alanlar)
                imlec.execute(
                    f"UPDATE public.duraklar SET {atamalar} WHERE durak_kodu = %s",
                    tuple(d["sonra"][a] for a in alanlar) + (d["durak_kodu"],),
                )
                if imlec.rowcount != 1:
                    raise RuntimeError("Durak güncellemesinin kayıt sayısı beklenenden farklı.")
            for d in PLAN["yonler"]:
                imlec.execute(
                    "DELETE FROM public.hat_duraklar WHERE hat_kodu = %s AND yon = %s",
                    (d["hat_kodu"], d["yon"]),
                )
                if imlec.rowcount != len(d["once"]):
                    raise RuntimeError("Eski yön listesinin kayıt sayısı değişmiş.")
                imlec.executemany(
                    "INSERT INTO public.hat_duraklar (hat_kodu, yon, sira, durak_kodu) VALUES (%s, %s, %s, %s)",
                    [(d["hat_kodu"], d["yon"], sira, kod) for sira, kod in enumerate(d["sonra"], 1)],
                )
            durumlar, _ = durumlari_oku(imlec)
            if not all(d == "yeni" for _, d in durumlar):
                raise RuntimeError("İşlem sonu kayıt kontrolü geçmedi.")
            imlec.execute("SELECT COUNT(*) FROM public.hat_duraklar")
            toplam_sonra = imlec.fetchone()[0]
            if toplam_sonra != beklenen_toplam:
                raise RuntimeError("Toplam hat-durak sayısı beklenen değerle uyuşmuyor.")
        baglanti.commit()
        return {"durum": "GUNCELLENDI", "yedek": str(yedek), "hat_durak_sayisi": toplam_sonra}
    except BaseException:
        baglanti.rollback()
        raise


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--uygula", action="store_true")
    p.add_argument("--yedek-dizini", default="rapor/motas_yedekler")
    args = p.parse_args()
    try:
        plan_dogrula()
        print("MOTAŞ DOĞRULANMIŞ FARK GÜNCELLEMESİ")
        print("Kip:", "YEDEK AL VE UYGULA" if args.uygula else "SALT OKUNUR ÖN KONTROL")
        print("Durak kayıtları: 3 ad değişikliği, 1 koordinat değişikliği")
        print("Hat/yön listeleri:", ", ".join(f"{d['hat_kodu']}/{d['yon']}" for d in PLAN["yonler"]))
        print("Hat-durak satır değişimi:", sum(len(d["sonra"])-len(d["once"]) for d in PLAN["yonler"]))
        from db import baglanti_ac
        with baglanti_ac() as baglanti:
            sonuc = guncelle(baglanti, args.uygula, args.yedek_dizini)
        print("SONUÇ:", sonuc["durum"])
        if sonuc["durum"] == "ON_KONTROL_GECTI":
            print("Veritabanına yazılmadı. Uygulamak için aynı komuta --uygula ekle.")
        elif sonuc["durum"] == "GUNCELLENDI":
            print("İşlem sonu kontrolleri geçti ve değişiklikler kaydedildi.")
            print("Toplam hat-durak kaydı:", sonuc["hat_durak_sayisi"])
            print("FastAPI sunucusunu yeniden başlat; ardından testleri ve MOTAŞ karşılaştırmasını tekrar çalıştır.")
        else:
            print("Planın bütün yeni değerleri zaten mevcut; tekrar uygulanmadı.")
        return 0
    except Exception as hata:
        print(f"İŞLEM TAMAMLANAMADI: {type(hata).__name__}: {hata}")
        print("İşlem içindeki bir hatada commit öncesi değişiklikler geri alınır.")
        return 1


if __name__ == "__main__":
    sys.exit(main())
