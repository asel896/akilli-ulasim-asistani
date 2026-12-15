"""Onceki rapordaki servis hatalarini bir kez yeniden denetler."""

import json
import os
from collections import Counter
from datetime import datetime
from pathlib import Path

from db import baglanti_ac
from geocoding import adres_adaylarini_bul, GeocodingError
from yer_aramasi import resmi_yer_ara
from konum_cozumu import _duraklar


def main():
    klasor = (
        Path(os.environ.get("LOCALAPPDATA", str(Path.home())))
        / "akilli-ulasim-inceleme"
    )

    raporlar = sorted(klasor.glob("kaynak_kontrol_*.json"))

    if not raporlar:
        raise SystemExit("Onceki kaynak_kontrol raporu bulunamadi.")

    onceki = raporlar[-1]
    veri = json.loads(onceki.read_text(encoding="utf-8-sig"))

    kodlar = sorted({
        int(r["yer_id"])
        for r in veri["sonuclar"]
        if r["durum"] == "servis_hatasi"
    })

    if not kodlar:
        print("Onceki raporda servis hatasi yok. Istek gonderilmedi.")
        return

    with baglanti_ac() as conn:
        with conn.cursor() as cur:
            cur.execute("SET TRANSACTION READ ONLY")
            cur.execute(
                "SELECT yer_id, ad FROM public.yerler "
                "WHERE yer_id = ANY(%s::bigint[]) ORDER BY yer_id",
                (kodlar,),
            )
            yerler = cur.fetchall()

        conn.rollback()

    if {int(r[0]) for r in yerler} != set(kodlar):
        raise SystemExit(
            "Katalog kapsami degismis. Yeni bir inceleme gerekiyor."
        )

    sonuclar = []

    for kimlik, ad in yerler:
        sonuc = {"yer_id": kimlik, "ad": ad}

        try:
            resmi = resmi_yer_ara(ad)
            adaylar = (
                [resmi]
                if resmi
                else adres_adaylarini_bul(ad)
            )
            duraklar = [] if adaylar else _duraklar(ad)

            durum = (
                "resmi_kaynakta_bulundu" if resmi
                else "harita_adayi_bulundu" if adaylar
                else "durak_secimi_gerekli" if duraklar
                else "konum_dogrulanamadi"
            )

            sonuc.update(
                durum=durum,
                adaylar=adaylar,
                durak_onerileri=duraklar,
            )

        except GeocodingError as hata:
            sonuc.update(
                durum="servis_hatasi",
                hata=str(hata),
                hata_turu=getattr(hata, "tur", None),
                http_durumu=getattr(hata, "http_durumu", None),
                yeniden_deneme_saniye=getattr(
                    hata,
                    "yeniden_deneme_saniye",
                    None,
                ),
            )

        except Exception as hata:
            sonuc.update(
                durum="teknik_hata",
                hata_turu=type(hata).__name__,
                hata=str(hata),
            )

        sonuclar.append(sonuc)

        print(
            f"{len(sonuclar):02}/{len(yerler)} "
            f"{ad}: {sonuc['durum']}",
            flush=True,
        )

        if (
            sonuc.get("http_durumu") in {403, 429}
            or (sonuc.get("yeniden_deneme_saniye") or 0) > 0
        ):
            print(
                "Servis bekleme istedigi icin "
                "kalan istekler durduruldu."
            )
            break

    hedef = klasor / (
        "servis_tekrar_"
        + datetime.now().strftime("%Y%m%d_%H%M%S_%f")
        + ".json"
    )

    rapor = {
        "onceki_rapor": str(onceki),
        "planlanan": len(yerler),
        "tamamlandi": len(sonuclar) == len(yerler),
        "ozet": dict(
            Counter(r["durum"] for r in sonuclar)
        ),
        "sonuclar": sonuclar,
        "kapsam": (
            "Onceki servis hatalarinin tek seferlik tekraridir. "
            "Saha dogrulugu olculmez."
        ),
    }

    hedef.write_text(
        json.dumps(
            rapor,
            ensure_ascii=False,
            indent=2,
            default=str,
        ),
        encoding="utf-8",
    )

    print(json.dumps(rapor["ozet"], ensure_ascii=False, indent=2))
    print("Veritabani degistirilmedi.")
    print("Rapor:", hedef)


if __name__ == "__main__":
    main()