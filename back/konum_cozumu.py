"""Yer, harita adayı ve durak seçimi."""

import re

from fastapi import HTTPException

from adres_coz import (
    durak_ara,
    metni_normalize_et,
)
from geocoding import (
    adres_adaylarini_bul,
    GeocodingError,
)
from yer_aramasi import yer_ara, resmi_yer_ara, yer_getir, harita_arama_bilgisi
from harita_katalogu import (
    harita_adaylarini_kaydet,
    harita_yerini_getir,
)

from difflib import SequenceMatcher, get_close_matches

_GENEL = {
    "belediye", "belediyesi",
    "yurt", "yurdu",
    "hastane", "hastanesi",
    "universite", "universitesi",
    "okul", "okulu", "avm",
    "malatya", "yesilyurt",
    "battalgazi", "merkez", "turkiye",
}

_GOREV_EKLERI = {
    "market", "marketi", "minimarket", "bakkal",
    "avm", "merkez", "merkezi", "sube", "subesi",
    "kafe", "cafe", "firin", "firini", "bufe", "bufesi",
    "eczane", "eczanesi", "banka", "bankasi", "pazar", "pazari",
    "mah", "mahalle", "mahallesi",
    "cad", "cadde", "caddesi",
    "sok", "sokak", "sokagi",
    "blv", "bulv", "bulvar", "bulvari",
}


def _bos(yer, tercih):
    return {
        "anlasilan_yer": yer,
        "eslesme_sayisi": 0,
        "birden_fazla_eslesme": False,
        "konum_turu": tercih,
        "cozum_turu": "bulunamadi",
        "adres_koordinati": None,
        "durak_eslesmeleri": [],
        "ayni_adli_duraklar": [],
        "geocoding_hatasi": None,
    }


def _durak_hatlarini_ekle(durak_listesi):
    if not durak_listesi:
        return durak_listesi
    kodlar = [str(d["durak_kodu"]) for d in durak_listesi if d.get("durak_kodu")]
    if not kodlar:
        return durak_listesi
    try:
        from db import baglanti_ac
        with baglanti_ac() as baglanti:
            satirlar = baglanti.execute(
                """
                SELECT DISTINCT hd.durak_kodu, h.hat_kodu
                FROM hat_duraklar hd
                JOIN hatlar h ON h.hat_kodu = hd.hat_kodu
                WHERE hd.durak_kodu = ANY(%s::varchar[])
                  AND h.hizmet_turu IS DISTINCT FROM 'gorevli'
                ORDER BY hd.durak_kodu, h.hat_kodu
                """,
                (kodlar,),
            ).fetchall()
        hat_haritasi = {}
        for d_kod, h_kod in satirlar:
            hat_haritasi.setdefault(str(d_kod), []).append(str(h_kod))
        for d in durak_listesi:
            d["hatlar"] = hat_haritasi.get(str(d["durak_kodu"]), [])
    except Exception:
        for d in durak_listesi:
            d.setdefault("hatlar", [])
    return durak_listesi


def _harita_adaylarini_genis_ara(yer):
    """Önce merkez ilçeler (Battalgazi/Yeşilyurt), bulunamazsa genel Malatya ile arar."""
    metin = str(yer or "").strip()
    if not metin:
        return []

    norm = metni_normalize_et(metin)
    kelime_seti = set(norm.split())

    # metinde ilce yoksa önce merkez ilcelerle dene
    if "battalgazi" not in kelime_seti and "yesilyurt" not in kelime_seti:
        for bolge in ("Battalgazi, Malatya", "Yeşilyurt, Malatya"):
            adaylar = adres_adaylarini_bul(f"{metin}, {bolge}")
            if adaylar:
                return adaylar

    # dogrudan ve Malatya ile dene
    adaylar = adres_adaylarini_bul(metin)
    if adaylar:
        return adaylar

    if "malatya" not in kelime_seti:
        adaylar = adres_adaylarini_bul(f"{metin}, Malatya")
        if adaylar:
            return adaylar

    return []


def _bitisik_varyantlar(yer):
    kelimeler = metni_normalize_et(yer or "").split()
    if len(kelimeler) < 2:
        return []
    varyantlar = []
    for i in range(len(kelimeler) - 1):
        birlesik = (
            kelimeler[:i]
            + [kelimeler[i] + kelimeler[i + 1]]
            + kelimeler[i + 2:]
        )
        aday = " ".join(birlesik)
        if aday not in varyantlar:
            varyantlar.append(aday)
    return varyantlar

def _duraklar(yer):
    satirlar = list(durak_ara(yer))
    alternatif = False

    if not satirlar:
        bilgi = harita_arama_bilgisi(yer)

        kampus = set(
            metni_normalize_et(
                bilgi.get("asil_ad", "")
            ).split()
        ) & {"yerleskesi", "kampusu"}

        if kampus:
            return []

        for ad in bilgi.get("adlar", []):
            satirlar.extend(durak_ara(ad))

        if satirlar and bilgi.get("ust_yer"):
            from geocoding import _ust_yer_alani
            from shapely.geometry import Point
            import time

            alanlar = _ust_yer_alani(
                bilgi["ust_yer"],
                int(time.monotonic() // 300),
            )

            satirlar = [
                r
                for r in satirlar
                if r[2] is not None
                and r[3] is not None
                and any(
                    alan.covers(Point(
                        float(r[3]), float(r[2])
                    ))
                    for alan in alanlar
                )
            ]

        alternatif = bool(satirlar)

    if not satirlar:
        for varyant in _bitisik_varyantlar(yer):
            satirlar = list(durak_ara(varyant))
            if satirlar:
                break

    bulunan = {}

    for kod, ad, enlem, boylam in satirlar:
        kayit = {
            "durak_kodu": str(kod),
            "durak_adi": ad,
            "enlem": (
                float(enlem)
                if enlem is not None
                else None
            ),
            "boylam": (
                float(boylam)
                if boylam is not None
                else None
            ),
        }

        if alternatif:
            kayit["eslesme_turu"] = (
                "katalog_durak_onerisi"
            )

        bulunan.setdefault(str(kod), kayit)

    return _durak_hatlarini_ekle(list(bulunan.values()))

_ADRES_KELIMELERI = [
   "bulvar", "bulvari", "cadde", "caddesi", "mahalle", "mahallesi",
    "sokak", "sokagi", "hastane", "hastanesi", "universite", "universitesi",
    "kutuphane", "kutuphanesi", "meydan", "meydani", "kavsak", "kavsagi",
    "otogar", "belediye", "belediyesi", "park", "parki", "cami", "camii",
    "toki", "merkez", "merkezi", "yurt", "yurdu", "okul", "okulu",
    "lise", "lisesi", "stadyum", "stadyumu", "istasyon", "istasyonu",
]

_KISALTMALAR = {
    "kutup": "kutuphanesi",
    "kutuph": "kutuphanesi",
    "univ": "universitesi",
    "uni": "universitesi",
    "hast": "hastanesi",
    "beled": "belediyesi",
    "mah": "mahallesi",
    "cad": "caddesi",
    "bulv": "bulvari",
    "blv": "bulvari",
    "sok": "sokagi",
    "sk": "sokagi",
    "yuzuncu": "100.",
    "ellinci": "50.",
    "onuncu": "10.",
}


def _yazim_duzelt(yer):
    kelimeler = metni_normalize_et(yer or "").split()
    if not kelimeler:
        return None
    degisti = False
    yeni = []
    for k in kelimeler:
        if k in _KISALTMALAR:
            yeni.append(_KISALTMALAR[k])
            degisti = True
            continue
        if len(k) >= 4 and k not in _ADRES_KELIMELERI:
            on_ek = [w for w in _ADRES_KELIMELERI if w.startswith(k)]
            if on_ek:
                yeni.append(on_ek[0])
                degisti = True
                continue
            eslesme = get_close_matches(k, _ADRES_KELIMELERI, n=1, cutoff=0.75)
            if eslesme:
                yeni.append(eslesme[0])
                degisti = True
                continue
        yeni.append(k)
    return " ".join(yeni) if degisti else None


def _benzer_duraklar(yer, limit=8):
    sorgu = metni_normalize_et(yer or "").strip()
    if len(sorgu) < 3:
        return []
    sorgu_kelimeleri = sorgu.split()
    try:
        from db import baglanti_ac
        with baglanti_ac() as baglanti:
            satirlar = baglanti.execute(
                "SELECT durak_kodu, durak_adi, enlem, boylam FROM duraklar"
            ).fetchall()
    except Exception:
        return []

    adaylar = []
    for kod, ad, enlem, boylam in satirlar:
        ad_norm = metni_normalize_et(ad or "").strip()
        if not ad_norm:
            continue

        ad_kelimeleri = ad_norm.split()
        kelime_skorlari = [
            max(
                (SequenceMatcher(None, sk, ak).ratio() for ak in ad_kelimeleri),
                default=0.0,
            )
            for sk in sorgu_kelimeleri
        ]

        # sorgudaki kelimelerden biri hiç eşleşmiyorsa ele
        if min(kelime_skorlari) < 0.55:
            continue

        tam_skor = SequenceMatcher(None, sorgu, ad_norm).ratio()
        kelime_ort = sum(kelime_skorlari) / len(kelime_skorlari)
        skor = max(tam_skor, kelime_ort)

        if skor >= 0.72:
            adaylar.append((skor, {
                "durak_kodu": str(kod),
                "durak_adi": ad,
                "enlem": float(enlem) if enlem is not None else None,
                "boylam": float(boylam) if boylam is not None else None,
                "eslesme_turu": "benzer_durak_onerisi",
            }))

    adaylar.sort(key=lambda x: x[0], reverse=True)
    secilen = [kayit for _, kayit in adaylar[:limit]]
    return _durak_hatlarini_ekle(secilen)

def _secim(yer, tercih, adaylar, duraklar):
    sonuc = _bos(yer, tercih)
    duraklar = _durak_hatlarini_ekle(duraklar)
    toplam = len(adaylar) + len(duraklar)

    sonuc.update({
        "cozum_turu": (
            "yer_secimi_gerekli"
            if adaylar
            else "konum_secimi_gerekli"
        ),
        "yer_adaylari": adaylar,
        "durak_onerileri": duraklar,
        "ayni_adli_duraklar": duraklar,
        "eslesme_sayisi": toplam,
        "birden_fazla_eslesme": toplam > 1,
    })

    return sonuc, (
        "Bulunan yer veya durak "
        "adaylarından gitmek istediğini seç."
    )


def _harita_sonucu(yer, nokta):
    sonuc = _bos(yer, "adres")

    sonuc.update({
        "anlasilan_yer": nokta["ad"],
        "eslesme_sayisi": 1,
        "cozum_turu": "geocoding",
        "adres_koordinati": nokta,
    })

    return sonuc, None


def _servis_hatasi(yer, tercih, hata):
    sonuc = _bos(yer, tercih)
    sonuc["cozum_turu"] = "servis_hatasi"
    sonuc["geocoding_hatasi"] = str(hata)

    return sonuc, (
        "Harita arama servisine ulaşılamadı. "
        "Daha sonra tekrar dene."
    )


def konumu_coz_genel(yer, tercih, yer_id, eski_cozum):
    temiz = metni_normalize_et(yer or "").strip()

    acik_durak = (
        tercih == "durak"
        or bool(
            re.search(
                r"\b(durak\w*|durag\w*)\b",
                temiz,
            )
        )
        or bool(
            re.fullmatch(
                r"\d{5}",
                str(yer or "").strip(),
            )
        )
        or bool(
            re.search(
                r"(?<!\w)\d{5}\s+kodlu\b",
                str(yer or ""),
                re.I,
            )
        )
    )

    if (
        not yer
        or temiz in _GENEL
        or (acik_durak and yer_id is None)
    ):
        return eski_cozum(yer, tercih, yer_id)

    try:
        if yer_id is not None:
            nokta = harita_yerini_getir(yer_id)

            if nokta is None:
                sonuc, hata = eski_cozum(yer, tercih, yer_id)

                if sonuc.get("cozum_turu") == "konum_dogrulanamadi":
                    kayit = yer_getir(yer_id)

                    if kayit is not None:
                        adaylar = _harita_adaylarini_genis_ara(kayit["ad"])

                        if adaylar:
                            return _secim(
                                yer,
                                tercih,
                                harita_adaylarini_kaydet(adaylar),
                                [],
                            )

                return sonuc, hata

            if not nokta["guncel"]:
                adaylar = _harita_adaylarini_genis_ara(nokta["ad"])

                ayni = [
                    aday
                    for aday in adaylar
                    if (
                        aday["osm_turu"],
                        aday["osm_kimligi"],
                    ) == (
                        nokta["osm_turu"],
                        nokta["osm_kimligi"],
                    )
                ]

                if len(ayni) != 1:
                    return _bos(yer, tercih), (
                        "Secilen harita kaydi yenilenemedi. "
                        "Secimi kaldirip yeniden ara."
                    )

                harita_adaylarini_kaydet(ayni)
                nokta = harita_yerini_getir(yer_id)

            return _harita_sonucu(yer, nokta)

        resmi = resmi_yer_ara(yer)

        if resmi is not None:
            return _harita_sonucu(
                yer,
                resmi,
            )

        katalog = yer_ara(yer)
        yerler = katalog.get("yerler") or []

        if katalog.get("durum") in {
            "kesin",
            "secim_gerekli",
        }:
            if katalog.get("eslesme_turu") == "ad_sorguda":
                return eski_cozum(yer, tercih, yer_id)

            duraklar = (
                _duraklar(yer)
                if tercih == "otomatik"
                else []
            )

            harita_kayitlari = []

            for kayit in yerler:
                nokta = harita_yerini_getir(kayit["yer_id"])

                if nokta is not None:
                    harita_kayitlari.append({
                        "yer_id": kayit["yer_id"],
                        "ad": nokta["ad"],
                        "tur": "harita_yeri",
                        "adres": nokta["bulunan_adres"],
                    })

            if harita_kayitlari:
                harita_idleri = {
                    kayit["yer_id"]
                    for kayit in harita_kayitlari
                }

                digerleri = [
                    kayit
                    for kayit in yerler
                    if kayit["yer_id"] not in harita_idleri
                ]

                return _secim(
                    yer,
                    tercih,
                    harita_kayitlari + digerleri,
                    duraklar,
                )

            sonuc, hata = eski_cozum(yer, tercih, yer_id)

            if sonuc.get("cozum_turu") == "yer_secimi_gerekli":
                sonuc["durak_onerileri"] = _durak_hatlarini_ekle(duraklar)
                return sonuc, hata

            if sonuc.get("cozum_turu") in {
                "geocoding",
                "resmi_yer_kaydi",
            }:
                if duraklar:
                    return _secim(
                        yer,
                        tercih,
                        yerler,
                        duraklar,
                    )

                return sonuc, hata

            if sonuc.get("cozum_turu") == "servis_hatasi":
                return sonuc, hata

            if len(yerler) == 1:
                adaylar = _harita_adaylarini_genis_ara(
                    yerler[0]["ad"]
                )

                if adaylar:
                    return _secim(
                        yer,
                        tercih,
                        harita_adaylarini_kaydet(adaylar),
                        duraklar,
                    )

            if (
                tercih == "otomatik"
                and duraklar
                and sonuc.get("cozum_turu") in {
                    "bulunamadi",
                    "konum_dogrulanamadi",
                }
            ):
                return _secim(
                    yer,
                    tercih,
                    [],
                    duraklar,
                )

            return sonuc, hata

        duraklar = (
            _duraklar(yer)
            if tercih == "otomatik"
            else []
        )

        harita_hatasi = None
        try:
            adaylar = _harita_adaylarini_genis_ara(yer)
        except GeocodingError as hata:
            harita_hatasi = hata
            adaylar = []

        if harita_hatasi is not None:
            return _servis_hatasi(yer, tercih, harita_hatasi)

        if adaylar:
            kayitlar = harita_adaylarini_kaydet(adaylar)

            return _secim(
                yer,
                tercih,
                kayitlar,
                duraklar,
            )

        if duraklar:
            return _secim(
                yer,
                tercih,
                [],
                duraklar,
            )

        duzeltilmis = _yazim_duzelt(yer)
        if duzeltilmis:
            katalog_duz = yer_ara(duzeltilmis)
            yerler_duz = katalog_duz.get("yerler") or []
            if katalog_duz.get("durum") in {"kesin", "secim_gerekli"} and yerler_duz:
                return _secim(yer, tercih, yerler_duz, [])

            duraklar = (
                _duraklar(duzeltilmis)
                if tercih == "otomatik"
                else []
            )
            if harita_hatasi is None:
                try:
                    adaylar = _harita_adaylarini_genis_ara(duzeltilmis)
                except GeocodingError as hata:
                    harita_hatasi = hata
                    adaylar = []
            else:
                adaylar = []

            if adaylar:
                return _secim(
                    yer,
                    tercih,
                    harita_adaylarini_kaydet(adaylar),
                    duraklar,
                )
            if duraklar:
                return _secim(yer, tercih, [], duraklar)

        if tercih == "otomatik":
            benzerler = _benzer_duraklar(yer)

            if benzerler:
                return _secim(yer, tercih, [], benzerler)

        if harita_hatasi is not None:
            return _servis_hatasi(yer, tercih, harita_hatasi)

        return _bos(yer, tercih), (
            "Harita kaynağında uygun konum "
            "bulunamadı. Mahalle, ilçe veya "
            "açık adres ekleyerek yeniden ara."
        )

    except GeocodingError as hata:
        return _servis_hatasi(yer, tercih, hata)

    except HTTPException:
        raise

    except Exception as hata:
        raise HTTPException(
            status_code=503,
            detail=(
                "Yer adayları okunamadı "
                "veya kaydedilemedi. "
                "Sunucu günlüğünü kontrol et."
            ),
        ) from hata