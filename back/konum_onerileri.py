"""Yerel katalog/durak önerileri. LLM/geocoding çağırmaz, koordinat önermez."""
import re
import unicodedata
from collections import defaultdict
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


def _durak_hatlarini_yukle(_sorgula):
    durak_hatlari = defaultdict(list)
    try:
        satirlar = _sorgula("""
            SELECT DISTINCT hd.durak_kodu, h.hat_kodu
            FROM hat_duraklar hd
            JOIN hatlar h ON h.hat_kodu = hd.hat_kodu
            WHERE h.hizmet_turu IS DISTINCT FROM 'gorevli'
            ORDER BY hd.durak_kodu, h.hat_kodu
        """)
        for durak_kodu, hat_kodu in satirlar:
            kod = str(durak_kodu)
            hat = str(hat_kodu)
            if hat not in durak_hatlari[kod]:
                durak_hatlari[kod].append(hat)
    except Exception:
        pass
    return durak_hatlari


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
        durak_hatlari = _durak_hatlarini_yukle(_sorgula)
        sonuc = []
        for kimlik, ad, tur, alternatifler in yerler:
            sonuc.append({"tur": "yer", "yer_id": int(kimlik), "ad": ad,
                          "aciklama": f"Yer · {_TURLER.get(tur, str(tur))} · Yerel katalog",
                          "_arama": [normalize(ad), normalize(tur),
                                     *(normalize(a) for a in (alternatifler or []))]})
        for kod, ad, *_ in duraklar:
            kod_str = str(kod)
            temiz_ad = re.sub(r"^\s*\d+\s*[-–]\s*", "", str(ad)).strip()
            hatlar = durak_hatlari.get(kod_str, [])
            hat_metni = f" · Hatlar: {', '.join(hatlar)}" if hatlar else ""
            sonuc.append({
                "tur": "durak",
                "durak_kodu": kod_str,
                "ad": temiz_ad,
                "hatlar": hatlar,
                "aciklama": f"Otobüs durağı · Kod: {kod_str}{hat_metni}",
                "_arama": [normalize(temiz_ad), normalize(kod_str)],
            })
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