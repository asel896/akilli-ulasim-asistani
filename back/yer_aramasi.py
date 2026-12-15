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
    bosluksuz_anahtarlar,
    ham_eslestirme_metni,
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
    "yurd": "yurdu",
    "yrd": "yurdu",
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
        self.ozgun_adlar = defaultdict(set)
        self.bosluksuz_adlar = defaultdict(set)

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
                self.ozgun_adlar[yer_id].add(str(eslesen))
                ham_ad = re.sub(
                    r"['\u2019\u02bc`\u00b4]\w*",
                    "",
                    str(eslesen or ""),
                )
                for anahtar in bosluksuz_anahtarlar(ham_ad):
                    self.bosluksuz_adlar[anahtar].add((
                        norm,
                        tuple(re.findall(
                            r"\d+",
                            ham_eslestirme_metni(ham_ad),
                        )),
                    ))

    def _asamalar(self, q, ozgun_sorgu=None):
        kelimeler = set(q.split())
        bosluksuz = q.replace(" ", "")
        sayilar = re.findall(r"\d+", q)

        ham_sorgu = re.sub(
            r"['\u2019\u02bc`\u00b4]\w*",
            "",
            str(ozgun_sorgu if ozgun_sorgu is not None else q),
        )
        ham_sayilar = tuple(re.findall(
            r"\d+",
            ham_eslestirme_metni(ham_sorgu),
        ))

        ham_eslesenler = set()

        for anahtar in bosluksuz_anahtarlar(ham_sorgu):
            for ad, ad_sayilari in self.bosluksuz_adlar.get(anahtar, ()):
                if (
                    ad_sayilari == ham_sayilar
                    or re.findall(r"\d+", ad) == sayilar
                ):
                    ham_eslesenler.add(ad)

        aday_adlar = [
            ad for ad in self.adlar
            if re.findall(r"\d+", ad) == sayilar
            or ad in ham_eslesenler
        ]

        yield "tam", [
            ad for ad in aday_adlar
            if ad == q
        ]

        yield "bosluksuz", [
            ad for ad in aday_adlar
            if ad.replace(" ", "") == bosluksuz
            or ad in ham_eslesenler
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

        for asama, adlar in self._asamalar(q, sorgu):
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


# Resmî yurt kayıtları yerel katalogdan ayrıdır.
# Bu bölüm veritabanına kayıt eklemez veya mevcut kayıtları değiştirmez.
_RESMI_YURT_LISTESI_URL = (
    "https://kygm.gsb.gov.tr/Ajax/gettesis.aspx?il=malatya"
)

_RESMI_YURT_KOK = "https://kygm.gsb.gov.tr"

_resmi_kilit = Lock()
_resmi_onbellek = {}


def _resmi_html(url):
    """Resmî sayfaları altı saat boyunca bellekte önbelleğe alır."""
    from urllib.request import Request, urlopen

    with _resmi_kilit:
        kayit = _resmi_onbellek.get(url)

        if (
            kayit
            and time.monotonic() - kayit[0] < 21600
        ):
            return kayit[1]

        istek = Request(
            url,
            headers={
                "User-Agent": (
                    "AkilliUlasimAsistani/1.2 "
                    "(student project)"
                ),
            },
        )

        with urlopen(istek, timeout=6) as cevap:
            html = cevap.read().decode("utf-8-sig")

        if not html.strip():
            raise ValueError(
                "Resmî yurt kaynağı boş yanıt verdi."
            )

        # Başarısız istekler önbelleğe alınmaz.
        _resmi_onbellek[url] = (
            time.monotonic(),
            html,
        )

        return html


def _yurt_kimligi(ad):
    """Yurt adını, özgün adını ve numaralarını koruyarak karşılaştırır."""
    kelimeler = yer_metni(
        str(ad).split(",")[0]
    ).split()

    if "yurdu" not in kelimeler:
        return None

    kimlik = tuple(
        k
        for k in kelimeler
        if k not in {
            "yurdu",
            "ogrenci",
            "kiz",
            "erkek",
            "kyk",
        }
    )

    if not kimlik:
        return None

    return kimlik


def _resmi_yurt_listesini_ayir(html):
    from bs4 import BeautifulSoup

    soup = BeautifulSoup(
        html,
        "html.parser",
    )

    bulunan = {}

    for kart in soup.select("div.col-md-6.border"):
        baglanti = kart.find(
            "a",
            href=re.compile(r"tesispopac\("),
        )

        ad_alani = kart.select_one("span.style1")

        if (
            baglanti is None
            or ad_alani is None
        ):
            continue

        kimlik = re.search(
            r"tesispopac\(['\"](\d+),malatya['\"]\)",
            baglanti.get("href", ""),
            re.I,
        )

        if kimlik is None:
            continue

        metin = kart.get_text(
            " ",
            strip=True,
        )

        tip = re.search(
            r"Tipi\s*:\s*(.*?)\s*Telefon\s*:",
            metin,
            re.I,
        )

        adres = re.search(
            r"Adres\s*:\s*(.+)",
            metin,
            re.I,
        )

        if tip is None or adres is None:
            continue

        bulunan[kimlik[1]] = {
            "kimlik": kimlik[1],
            "ad": ad_alani.get_text(
                " ",
                strip=True,
            ),
            "tip": yer_metni(tip[1]),
            "adres": adres[1].strip(),
        }

    if not bulunan:
        raise ValueError(
            "Resmî yurt listesinin yapısı okunamadı."
        )

    return list(bulunan.values())


def _resmi_yurt_noktasini_ayir(
    html,
    kayit,
    url,
):
    from bs4 import BeautifulSoup
    from math import isfinite
    from urllib.parse import (
        parse_qs,
        urlparse,
    )

    soup = BeautifulSoup(
        html,
        "html.parser",
    )

    # Blokların ayrı koordinatları yerine tesisin ana kaydını okur.
    detay = soup.find(
        "table",
        id="frmViewDetay",
    )

    if detay is None:
        return None

    baslik = detay.find("h5")

    if baslik is None:
        return None

    detay_adi = yer_metni(
        baslik.get_text(
            " ",
            strip=True,
        )
    )

    if detay_adi != yer_metni(kayit["ad"]):
        return None

    for baglanti in detay.find_all(
        "a",
        href=True,
    ):
        adres = urlparse(baglanti["href"])

        if (
            adres.scheme != "https"
            or adres.hostname not in {
                "www.google.com",
                "google.com",
            }
        ):
            continue

        if (
            adres.path.rstrip("/")
            != "/maps/search"
        ):
            continue

        sorgu = parse_qs(
            adres.query
        ).get(
            "query",
            [""],
        )[0]

        parcalar = sorgu.split(",")

        if len(parcalar) != 2:
            continue

        try:
            lat, lon = map(
                float,
                parcalar,
            )
        except (
            TypeError,
            ValueError,
            OverflowError,
        ):
            continue

        if not (
            isfinite(lat)
            and isfinite(lon)
            and 35 <= lat <= 43
            and 25 <= lon <= 45
        ):
            continue

        return {
            "ad": kayit["ad"],
            "enlem": lat,
            "boylam": lon,
            "bulunan_adres": kayit["adres"],
            "kaynak": "GSB KYGM",
            "kaynak_url": url,
            "kaynak_kimligi": kayit["kimlik"],
            "atif": (
                "Gençlik ve Spor Bakanlığı, "
                "Kredi ve Yurtlar Genel Müdürlüğü"
            ),
            "alan_geojson": None,
            "yer_turu": "yurt",
            "eslesme_turu": "resmi_yurt_kaydi",
        }

    return None


def resmi_yer_ara(sorgu):
    """Malatya yurtlarının kendi resmî ad, tür ve harita kaydını okur."""
    kimlik = _yurt_kimligi(sorgu)

    if kimlik is None:
        return None

    kelimeler = set(
        yer_metni(
            str(sorgu).split(",")[0]
        ).split()
    )

    cinsiyet = kelimeler & {
        "kiz",
        "erkek",
    }

    if len(cinsiyet) > 1:
        return None

    try:
        liste = _resmi_yurt_listesini_ayir(
            _resmi_html(
                _RESMI_YURT_LISTESI_URL
            )
        )

        adaylar = []

        for kayit in liste:
            if (
                _yurt_kimligi(kayit["ad"])
                != kimlik
            ):
                continue

            # "Kız/erkek" bilgisi ad karşılaştırmasından çıkarılsa da
            # resmî kayıttaki türle ayrıca doğrulanır.
            if (
                cinsiyet
                and not cinsiyet <= set(
                    kayit["tip"].split()
                )
            ):
                continue

            tam_adres = (
                " "
                + yer_metni(kayit["adres"])
                + " "
            )

            baglam = [
                p.strip()
                for p in str(sorgu).split(",")[1:]
                if p.strip()
            ]

            if any(
                yer_metni(p) not in {
                    "turkiye",
                    "turkey",
                }
                and (
                    " " + yer_metni(p) + " "
                    not in tam_adres
                )
                for p in baglam
            ):
                continue

            adaylar.append(kayit)

        # Birden fazla kayıtta rastgele koordinat seçilmez.
        if len(adaylar) != 1:
            return None

        kayit = adaylar[0]

        url = (
            _RESMI_YURT_KOK
            + "/ajax/tesispopup.aspx?id="
            + kayit["kimlik"]
            + "&il=malatya"
        )

        return _resmi_yurt_noktasini_ayir(
            _resmi_html(url),
            kayit,
            url,
        )

    except Exception:
        # Resmî kaynaktaki arıza mevcut Nominatim aramasını engellemez.
        _log.exception(
            "Resmî yurt kaynağı okunamadı; "
            "harita araması kullanılacak."
        )

        return None


def harita_arama_bilgisi(adres):
    """Katalog adlarini verir; manuel koordinatlari kullanmaz."""
    ilk = str(adres or '').split(',')[0].strip()
    q = yer_metni(ilk)

    if not q:
        return {}

    try:
        indeks = indeksi_yukle()
        kimlikler = indeks.adlar.get(q, set())

        if not kimlikler:
            return {}

        kanonikler = {
            yer_metni(indeks.yerler[i]['ad'])
            for i in kimlikler
        }

        if len(kanonikler) != 1:
            return {}

        kanonik = next(iter(kanonikler))
        asil_ad = indeks.yerler[
            next(iter(kimlikler))
        ]['ad']

        adlar = set()

        for i in kimlikler:
            adlar.update(
                indeks.ozgun_adlar.get(i, ())
            )

        if yer_metni(asil_ad).startswith('malatya '):
            adlar.add(asil_ad.split(' ', 1)[1])

        izinli = []

        for ad in adlar:
            norm = yer_metni(ad)
            eslesen_idler = indeks.adlar.get(
                norm, set()
            )

            if eslesen_idler and {
                yer_metni(indeks.yerler[i]['ad'])
                for i in eslesen_idler
            } != {kanonik}:
                continue

            if norm in {
                'kampusu', 'belediyesi', 'yurdu',
                'universitesi', 'istasyon', 'orduzu',
            }:
                continue

            if (
                'akademi' in kanonik.split()
                and 'akademi' not in norm.split()
            ):
                continue

            izinli.append(ad)

        if set(kanonik.split()) & {
            'yerleskesi', 'kampusu',
        }:
            parcalar = asil_ad.split()
            for i, kelime in enumerate(parcalar):
                if yer_metni(kelime) == 'universitesi':
                    izinli.append(
                        ' '.join(parcalar[:i + 1])
                    )
                    break

        izinli = list(dict.fromkeys(izinli))
        izinli.sort(
            key=lambda ad: (
                len(ad.split()), len(ad), ad,
            )
        )

        ust_yer = None

        if (
            'fakultesi' in kanonik.split()
            and 'universitesi' in kanonik.split()
        ):
            parcalar = asil_ad.split()
            for i, kelime in enumerate(parcalar):
                if yer_metni(kelime) == 'universitesi':
                    ust_yer = ' '.join(
                        parcalar[:i + 1]
                    )
                    break

        return {
            'asil_ad': asil_ad,
            'adlar': izinli[:6],
            'ust_yer': ust_yer,
        }

    except Exception:
        _log.exception(
            'Harita aramasi icin katalog adlari okunamadi.'
        )
        return {}
