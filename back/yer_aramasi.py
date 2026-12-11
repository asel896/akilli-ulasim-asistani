"""Yer kataloğunda ad araması.

Türkçe karakter, ek/kısaltma ve kontrollü yazım benzerliğiyle eşleştirir.
Emin olmadığında rastgele yer seçmez; adayları döndürüp seçtirir.
"""

import logging
import re
import time
from collections import defaultdict
from threading import Lock

from durak_eslestirme import (
    benzerlik_maliyeti,
    eslestirme_metni,
    harf_uzakligi,
)

_log = logging.getLogger(__name__)


YER_ESDEGERLERI = {
    "univ": "universitesi",
    "uni": "universitesi",
    "universite": "universitesi",
    "fak": "fakultesi",
    "fakulte": "fakultesi",
    "hast": "hastanesi",
    "hastane": "hastanesi",
    "yurt": "yurdu",
    "kampus": "kampusu",
    "yuksekokul": "yuksekokulu",
    "myo": "meslek yuksekokulu",
}


GENEL_SOZCUKLER = {
    "universitesi", "fakultesi", "hastanesi", "yurdu", "avm", "kampusu",
    "yuksekokulu", "meslek", "merkez", "merkezi", "arastirma", "egitim",
    "ve", "devlet", "ozel", "tip", "muzesi", "stadyumu", "park",
    "kiz", "erkek", "ogrenci", "belediyesi", "sehir",
}

KESIN_ASAMALAR = ("tam", "bosluksuz")


def yer_metni(metin):
    """Yer adını karşılaştırma biçimine getirir."""
    metin = re.sub(r"['’ʼ`´]\w*", "", str(metin or ""))
    metin = eslestirme_metni(metin).replace(
        "alisveris merkezi",
        "avm",
    )

    kelimeler = []

    for k in metin.split():
        kelimeler.extend(
            YER_ESDEGERLERI.get(k, k).split()
        )

    return " ".join(kelimeler)


def _coklu_yazim_maliyeti(aranan, aday):
    a = aranan.split()
    b = aday.split()

    if len(a) != len(b) or len(a) < 2:
        return None

    if re.findall(r"\d+", aranan) != re.findall(r"\d+", aday):
        return None

    kurum_turleri = {
        "universitesi", "fakultesi", "hastanesi",
        "yurdu", "yuksekokulu", "kampusu",
    }

    toplam = 0
    hatali_kelime = 0
    uzunluk = sum(len(k) for k in a)

    for x, y in zip(a, b):
        if x == y:
            continue

        if (
            not x.isalpha()
            or not y.isalpha()
            or min(len(x), len(y)) < 4
            or x[0] != y[0]
            or x in kurum_turleri
            or y in kurum_turleri
        ):
            return None

        maliyet = harf_uzakligi(x, y)

        if maliyet > 2:
            return None

        toplam += maliyet
        hatali_kelime += 1

    if (
        hatali_kelime == 0
        or hatali_kelime > 2
        or toplam > 3
        or toplam / max(uzunluk, 1) > 0.30
    ):
        return None

    return toplam

def _genis_oneri_maliyeti(aranan, aday):
    a = aranan.split()
    b = aday.split()

    if len(a) < 2 or len(a) != len(b):
        return None

    if re.findall(r"\d+", aranan) != re.findall(r"\d+", aday):
        return None

    kurum_turleri = {
        "universitesi", "fakultesi", "hastanesi",
        "yurdu", "yuksekokulu", "kampusu",
    }

    toplam = 0
    hatali = 0
    uzunluk = sum(len(k) for k in a)
    ozgun = False

    for x, y in zip(a, b):
        if (
            y not in GENEL_SOZCUKLER
            and min(len(x), len(y)) >= 6
        ):
            ozgun = True

        if x == y:
            continue

        if (
            not x.isalpha()
            or not y.isalpha()
            or min(len(x), len(y)) < 4
            or x[0] != y[0]
            or x in kurum_turleri
            or y in kurum_turleri
        ):
            return None

        maliyet = harf_uzakligi(x, y)
        sinir = 3 if min(len(x), len(y)) >= 7 else 2

        if maliyet > sinir:
            return None

        toplam += maliyet
        hatali += 1

    if (
        not ozgun
        or uzunluk < 12
        or hatali == 0
        or hatali > 2
        or toplam > 5
        or toplam / uzunluk > 0.35
    ):
        return None

    return toplam

class YerIndeksi:
    """satirlar: (yer_id, ad, tur, enlem, boylam, eslesen_ad) demetleri."""

    def __init__(self, satirlar):
        self.yerler = {}
        self.adlar = defaultdict(set)

        for yer_id, ad, tur, enlem, boylam, eslesen in satirlar:
            self.yerler[yer_id] = {
                "yer_id": yer_id,
                "ad": ad,
                "tur": tur,
                "enlem": float(enlem),
                "boylam": float(boylam),
            }

            norm = yer_metni(eslesen)

            if norm:
                self.adlar[norm].add(yer_id)

    def _asamalar(self, q):
        kelimeler = set(q.split())
        bosluksuz = q.replace(" ", "")
        sayilar = re.findall(r"\d+", q)

        aday_adlar = [
            ad
            for ad in self.adlar
            if re.findall(r"\d+", ad) == sayilar
        ]

        yield "tam", [
            ad
            for ad in aday_adlar
            if ad == q
        ]

        yield "bosluksuz", [
            ad
            for ad in aday_adlar
            if ad.replace(" ", "") == bosluksuz
        ]

        yield "tum_sozcuk", [
            ad
            for ad in aday_adlar
            if kelimeler <= set(ad.split())
        ]

        sorgudaki_adlar = [
            ad
            for ad in aday_adlar
            if (
                len(ad.split()) >= 2
                and set(ad.split()) - GENEL_SOZCUKLER
                and f" {ad} " in f" {q} "
                and (
                    kelimeler - set(ad.split())
                ) <= GENEL_SOZCUKLER
                and (
                    {"fakultesi", "yuksekokulu", "kampusu"}
                    & kelimeler
                ) <= set(ad.split())
            )
        ]

        if sorgudaki_adlar:
            en_uzun = max(
                len(ad.split())
                for ad in sorgudaki_adlar
            )

            yield "ad_sorguda", [
                ad
                for ad in sorgudaki_adlar
                if len(ad.split()) == en_uzun
            ]

        maliyetler = []

        for ad in aday_adlar:
            maliyet = benzerlik_maliyeti(q, ad)

            if maliyet is None:
                maliyet = _coklu_yazim_maliyeti(q, ad)

            if maliyet is None:
                arananlar = q.split()
                adaylar = ad.split()

                if (
                    len(arananlar) >= 2
                    and len(arananlar) == len(adaylar)
                ):
                    farklar = [
                        (aranan, aday)
                        for aranan, aday in zip(
                            arananlar,
                            adaylar,
                        )
                        if aranan != aday
                    ]

                    ortak_ozgun = {
                        aranan
                        for aranan, aday in zip(
                            arananlar,
                            adaylar,
                        )
                        if aranan == aday
                    } - GENEL_SOZCUKLER

                    if len(farklar) == 1 and ortak_ozgun:
                        aranan, aday = farklar[0]

                        if (
                            len(aranan) == 3
                            and len(aday) == 4
                            and aranan.isalpha()
                            and aday.isalpha()
                            and aranan[0] == aday[0]
                            and harf_uzakligi(aranan, aday) == 1
                        ):
                            maliyet = 1

            if maliyet is not None:
                maliyetler.append((maliyet, ad))

        if maliyetler:
            en_az = min(
                maliyet
                for maliyet, _ in maliyetler
            )

            yield "benzer", [
                ad
                for maliyet, ad in maliyetler
                if maliyet == en_az
            ]

        genis_adaylar = []

        for ad in aday_adlar:
            maliyet = _genis_oneri_maliyeti(q, ad)

            if maliyet is not None:
                genis_adaylar.append((maliyet, ad))

        if genis_adaylar:
            en_az = min(
                maliyet
                for maliyet, _ in genis_adaylar
            )

            yield "yazim_onerisi", [
                ad
                for maliyet, ad in genis_adaylar
                if maliyet == en_az
            ]

    def ara(self, sorgu, limit=8):
        q = yer_metni(sorgu)

        if not q:
            return {"durum": "bos", "yerler": []}

        for asama, adlar in self._asamalar(q):
            bulunan = {}

            for ad in adlar:
                for yer_id in self.adlar[ad]:
                    bulunan.setdefault(yer_id, ad)

            if not bulunan:
                continue

            yerler = [
                {
                    **self.yerler[yer_id],
                    "eslesme_turu": asama,
                    "eslesen_ad": ad,
                }
                for yer_id, ad in bulunan.items()
            ]

            yerler.sort(
                key=lambda d: (
                    len(d["ad"]),
                    d["ad"],
                    d["yer_id"],
                )
            )

            kelimeler = set(q.split())
            ayirt_edici = kelimeler - GENEL_SOZCUKLER

            tek_belirgin_aday = (
                asama == "tum_sozcuk"
                and len(yerler) == 1
                and len(kelimeler) >= 2
                and bool(ayirt_edici)
                and (
                    set(
                        yer_metni(
                            yerler[0]["eslesen_ad"]
                        ).split()
                    ) - kelimeler
                ) <= {"ogrenci"}
            )

            kesin = (
                len(yerler) == 1
                and (
                    asama in KESIN_ASAMALAR
                    or tek_belirgin_aday
                )
            )

            return {
                "durum": (
                    "kesin"
                    if kesin
                    else "secim_gerekli"
                ),
                "eslesme_turu": asama,
                "toplam_aday": len(yerler),
                "yerler": yerler[:limit],
            }

        return {"durum": "bulunamadi", "yerler": []}


_YUKLE_SQL = """
    SELECT y.yer_id, y.ad, y.tur, y.enlem, y.boylam, y.ad
    FROM yerler AS y
    UNION
    SELECT y.yer_id, y.ad, y.tur, y.enlem, y.boylam, a.ad
    FROM yer_adlari AS a
    JOIN yerler AS y ON y.yer_id = a.yer_id
"""

_kilit = Lock()
_indeks = None
_yuklenme = 0.0


def indeksi_yukle(sure_saniye=300):
    global _indeks, _yuklenme

    with _kilit:
        if (
            _indeks is not None
            and time.monotonic() - _yuklenme < sure_saniye
        ):
            return _indeks

        from db import baglanti_ac

        with baglanti_ac() as baglanti:
            satirlar = baglanti.execute(
                _YUKLE_SQL
            ).fetchall()

        _indeks = YerIndeksi(satirlar)
        _yuklenme = time.monotonic()

        return _indeks


def yer_ara(sorgu, limit=8):
    try:
        return indeksi_yukle().ara(sorgu, limit)
    except Exception:
        _log.exception("Yer kataloğu okunamadı.")
        return {
            "durum": "servis_hatasi",
            "yerler": [],
        }


def yer_getir(yer_id):
    """Seçilen yerin alan sınırıyla birlikte tam kaydı."""
    from db import baglanti_ac

    with baglanti_ac() as baglanti:
        satir = baglanti.execute(
            """
            SELECT
                yer_id,
                ad,
                tur,
                enlem,
                boylam,
                alan_geojson,
                kaynak
            FROM yerler
            WHERE yer_id = %s
            """,
            (yer_id,),
        ).fetchone()

    if satir is None:
        return None

    (
        yer_id,
        ad,
        tur,
        enlem,
        boylam,
        alan,
        kaynak,
    ) = satir

    return {
        "yer_id": yer_id,
        "ad": ad,
        "tur": tur,
        "enlem": float(enlem),
        "boylam": float(boylam),
        "alan_geojson": alan,
        "kaynak": kaynak,
    }


def yer_koordinat_kaydi(yer):
    """rota_motoru.adaylari_bul'un beklediği 'adres_koordinati' biçimi."""
    return {
        "enlem": yer["enlem"],
        "boylam": yer["boylam"],
        "bulunan_adres": yer["ad"],
        "kaynak": "yer_katalogu",
        "atif": "© OpenStreetMap contributors",
        "alan_geojson": yer.get("alan_geojson"),
        "yer_id": yer["yer_id"],
        "yer_turu": yer["tur"],
    }