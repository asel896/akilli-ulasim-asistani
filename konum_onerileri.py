"""Yerel katalog/durak önerileri. LLM/geocoding çağırmaz, koordinat önermez."""
import re
import unicodedata
from threading import Lock
from time import monotonic

from fastapi import APIRouter, Query

router = APIRouter()
_kilit = Lock()
_onbellek = None
_yuklendi = 0.0
_KISALTMALAR = {"uni": "universite", "univ": "universite", "fak": "fakulte",
                 "hast": "hastane", "yurtlar": "yurt", "yurtlari": "yurt"}
_TURLER = {"yurt": "Yurt", "universite": "Üniversite", "fakulte": "Fakülte",
           "hastane": "Hastane", "avm": "AVM", "otogar": "Otogar", "gar": "Gar",
           "park": "Park", "resmi_kurum": "Resmî kurum"}


def normalize(metin):
    metin = str(metin or "").translate(str.maketrans("ıİşŞğĞüÜöÖçÇ", "iissgguuoocc")).lower()
    metin = "".join(c for c in unicodedata.normalize("NFKD", metin)
                    if not unicodedata.combining(c))
    return " ".join(_KISALTMALAR.get(x, x) for x in re.findall(r"[a-z0-9]+", metin))


def _kayitlari_yukle():
    global _onbellek, _yuklendi
    with _kilit:
        if _onbellek is not None and monotonic() - _yuklendi < 60:
            return _onbellek
        from rota_api import _sorgula, _duraklari_yukle
        yerler = _sorgula("""
            SELECT y.yer_id, y.ad, y.tur,
                   ARRAY(SELECT a.ad FROM yer_adlari a
                         WHERE a.yer_id = y.yer_id ORDER BY a.ad)
            FROM yerler y ORDER BY y.yer_id
        """)
        duraklar, _ = _duraklari_yukle()
        sonuc = []
        for kimlik, ad, tur, alternatifler in yerler:
            sonuc.append({"tur": "yer", "yer_id": int(kimlik), "ad": ad,
                          "aciklama": f"Yer · {_TURLER.get(tur, str(tur))} · Yerel katalog",
                          "_arama": [normalize(ad), normalize(tur),
                                     *(normalize(a) for a in (alternatifler or []))]})
        for kod, ad, *_ in duraklar:
            temiz_ad = re.sub(r"^\s*\d+\s*[-–]\s*", "", str(ad)).strip()
            sonuc.append({"tur": "durak", "durak_kodu": str(kod), "ad": temiz_ad,
                          "aciklama": f"Otobüs durağı · Kod: {kod}",
                          "_arama": [normalize(temiz_ad), normalize(kod)]})
        _onbellek = tuple(sonuc)
        _yuklendi = monotonic()
        return _onbellek


def onerileri_bul(sorgu, kayitlar, limit=12):
    q = normalize(sorgu)
    if len(q.replace(" ", "")) < 2:
        return []
    def puan(k):
        alanlar = k["_arama"]
        if any(q == x for x in alanlar):
            return 0
        if any(x.startswith(q) for x in alanlar):
            return 1
        if any(q in x for x in alanlar):
            return 2
        if any(q.replace(" ", "") in x.replace(" ", "") for x in alanlar):
            return 3
        sozcukler = " ".join(alanlar).split()
        if all(any(s.startswith(t) for s in sozcukler) for t in q.split()):
            return 4
        return None
    gruplar = {"yer": [], "durak": []}
    gorulen = set()
    for k in kayitlar:
        kimlik = (k["tur"], str(k.get("yer_id", k.get("durak_kodu"))))
        p = puan(k)
        if p is None or kimlik in gorulen:
            continue
        gorulen.add(kimlik)
        gruplar[k["tur"]].append((p, normalize(k["ad"]), kimlik[1], k))
    for liste in gruplar.values():
        liste.sort(key=lambda x: x[:3])
    sonuc = []
    # İki tür de varsa aynı adlı duraklar yerleri listeden düşürmesin.
    while len(sonuc) < limit and any(gruplar.values()):
        for tur in ("yer", "durak"):
            if gruplar[tur] and len(sonuc) < limit:
                kayit = gruplar[tur].pop(0)[3]
                sonuc.append({a: v for a, v in kayit.items() if not a.startswith("_")})
    return sonuc


@router.get("/konum/oneriler", tags=["Konum arama"])
def konum_onerileri(q: str = Query(min_length=0, max_length=100),
                    limit: int = Query(default=12, ge=1, le=20)):
    if len(normalize(q).replace(" ", "")) < 2:
        return {"sorgu": q, "oneriler": []}
    return {"sorgu": q, "oneriler": onerileri_bul(q, _kayitlari_yukle(), limit)}
