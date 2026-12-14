"""Kullanıcının birlikte değerlendirmeyi seçtiği aynı adlı duraklar."""

import re

from fastapi import HTTPException

from db import baglanti_ac
from durak_eslestirme import eslestirme_metni


def durak_grubunu_coz(kodlar):
    if (
        not isinstance(kodlar, list)
        or not 2 <= len(kodlar) <= 50
        or any(
            not isinstance(kod, str)
            or re.fullmatch(r"[0-9]{5}", kod) is None
            for kod in kodlar
        )
        or len(set(kodlar)) != len(kodlar)
    ):
        raise HTTPException(
            status_code=422,
            detail="Durak grubu 2–50 farklı ve geçerli durak kodu içermeli.",
        )

    try:
        with baglanti_ac() as conn:
            satirlar = conn.execute(
                """
                SELECT durak_kodu, durak_adi, enlem, boylam
                FROM duraklar
                WHERE durak_kodu = ANY(%s::varchar[])
                ORDER BY durak_kodu
                """,
                (kodlar,),
            ).fetchall()
    except Exception as hata:
        raise HTTPException(
            status_code=503,
            detail="Durak grubu okunurken veritabanına ulaşılamadı.",
        ) from hata

    if {str(s[0]) for s in satirlar} != set(kodlar):
        raise HTTPException(
            status_code=422,
            detail="Seçilen duraklardan biri artık bulunamıyor. Yeniden ara.",
        )

    adlar = {
        eslestirme_metni(ad)
        for _, ad, _, _ in satirlar
    }

    # Sayılar normalizasyon sırasında korunur.
    # Örneğin Sivas Yolu 13 ve Sivas Yolu 14 birlikte alınmaz.
    if len(adlar) != 1 or not next(iter(adlar)):
        raise HTTPException(
            status_code=422,
            detail="Yalnız aynı adlı duraklar birlikte değerlendirilebilir.",
        )

    duraklar = [
        {
            "durak_kodu": str(kod),
            "durak_adi": ad,
            "enlem": float(lat) if lat is not None else None,
            "boylam": float(lon) if lon is not None else None,
            "eslesme_turu": "kullanici_durak_grubu",
        }
        for kod, ad, lat, lon in satirlar
    ]

    gorunen_ad = re.sub(
        r"^\s*\d{5}\s*[-–]\s*",
        "",
        satirlar[0][1],
    ).strip()

    return {
        "anlasilan_yer": gorunen_ad,
        "eslesme_sayisi": len(duraklar),
        "birden_fazla_eslesme": True,
        "konum_turu": "durak",
        "cozum_turu": "durak_eslesmesi",
        "adres_koordinati": None,
        "durak_eslesmeleri": duraklar,
        "ayni_adli_duraklar": [],
        "geocoding_hatasi": None,
        "durak_grubu_secildi": True,
    }, None