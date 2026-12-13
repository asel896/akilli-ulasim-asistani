"""Önceki raporda rota bulunamayan örnekler için bağımsız kontrol.

Yalnız seçilen başlangıç/hedef durak adaylarını değerlendirir.
Veritabanına yazmaz.
"""

import json
import os
from collections import defaultdict
from datetime import datetime
from pathlib import Path

from rota_ag_kontrol import kus_ucusu
from rota_motoru import hesapla
from vt_dogruluk_kontrol import veritabanindan_oku, kontrol


RAPOR_ADI = "rota_ag_20261213_173822_870465.json"


def main():
    temel = Path(os.getenv("LOCALAPPDATA") or Path.home())
    dizin = temel / "akilli-ulasim-rota-kontrol"
    kaynak = dizin / RAPOR_ADI

    onceki = json.loads(kaynak.read_text(encoding="utf-8"))
    denemeler = [
        d
        for d in onceki["denemeler"]
        if d["sonuc_turu"] is None
        and d["incelenen_secenek_sayisi"] == 0
        and not d["hatalar"]
    ]

    if not denemeler:
        raise RuntimeError("Kontrol edilecek sonuçsuz deneme bulunamadı.")

    veri = veritabanindan_oku()
    hatalar, _, _, _ = kontrol(veri, motoru_kontrol_et=False)

    if hatalar:
        raise RuntimeError(
            "Veri bütünlüğü hatası var; ağ kontrolü yapılmadı."
        )

    duraklar = {
        str(d["durak_kodu"]): d
        for d in veri["duraklar"]
    }
    hatlar = {
        str(h["hat_kodu"]): h
        for h in veri["hatlar"]
        if h.get("hizmet_turu") != "gorevli"
    }

    yollar = defaultdict(list)
    motor_kayitlari = []

    for d in veri["hat_duraklar"]:
        hat = str(d["hat_kodu"])
        if hat not in hatlar:
            continue

        kod = str(d["durak_kodu"])
        sira = int(d["sira"])
        yon = d["yon"]
        durak = duraklar[kod]

        yollar[(hat, yon)].append((sira, kod))
        motor_kayitlari.append((
            hat,
            hatlar[hat]["hat_adi"],
            yon,
            sira,
            kod,
            float(durak["enlem"]),
            float(durak["boylam"]),
        ))

    for yol in yollar.values():
        yol.sort()

    def aday(kod):
        return {
            **duraklar[kod],
            "durak_kodu": kod,
            "mesafe_metre": None,
        }

    def referans_ara(bas, son):
        # Her aktarım durağına geçerli birinci etaplar.
        ilk_etaplar = defaultdict(list)

        # Her aktarım durağından geçerli ikinci etaplar.
        son_etaplar = defaultdict(list)

        # Önce doğrudan bağlantıyı ara.
        for (hat, yon), yol in sorted(yollar.items()):
            for b_sira, b_kod in yol:
                if b_kod not in bas:
                    continue

                for i_sira, i_kod in yol:
                    if (
                        i_kod in son
                        and b_sira < i_sira
                        and b_kod != i_kod
                    ):
                        return {
                            "tur": "dogrudan",
                            "hat": hat,
                            "yon": yon,
                            "binis": b_kod,
                            "inis": i_kod,
                            "binis_sirasi": b_sira,
                            "inis_sirasi": i_sira,
                        }

        # Bütün geçerli etapları doğrudan sıralardan çıkar.
        for (hat, yon), yol in sorted(yollar.items()):
            for t_sira, t_kod in yol:
                for b_sira, b_kod in yol:
                    if (
                        b_kod in bas
                        and b_sira < t_sira
                        and b_kod != t_kod
                    ):
                        ilk_etaplar[t_kod].append({
                            "hat": hat,
                            "yon": yon,
                            "binis": b_kod,
                            "inis": t_kod,
                            "binis_sirasi": b_sira,
                            "inis_sirasi": t_sira,
                        })

                for i_sira, i_kod in yol:
                    if (
                        i_kod in son
                        and t_sira < i_sira
                        and t_kod != i_kod
                    ):
                        son_etaplar[t_kod].append({
                            "hat": hat,
                            "yon": yon,
                            "binis": t_kod,
                            "inis": i_kod,
                            "binis_sirasi": t_sira,
                            "inis_sirasi": i_sira,
                        })

        # Motorun mekânsal hücreleme yöntemini kullanmadan,
        # aktarım duraklarının tüm çiftlerini karşılaştır.
        for k1 in sorted(ilk_etaplar):
            d1 = duraklar[k1]
            p1 = (float(d1["enlem"]), float(d1["boylam"]))

            for k2 in sorted(son_etaplar):
                d2 = duraklar[k2]
                p2 = (float(d2["enlem"]), float(d2["boylam"]))

                uzaklik = kus_ucusu(p1, p2)
                if uzaklik > 150:
                    continue

                for ilk in ilk_etaplar[k1]:
                    for son_etap in son_etaplar[k2]:
                        if (
                            ilk["hat"] != son_etap["hat"]
                            and ilk["binis"] != son_etap["inis"]
                        ):
                            return {
                                "tur": "tek_aktarma",
                                "birinci_etap": ilk,
                                "ikinci_etap": son_etap,
                                "aktarma_mesafesi_metre": round(
                                    uzaklik, 3
                                ),
                            }

        return None

    sonuclar = []

    for no, d in enumerate(denemeler, 1):
        bas = set(d["baslangic_kodlari"])
        son = set(d["hedef_kodlari"])

        # Güncel veriyle motoru da yeniden çalıştır:
        # önceki rapor ile mevcut verinin aynı olduğu varsayılmaz.
        cevap = hesapla(
            [aday(kod) for kod in sorted(bas)],
            [aday(kod) for kod in sorted(son)],
            motor_kayitlari,
            limit=10,
            aktarma_limiti=150,
        )
        referans = referans_ara(bas, son)
        motor_buldu = bool(cevap.get("secenekler"))
        referans_buldu = referans is not None
        uyusuyor = motor_buldu == referans_buldu

        kayit = {
            "baslangic_kodlari": sorted(bas),
            "hedef_kodlari": sorted(son),
            "guncel_motor_sonuc_turu": cevap.get("sonuc_turu"),
            "guncel_motor_rota_buldu": motor_buldu,
            "referans_baglanti": referans,
            "baglanti_varligi_uyusuyor": uyusuyor,
        }
        sonuclar.append(kayit)

        print(
            f"{no:02d}/{len(denemeler)} "
            f"motor={cevap.get('sonuc_turu')} "
            f"referans={referans['tur'] if referans else None} "
            f"uyum={uyusuyor}",
            flush=True,
        )

    uyusmazliklar = [
        s for s in sonuclar
        if not s["baglanti_varligi_uyusuyor"]
    ]

    rapor = {
        "zaman": datetime.now().isoformat(),
        "onceki_rapor": str(kaynak),
        "kapsam": (
            "Onceki rapordaki sonuc bulunamayan aday kumeleri, "
            "guncel salt okunur veriyle yeniden incelendi."
        ),
        "aktarma_limiti_metre": 150,
        "denemeler": sonuclar,
        "uyusmazlik_sayisi": len(uyusmazliklar),
    }

    zaman = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    dosya = dizin / f"bagimsiz_baglanti_{zaman}.json"
    dosya.write_text(
        json.dumps(rapor, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print("\nKontrol edilen örnek:", len(sonuclar))
    print("Uyuşmazlık:", len(uyusmazliklar))
    print("Rapor:", dosya)

    for kayit in uyusmazliklar:
        print(json.dumps(kayit, ensure_ascii=False, indent=2))

    print(
        "\nSonuç yalnız bu aday kümeleri, mevcut durak sıraları "
        "ve 150 m kuş uçuşu aktarma kuralı içindir. "
        "Sefer uyumu ve yürünebilirlik doğrulanmaz."
    )

    return 1 if uyusmazliklar else 0


if __name__ == "__main__":
    raise SystemExit(main())