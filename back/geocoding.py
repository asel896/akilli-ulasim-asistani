"""Kullanıcı aramasıyla tetiklenen, önbellekli Malatya yer araması."""
from __future__ import annotations

from copy import deepcopy
from functools import lru_cache
import math
import os
import re
from threading import Lock
import time

import requests

from arama_normalizasyonu import sayi_yazimini_birlestir
from durak_eslestirme import benzerlik_maliyeti


NOMINATIM_URL = os.environ.get(
    "NOMINATIM_URL",
    "https://nominatim.openstreetmap.org/search",
)

USER_AGENT = "AkilliUlasimAsistani/1.2 (student project)"

_request_lock = Lock()
_last_request_at = 0.0


class GeocodingError(Exception):
    pass


def _temizle(metin):
    return sayi_yazimini_birlestir(str(metin or ""))


def adresi_malatya_ile_tamamla(adres):
    adres = " ".join(adres.strip().split())

    if "malatya" not in _temizle(adres).split():
        adres += ", Malatya, Türkiye"

    return adres


_ESDEGERLER = {
    "belediye": "belediyesi",
    "yurt": "yurdu",
    "yurd": "yurdu",
    "yrd": "yurdu",
    "hastane": "hastanesi",
    "universite": "universitesi",
    "univ": "universitesi",
    "uni": "universitesi",
    "park": "parki",
    "bahce": "bahcesi",
    "cad": "cadde",
    "cd": "cadde",
    "caddesi": "cadde",
    "sok": "sokak",
    "sk": "sokak",
    "sokagi": "sokak",
}

_ACIKLAMALAR = {
    "yeni", "hizmet", "binasi", "bina", "ve",
    "millet", "bahcesi", "kent", "parki",
    "turbesi", "kulliyesi",
}

_KURUM_TURLERI = {
    "belediyesi", "hastanesi", "universitesi",
    "fakultesi", "yurdu", "otel", "avm",
    "parki", "bahcesi", "turbesi", "kulliyesi",
}


def _ad_metni(metin):
    return " ".join(
        _ESDEGERLER.get(k, k)
        for k in _temizle(metin).split()
    )


def _cekirdek(metin):
    kelimeler = _ad_metni(metin).split()
    kalan = [
        k for k in kelimeler
        if k not in _ACIKLAMALAR
    ]

    if (
        len(kalan) >= 2
        and set(kalan) & _KURUM_TURLERI
        and set(kalan) - _KURUM_TURLERI
    ):
        return " ".join(kalan)

    return " ".join(kelimeler)


def _sorgular(adres):
    ilk = adresi_malatya_ile_tamamla(adres)
    parcalar = [
        p.strip()
        for p in adres.split(",")
        if p.strip()
    ]

    ilk_ad = parcalar[0]
    baglam = parcalar[1:]
    sayili = _temizle(adres)

    sorgular = [{"q": ilk}]

    if re.search(r"\d", sayili):
        sorgular.append({
            "q": adresi_malatya_ile_tamamla(sayili),
        })

    alan = (
        "street"
        if re.search(
            r"\b(cadde|caddesi|cad|cd|sokak|sokagi|sok|sk)\b",
            _temizle(ilk_ad),
        )
        else "amenity"
    )

    sorgular.append({
        alan: ilk_ad,
        "state": "Malatya",
        "country": "Türkiye",
    })

    kok = _cekirdek(ilk_ad)

    if kok != _ad_metni(ilk_ad):
        sorgular.append({
            "q": adresi_malatya_ile_tamamla(
                ", ".join([kok] + baglam)
            ),
        })

        sorgular.append({
            "amenity": kok,
            "state": "Malatya",
            "country": "Türkiye",
        })

    sorgular.append({
        "q": ilk,
        "layer": "poi,address",
    })

    gorulen = set()

    for sorgu in sorgular:
        anahtar = tuple(sorted(sorgu.items()))

        if anahtar not in gorulen:
            gorulen.add(anahtar)
            yield sorgu


def _http_ara(parametreler):
    global _last_request_at

    with _request_lock:
        bekle = 1.1 - (
            time.monotonic() - _last_request_at
        )

        if bekle > 0:
            time.sleep(bekle)

        try:
            cevap = requests.get(
                NOMINATIM_URL,
                params={
                    **parametreler,
                    "format": "jsonv2",
                    "limit": 8,
                    "countrycodes": "tr",
                    "addressdetails": 1,
                    "namedetails": 1,
                    "polygon_geojson": 1,
                    "accept-language": "tr",
                },
                headers={"User-Agent": USER_AGENT},
                timeout=(3, 5),
            )

            cevap.raise_for_status()
            veri = cevap.json()

            if not isinstance(veri, list):
                raise ValueError("Liste bekleniyordu.")

            return veri

        except (
            requests.RequestException,
            ValueError,
        ) as hata:
            raise GeocodingError(
                "Harita arama servisine ulaşılamadı "
                "veya geçersiz yanıt alındı."
            ) from hata

        finally:
            _last_request_at = time.monotonic()


def _uygun_sonuc(sonuc):
    if not isinstance(sonuc, dict):
        return None

    adres = sonuc.get("address")

    if not isinstance(adres, dict):
        return None

    if str(adres.get("country_code", "")).lower() != "tr":
        return None

    if not any(
        _temizle(adres.get(k, ""))
        in {"malatya", "malatya ili"}
        for k in ("state", "province")
    ):
        return None

    kategori = (
        sonuc.get("category")
        or sonuc.get("class")
    )

    if (
        kategori == "boundary"
        or sonuc.get("addresstype") in {
            "country", "state", "region", "county",
            "city", "town", "village", "municipality",
            "suburb", "quarter", "neighbourhood",
        }
    ):
        return None

    if (
        kategori == "public_transport"
        or (
            kategori == "highway"
            and sonuc.get("type") == "bus_stop"
        )
        or (
            kategori == "railway"
            and sonuc.get("type") == "platform"
        )
    ):
        return None

    try:
        enlem = float(sonuc["lat"])
        boylam = float(sonuc["lon"])
        osm_id = int(sonuc["osm_id"])

    except (
        KeyError,
        TypeError,
        ValueError,
        OverflowError,
    ):
        return None

    if not (
        math.isfinite(enlem)
        and math.isfinite(boylam)
        and -90 <= enlem <= 90
        and -180 <= boylam <= 180
        and (enlem != 0 or boylam != 0)
        and osm_id > 0
        and sonuc.get("osm_type")
        in {"node", "way", "relation"}
    ):
        return None

    geojson = sonuc.get("geojson")

    if (
        not isinstance(geojson, dict)
        or geojson.get("type")
        not in {"Polygon", "MultiPolygon"}
    ):
        geojson = None

    return {
        "enlem": enlem,
        "boylam": boylam,
        "ad": str(
            sonuc.get("name")
            or str(
                sonuc.get("display_name", "")
            ).split(",")[0]
        ),
        "bulunan_adres": str(
            sonuc.get("display_name", "")
        ),
        "kaynak": "OpenStreetMap Nominatim",
        "atif": "© OpenStreetMap contributors",
        "alan_geojson": geojson,
        "osm_turu": sonuc["osm_type"],
        "osm_kimligi": osm_id,
    }


def _aday_adlari(aday):
    adlar = [
        aday.get("name"),
        str(
            aday.get("display_name", "")
        ).split(",")[0],
    ]

    detay = aday.get("namedetails")

    if isinstance(detay, dict):
        adlar.extend(
            deger
            for anahtar, deger in detay.items()
            if (
                anahtar in {
                    "name", "official_name",
                    "short_name", "alt_name",
                    "loc_name",
                }
                or anahtar.startswith("name:")
            )
        )

    return [
        ad.strip()
        for deger in adlar
        if isinstance(deger, str)
        for ad in deger.split(";")
        if ad.strip()
    ]


def _sirali_altkume(aranan, aday):
    kelimeler = iter(aday)

    return all(
        any(x == y for y in kelimeler)
        for x in aranan
    )


def _ad_uyumu(adres, aday):
    aranan = _ad_metni(adres.split(",")[0])

    if not aranan:
        return None

    kategori = (
        aday.get("category")
        or aday.get("class")
    )

    if (
        set(aranan.split()) & _KURUM_TURLERI
        and kategori == "highway"
    ):
        return None

    sayilar = re.findall(r"\d+", aranan)

    for ad in _aday_adlari(aday):
        temiz = _ad_metni(ad)

        if re.findall(r"\d+", temiz) != sayilar:
            continue

        if (
            aranan == temiz
            or aranan.replace(" ", "")
            == temiz.replace(" ", "")
        ):
            return "tam"

        if _sirali_altkume(
            aranan.split(),
            temiz.split(),
        ):
            return "eksik_ad"

        kok = _cekirdek(aranan)

        if (
            kok != aranan
            and _sirali_altkume(
                kok.split(),
                temiz.split(),
            )
            and not (
                "yeni" in aranan.split()
                and "eski" in temiz.split()
            )
        ):
            return "aciklama_farki"

        if benzerlik_maliyeti(
            aranan,
            temiz,
        ) is not None:
            return "benzer"

    return None


def _ad_eslesiyor(adres, aday):
    return _ad_uyumu(adres, aday) is not None


def _baglam_eslesiyor(adres, aday):
    bilesenler = [
        p.strip()
        for p in adres.split(",")[1:]
        if p.strip()
    ]

    tam_adres = (
        " "
        + _ad_metni(
            aday.get("display_name", "")
        )
        + " "
    )

    for bilesen in bilesenler:
        q = _ad_metni(bilesen)

        if q in {
            "turkiye",
            "turkey",
            "malatya",
        }:
            continue

        if " " + q + " " not in tam_adres:
            return False

    return True


@lru_cache(maxsize=256)
def _adaylar_cached(adres, zaman_dilimi):
    baslama = time.monotonic()

    for sorgu in _sorgular(adres):
        if time.monotonic() - baslama >= 12:
            raise GeocodingError(
                "Harita araması zamanında "
                "tamamlanamadı. Yeniden dene."
            )

        bulunan = {}

        for aday in _http_ara(sorgu):
            uygun = _uygun_sonuc(aday)

            if (
                uygun is None
                or not _baglam_eslesiyor(
                    adres,
                    aday,
                )
            ):
                continue

            uyum = _ad_uyumu(adres, aday)

            if uyum is None:
                continue

            anahtar = (
                uygun["osm_turu"],
                uygun["osm_kimligi"],
            )

            bulunan[anahtar] = {
                **uygun,
                "eslesme_turu": uyum,
                "arama_sorgusu": dict(sorgu),
            }

        if bulunan:
            return tuple(bulunan.values())

    return ()


def adres_adaylarini_bul(adres):
    if (
        not isinstance(adres, str)
        or not adres.strip()
    ):
        raise ValueError("Adres boş olamaz.")

    adres = " ".join(adres.strip().split())

    return deepcopy(
        list(
            _adaylar_cached(
                adres,
                int(time.monotonic() // 300),
            )
        )
    )


def _geocode_cached(adres):
    adaylar = adres_adaylarini_bul(adres)

    if (
        len(adaylar) == 1
        and adaylar[0]["eslesme_turu"]
        in {"tam", "eksik_ad"}
    ):
        return adaylar[0]

    return None


_geocode_cached.cache_clear = (
    _adaylar_cached.cache_clear
)


def adresi_koordinata_cevir(adres):
    if (
        not isinstance(adres, str)
        or not adres.strip()
    ):
        raise ValueError("Adres boş olamaz.")

    from yer_aramasi import resmi_yer_ara

    resmi = resmi_yer_ara(adres)

    if resmi is not None:
        return resmi

    return _geocode_cached(adres)