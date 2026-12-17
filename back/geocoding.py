"""Kullanıcı aramasıyla tetiklenen, önbellekli Malatya yer araması."""
from __future__ import annotations

from copy import deepcopy
from functools import lru_cache
import math
import os
import re
from threading import Lock
import time

from arama_normalizasyonu import sayi_yazimini_birlestir
from durak_eslestirme import benzerlik_maliyeti


NOMINATIM_URL = os.environ.get(
    "NOMINATIM_URL",
    "https://nominatim.openstreetmap.org/search",
)

USER_AGENT = "AkilliUlasimAsistani/1.3 (student project)"

_request_lock = Lock()
_last_request_at = 0.0

# Yaklaşık Malatya ili sınır kutusu (enlem, boylam)
_MALATYA_LAT_MIN = 37.75
_MALATYA_LAT_MAX = 39.35
_MALATYA_LON_MIN = 36.95
_MALATYA_LON_MAX = 39.55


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
    "hospital": "hastanesi",
    "fak": "fakultesi",
    "fakulte": "fakultesi",
    "cami": "camii",
    "camisi": "camii",
    "valiligi": "valilik",
    "adliyesi": "adliye",
    "gar": "gari",
    "otogar": "otogari",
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
    "skk": "sokak",
    "sokagi": "sokak",
    "mah": "mahallesi",
    "mahalle": "mahallesi",
    "mh": "mahallesi",
}

_ACIKLAMALAR = {
    "yeni", "hizmet", "binasi", "bina", "ve",
    "millet", "bahcesi", "kent", "parki",
    "turbesi", "kulliyesi", "ozel",
    "market", "avm", "merkez", "merkezi",
}

_KURUM_TURLERI = {
    "belediyesi", "hastanesi", "universitesi",
    "fakultesi", "yurdu", "otel", "avm",
    "parki", "bahcesi", "turbesi", "kulliyesi",
    "fuar", "otogari", "gari", "adliye", "valilik",
}


def _ad_metni(metin):
    metin = _temizle(metin).replace("alisveris merkezi", "avm")
    metin = re.sub(r"\badalet\s+sarayi\b", "adliye", metin)
    metin = " ".join(
        _ESDEGERLER.get(k, k)
        for k in metin.split()
    )

    if "gari" in metin.split():
        metin = " ".join(
            k for k in metin.split()
            if k != "tren"
        )

    return metin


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


def _sorgular(adres, bilgi=None):
    ilk = adresi_malatya_ile_tamamla(adres)
    parcalar = [
        p.strip()
        for p in adres.split(",")
        if p.strip()
    ]
    ilk_ad, baglam = parcalar[0], parcalar[1:]

    sorgular = [{"q": ilk}]
    norm = _ad_metni(ilk_ad)

    if norm != _temizle(ilk_ad):
        sorgular.append({
            "q": adresi_malatya_ile_tamamla(
                ", ".join([norm] + baglam)
            ),
        })

    for ad in (bilgi or {}).get("adlar", []):
        sorgular.append({
            "q": adresi_malatya_ile_tamamla(
                ", ".join([ad] + baglam)
            ),
        })

    alan = "street" if re.search(
        r"\b(cadde|caddesi|cad|cd|sokak|sokagi|sok|sk)\b",
        _temizle(ilk_ad),
    ) else "amenity"

    sorgular.append({
        alan: ilk_ad,
        "state": "Malatya",
        "country": "Türkiye",
    })

    kok = _cekirdek(ilk_ad)

    if kok and kok != _ad_metni(ilk_ad):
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

    sade_kelimeler = [
        k for k in norm.split()
        if k not in {
            "market", "marketi", "minimarket", "bakkal",
            "avm", "merkez", "merkezi", "sube", "subesi",
            "kafe", "cafe", "firin", "firini", "bufe", "bufesi",
            "malatya",
        }
    ]
    if sade_kelimeler and " ".join(sade_kelimeler) != norm:
        sade_ad = " ".join(sade_kelimeler)
        sorgular.append({
            "q": adresi_malatya_ile_tamamla(
                ", ".join([sade_ad] + baglam)
            ),
        })

    sorgular.append({
        "q": ilk,
        "layer": "poi,address",
    })

    gorulen = set()

    for sorgu in sorgular:
        anahtar = tuple(sorted(
            (k, _temizle(v))
            for k, v in sorgu.items()
        ))

        if anahtar not in gorulen:
            gorulen.add(anahtar)
            yield sorgu


def _http_ara(parametreler, son_zaman=None):
    from nominatim_istemcisi import ara, NominatimHatasi

    try:
        return ara(
            NOMINATIM_URL,
            {
                **parametreler,
                "format": "jsonv2",
                "limit": 8,
                "countrycodes": "tr",
                "addressdetails": 1,
                "namedetails": 1,
                "polygon_geojson": 1,
                "accept-language": "tr",
            },
            (
                "AkilliUlasimAsistani/1.3 "
                "(https://github.com/asel896/akilli-ulasim-asistani)"
            ),
            son_zaman,
        )

    except NominatimHatasi as sebep:
        hata = GeocodingError(str(sebep))
        hata.tur = sebep.tur
        hata.http_durumu = sebep.http_durumu
        hata.yeniden_deneme_saniye = sebep.yeniden_deneme_saniye
        raise hata from sebep


def _malatya_icinde_mi(adres_detayi, enlem, boylam, display_name=""):
    if isinstance(adres_detayi, dict):
        ulke = str(adres_detayi.get("country_code", "")).lower()
        if ulke and ulke != "tr":
            return False

        if any(
            _temizle(adres_detayi.get(k, ""))
            in {"malatya", "malatya ili"}
            for k in ("state", "province", "county", "city")
        ):
            return True

    if "malatya" in _temizle(display_name).split():
        return True

    return (
        _MALATYA_LAT_MIN <= enlem <= _MALATYA_LAT_MAX
        and _MALATYA_LON_MIN <= boylam <= _MALATYA_LON_MAX
    )


def _uygun_sonuc(sonuc):
    if not isinstance(sonuc, dict):
        return None

    adres = sonuc.get("address")
    if adres is not None and not isinstance(adres, dict):
        return None

    kategori = (
        sonuc.get("category")
        or sonuc.get("class")
    )
    adres_turu = sonuc.get("addresstype")
    ad_parcasi = (
        f"{sonuc.get('name') or ''} "
        f"{str(sonuc.get('display_name', '')).split(',')[0]}"
    )
    mahalle_adi = bool(
        set(_temizle(ad_parcasi).split()) & {"mahalle", "mahallesi"}
    )
    ust_idari_blok = {
        "country", "state", "province", "region",
        "county", "city", "city_district", "town", "municipality",
    }
    mahalle_mi = (
        adres_turu in {"suburb", "quarter", "neighbourhood"}
        or (mahalle_adi and adres_turu not in ust_idari_blok)
    )

    if not mahalle_mi and (
        kategori == "boundary"
        or adres_turu in (ust_idari_blok | {"village"})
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

    display_name = str(sonuc.get("display_name", ""))
    if not _malatya_icinde_mi(adres, enlem, boylam, display_name):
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
            or display_name.split(",")[0]
        ),
        "bulunan_adres": display_name,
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


def _tur_uygun(adres, aday):
    aranan = set(
        _ad_metni(adres.split(',')[0]).split()
    )

    asil_ad = str(
        aday.get('name')
        or str(aday.get('display_name', '')).split(',')[0]
    )
    bulunan = set(_ad_metni(asil_ad).split())

    if (
        ('kiz' in aranan and 'erkek' in bulunan)
        or ('erkek' in aranan and 'kiz' in bulunan)
    ):
        return False

    aranan_sayilar = re.findall(
        r'\d+',
        _ad_metni(adres.split(',')[0]),
    )
    bulunan_sayilar = re.findall(
        r'\d+',
        _ad_metni(asil_ad),
    )

    if (
        aranan_sayilar
        and bulunan_sayilar
        and aranan_sayilar != bulunan_sayilar
    ):
        return False

    tur = aday.get('type')
    kategori = aday.get('category') or aday.get('class')

    if {'tip', 'merkezi'} <= aranan:
        aranan.add('hastanesi')

    kurum = bool(aranan & _KURUM_TURLERI)

    if kurum and kategori in {
        'highway', 'public_transport'
    }:
        return False

    alt_yapilar = {
        'camii', 'eczane', 'otoparki', 'otopark',
        'kantin', 'kafeterya', 'yemekhane', 'restoran',
        'lojmani', 'lojmanlari', 'girisi',
        'hastanesi', 'fakultesi', 'yurdu', 'okulu', 'oteli',
    }

    if kurum and (bulunan - aranan) & alt_yapilar:
        return False

    etiketler = {
        'hospital': {'hastanesi'},
        'place_of_worship': {
            'camii', 'kilisesi', 'cami', 'kilise',
        },
        'pharmacy': {'eczane', 'eczanesi'},
        'parking': {'otopark', 'otoparki'},
        'restaurant': {'restoran', 'lokantasi'},
        'cafe': {'kafe', 'kafeterya'},
        'dormitory': {'yurdu'},
        'bus_station': {
            'otogar', 'otogari', 'terminal', 'terminali',
        },
        'train_station': {
            'gar', 'gari', 'istasyon', 'istasyonu',
        },
    }

    if (
        kurum
        and tur in etiketler
        and not aranan & etiketler[tur]
    ):
        return False

    if 'fakultesi' in aranan and (
        'salonu' in bulunan
        or 'rektorlugu' in bulunan
    ):
        return False

    if (
        'universitesi' in aranan
        and 'fakultesi' not in aranan
        and 'fakultesi' in bulunan
    ):
        return False

    return True


@lru_cache(maxsize=128)
def _ust_yer_alani(ad, zaman_dilimi):
    from shapely.geometry import shape
    from shapely.errors import GEOSException

    adaylar = _adaylar_cached(ad, zaman_dilimi)
    alanlar = []

    for aday in adaylar:
        geo = aday.get('alan_geojson')

        if (
            not isinstance(geo, dict)
            or geo.get('type')
            not in {'Polygon', 'MultiPolygon'}
        ):
            continue

        try:
            alan = shape(geo)
            if not alan.is_empty and alan.is_valid:
                alanlar.append(alan)
        except (
            TypeError, ValueError, KeyError, GEOSException,
        ):
            continue

    return alanlar


def _katalog_uyumu(adres, aday, bilgi):
    if not bilgi:
        return None

    aranan = _ad_metni(adres.split(',')[0])
    kimlik_ad = _ad_metni(
        bilgi.get('asil_ad', adres)
    )
    ust_yer = bilgi.get('ust_yer')

    blok = False
    eslesti = False
    eslesen_alias = ''

    for ad in _aday_adlari(aday):
        temiz = _ad_metni(ad)

        for alternatif in bilgi.get('adlar', []):
            alias = _ad_metni(alternatif)

            if not alias:
                continue

            if (
                re.findall(r'\d+', aranan)
                and re.findall(r'\d+', aranan)
                != re.findall(r'\d+', temiz)
            ):
                continue

            fazlalik = (
                set(temiz.split()) - set(alias.split())
            )

            tam = temiz == alias or (
                _sirali_altkume(
                    alias.split(), temiz.split()
                )
                and fazlalik <= (
                    {'malatya', 'ozel'}
                    | set(kimlik_ad.split())
                )
            )

            ek = (
                temiz[len(alias):].strip()
                if temiz.startswith(alias + ' ')
                else ''
            )

            blok_eki = bool(ek) and all(
                k in {
                    'blok', 'binasi', 'bina',
                    'a', 'b', 'c', 'd', 'e',
                }
                or k.isdigit()
                for k in ek.split()
            )

            if tam or blok_eki:
                eslesti = True
                blok = blok_eki
                eslesen_alias = alias
                break

        if eslesti:
            break

    if not eslesti:
        return None

    alan_dogrulandi = False

    if ust_yer:
        from shapely.geometry import Point

        try:
            nokta = Point(
                float(aday['lon']),
                float(aday['lat']),
            )
        except (KeyError, TypeError, ValueError):
            return None

        alanlar = _ust_yer_alani(
            ust_yer,
            int(time.monotonic() // 300),
        )

        if not any(
            alan.covers(nokta)
            for alan in alanlar
        ):
            return None

        alan_dogrulandi = True

    kampus = bool(
        set(kimlik_ad.split())
        & {'yerleskesi', 'kampusu'}
    )
    adres_detayi = aday.get('address') or {}

    if kampus:
        kelimeler = kimlik_ad.split()
        bas = (
            kelimeler.index('universitesi') + 1
            if 'universitesi' in kelimeler
            else 0
        )
        son = next(
            (
                i
                for i in range(bas, len(kelimeler))
                if kelimeler[i]
                in {'yerleskesi', 'kampusu'}
            ),
            bas,
        )

        ilceler = {
            ' '.join(kelimeler[bas:son])
        } - {''}

        idari_adlar = {
            _ad_metni(str(adres_detayi.get(k, '')))
            for k in (
                'town', 'county',
                'city_district', 'city',
            )
        }

        if (
            not ilceler
            or not ilceler <= idari_adlar
        ):
            return None

        geo = aday.get('geojson')

        if (
            not isinstance(geo, dict)
            or geo.get('type')
            not in {'Polygon', 'MultiPolygon'}
        ):
            return None

    genel = {
        'adliye', 'adalet', 'sarayi', 'valilik',
        'otogari', 'gari', 'tren', 'fuar', 'alani',
        'hastanesi', 'dis', 'sagligi', 'agiz',
    }

    zayif_alias = (
        set(eslesen_alias.split()) <= genel
    )

    if zayif_alias and not alan_dogrulandi:
        merkez = {
            _ad_metni(str(adres_detayi.get(k, '')))
            for k in ('city', 'town', 'county')
        }

        if not merkez & {
            'malatya', 'battalgazi', 'yesilyurt',
        }:
            return None

    if blok or kampus or zayif_alias:
        return 'katalog_onerisi'

    return 'katalog_alternatifi'


def _ad_uyumu(adres, aday, bilgi=None):
    if not _tur_uygun(adres, aday):
        return None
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

    aranan_sade = [
        k for k in aranan.split()
        if k not in {"malatya", "ozel"}
    ]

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

        if (
            _sirali_altkume(
                aranan.split(),
                temiz.split(),
            )
            or (
                len(aranan_sade) >= 2
                and _sirali_altkume(
                    aranan_sade,
                    temiz.split(),
                )
            )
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

    katalog = _katalog_uyumu(adres, aday, bilgi)
    if katalog is not None:
        return katalog

    # Katalog bilgisi yokken ve kurum/cinsiyet/sayı uyuşmazlığı geçilmişse
    # anlamlı ortak kelime varsa harita adayı olarak kabul et.
    if not bilgi:
        aday_kelimeler = set(_ad_metni(" ".join(_aday_adlari(aday))).split())
        ozgun_aranan = {
            k for k in aranan_sade
            if k not in _KURUM_TURLERI and len(k) >= 3
        }
        if ozgun_aranan and (ozgun_aranan & aday_kelimeler):
            return "harita_adayi"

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
    from yer_aramasi import harita_arama_bilgisi

    bilgi = harita_arama_bilgisi(adres)
    son_zaman = time.monotonic() + 20
    son_hata = None

    for sorgu in _sorgular(adres, bilgi):
        try:
            adaylar = _http_ara(sorgu, son_zaman)

        except GeocodingError as hata:
            tur = getattr(hata, "tur", None)
            http = getattr(hata, "http_durumu", None)
            bekle = (
                getattr(hata, "yeniden_deneme_saniye", None)
                or 0
            )

            if (
                tur not in {
                    "zaman_asimi",
                    "baglanti_hatasi",
                    "http_hatasi",
                }
                or (
                    tur == "http_hatasi"
                    and http not in {408, 500, 502, 503, 504}
                )
                or bekle > 0
            ):
                raise

            son_hata = hata
            continue

        bulunan = {}

        for aday in adaylar:
            uygun = _uygun_sonuc(aday)

            if (
                uygun is None
                or not _baglam_eslesiyor(adres, aday)
            ):
                continue

            uyum = _ad_uyumu(adres, aday, bilgi)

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

    if son_hata is not None:
        raise son_hata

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
        in {"tam", "eksik_ad", "katalog_alternatifi"}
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