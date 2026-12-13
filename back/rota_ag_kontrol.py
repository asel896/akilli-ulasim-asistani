"""Gerçek veritabanı üzerinde örneklemli rota ağı kontrolü.

Veritabanını değiştirmez.
Tüm hatları aynı anda rota motoruna verir.
Dönen rotaları bağımsız durak/sıra kontrolleriyle doğrular.
Bütün ağda en iyi rota veya sefer uyumu garantisi vermez.
"""

import json
import math
import os
import random
from collections import defaultdict
from datetime import datetime
from pathlib import Path

from rota_motoru import hesapla
from vt_dogruluk_kontrol import veritabanindan_oku, kontrol


def kus_ucusu(a, b):
    """Aktarma mesafesini motorun mesafe işlevini kullanmadan hesaplar."""
    lat1, lon1 = map(math.radians, a)
    lat2, lon2 = map(math.radians, b)

    h = (
        math.sin((lat2 - lat1) / 2) ** 2
        + math.cos(lat1)
        * math.cos(lat2)
        * math.sin((lon2 - lon1) / 2) ** 2
    )
    h = min(1.0, max(0.0, h))

    return 2 * 6371008.8 * math.atan2(
        math.sqrt(h),
        math.sqrt(1 - h),
    )


def main():
    veri = veritabanindan_oku()

    # Ağ denemelerinden önce temel veri bütünlüğü kontrol edilir.
    hatalar, _, _, _ = kontrol(
        veri,
        motoru_kontrol_et=False,
    )
    if hatalar:
        raise RuntimeError(
            "Veri bütünlüğü hatası var; önce vt_dogruluk_kontrol.py "
            "çıktısındaki hataları gider."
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
    kayitlar = []

    for d in veri["hat_duraklar"]:
        hat = str(d["hat_kodu"])
        if hat not in hatlar:
            continue

        kod = str(d["durak_kodu"])
        yon = d["yon"]
        sira = int(d["sira"])
        durak = duraklar[kod]

        yollar[(hat, yon)].append((sira, kod))
        kayitlar.append((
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

    konumlar = {
        anahtar: dict(yol)
        for anahtar, yol in yollar.items()
    }

    def aday(kod):
        return {
            **duraklar[kod],
            "durak_kodu": kod,
            "mesafe_metre": None,
        }

    def dogrudan_var(bas, son):
        """Motoru çağırmadan, sırayla ilerleyen doğrudan bağlantı ara."""
        bas = set(bas)
        son = set(son)

        for yol in yollar.values():
            once_gorulen = set()

            for _, kod in yol:
                if kod in son and once_gorulen - {kod}:
                    return True
                if kod in bas:
                    once_gorulen.add(kod)

        return False

    denemeler = []
    gorulen = set()

    def deneme_ekle(bas, son):
        bas = tuple(sorted(set(bas)))
        son = tuple(sorted(set(son)))
        anahtar = (bas, son)

        if bas and son and anahtar not in gorulen:
            gorulen.add(anahtar)
            denemeler.append(anahtar)

    # Telefonda kontrol ettiğimiz çift, iki yönde.
    if {"10013", "10019"} <= set(duraklar):
        deneme_ekle(["10013"], ["10019"])
        deneme_ekle(["10019"], ["10013"])

    # Farklı hat/yönlerden yayılmış, tekrarlanabilir örnekler.
    uygun_yollar = [
        yol
        for _, yol in sorted(yollar.items())
        if len(yol) >= 4
    ]

    if not uygun_yollar:
        raise RuntimeError("Deneme oluşturulabilecek hat/yön bulunamadı.")

    adet = min(8, len(uygun_yollar))

    for i in range(adet):
        indeks = i * (len(uygun_yollar) - 1) // max(1, adet - 1)
        yol = uygun_yollar[indeks]

        bas = [kod for _, kod in yol[:2]]
        son = [kod for _, kod in yol[-2:]]

        deneme_ekle(bas, son)
        deneme_ekle(son, bas)

    # Sabit tohum: aynı veriyle aynı örnekler seçilir.
    rng = random.Random(20261213)
    kodlar = sorted({
        kod
        for yol in yollar.values()
        for _, kod in yol
    })

    for _ in range(12):
        secilen = rng.sample(kodlar, 4)
        deneme_ekle(secilen[:2], secilen[2:])

    rapor = {
        "zaman": datetime.now().isoformat(),
        "amac": "Orneklemli rota agi tutarlilik kontrolu",
        "hat_yon_sayisi": len(yollar),
        "denemeler": [],
    }

    for no, (bas, son) in enumerate(denemeler, 1):
        sorunlar = []
        beklenen_dogrudan = dogrudan_var(bas, son)
        cevap = {}
        secenekler = []

        def denetle(kosul, mesaj):
            if not kosul:
                sorunlar.append(mesaj)

        def etap_kontrol(hat, yon, b_sira, i_sira, b_kod, i_kod):
            yol = konumlar.get((str(hat), yon))

            denetle(yol is not None, f"Olmayan hat/yon: {hat}/{yon}")
            if yol is None:
                return

            denetle(
                isinstance(b_sira, int)
                and isinstance(i_sira, int)
                and b_sira < i_sira,
                f"Gecersiz etap sirasi: {hat}/{yon}",
            )
            denetle(
                yol.get(b_sira) == str(b_kod),
                f"Binis kodu/sirasi uyusmuyor: {hat}/{yon}",
            )
            denetle(
                yol.get(i_sira) == str(i_kod),
                f"Inis kodu/sirasi uyusmuyor: {hat}/{yon}",
            )
            denetle(
                str(b_kod) != str(i_kod),
                f"Ayni duraga yolculuk: {hat}/{yon}",
            )

        try:
            cevap = hesapla(
                [aday(kod) for kod in bas],
                [aday(kod) for kod in son],
                kayitlar,
                limit=10,
                aktarma_limiti=150,
            )

            denetle(isinstance(cevap, dict), "Yanit sozluk degil.")
            secenekler = cevap["secenekler"]
            denetle(isinstance(secenekler, list), "Secenekler liste degil.")
            denetle(
                cevap.get("basarili") == bool(secenekler),
                "Basari alani ile secenek listesi uyusmuyor.",
            )

            if beklenen_dogrudan:
                denetle(
                    cevap.get("sonuc_turu") == "dogrudan"
                    and bool(secenekler),
                    "Dogrudan baglanti varken dogrudan rota donmedi.",
                )
            elif secenekler:
                denetle(
                    cevap.get("sonuc_turu") == "tek_aktarma",
                    "Dogrudan baglanti yokken sonuc turu beklenmiyor.",
                )

            for s in secenekler:
                b_kod = str(s["binis_duragi"]["durak_kodu"])
                i_kod = str(s["inis_duragi"]["durak_kodu"])

                denetle(b_kod in bas, "Binis baslangic adaylari disinda.")
                denetle(i_kod in son, "Inis hedef adaylari disinda.")
                denetle(b_kod != i_kod, "Baslangic ve inis ayni durak.")

                if cevap["sonuc_turu"] == "dogrudan":
                    etap_kontrol(
                        s["hat_kodu"],
                        s["yon"],
                        s["binis_sirasi"],
                        s["inis_sirasi"],
                        b_kod,
                        i_kod,
                    )

                elif cevap["sonuc_turu"] == "tek_aktarma":
                    ilk = s["birinci_hat"]
                    ikinci = s["ikinci_hat"]
                    aktarma = s["aktarma"]

                    k1 = str(
                        aktarma["inilecek_durak"]["durak_kodu"]
                    )
                    k2 = str(
                        aktarma["binilecek_durak"]["durak_kodu"]
                    )

                    denetle(
                        ilk["hat_kodu"] != ikinci["hat_kodu"],
                        "Ayni hatla aktarma uretilmis.",
                    )

                    etap_kontrol(
                        ilk["hat_kodu"],
                        ilk["yon"],
                        ilk["binis_sirasi"],
                        ilk["inis_sirasi"],
                        b_kod,
                        k1,
                    )
                    etap_kontrol(
                        ikinci["hat_kodu"],
                        ikinci["yon"],
                        ikinci["binis_sirasi"],
                        ikinci["inis_sirasi"],
                        k2,
                        i_kod,
                    )

                    d1 = duraklar[k1]
                    d2 = duraklar[k2]
                    uzaklik = kus_ucusu(
                        (float(d1["enlem"]), float(d1["boylam"])),
                        (float(d2["enlem"]), float(d2["boylam"])),
                    )

                    denetle(
                        uzaklik <= 150.001,
                        "Aktarma duraklari 150 m sinirini asiyor.",
                    )
                    denetle(
                        abs(
                            uzaklik
                            - float(aktarma["yaklasik_mesafe_metre"])
                        ) <= 0.02,
                        "Bildirilen aktarma mesafesi uyusmuyor.",
                    )

        except Exception as hata:
            sorunlar.append(
                f"{type(hata).__name__}: {hata}"
            )

        kayit = {
            "baslangic_kodlari": bas,
            "hedef_kodlari": son,
            "dogrudan_baglanti_var": beklenen_dogrudan,
            "sonuc_turu": cevap.get("sonuc_turu")
            if isinstance(cevap, dict) else None,
            "incelenen_secenek_sayisi": len(secenekler)
            if isinstance(secenekler, list) else 0,
            "hatalar": sorunlar,
        }
        rapor["denemeler"].append(kayit)

        print(
            f"{no:02d}/{len(denemeler)} "
            f"tur={kayit['sonuc_turu']} "
            f"secenek={kayit['incelenen_secenek_sayisi']} "
            f"hata={len(sorunlar)}",
            flush=True,
        )

    hatali = [
        d for d in rapor["denemeler"]
        if d["hatalar"]
    ]
    aktarmali = sum(
        d["sonuc_turu"] == "tek_aktarma"
        for d in rapor["denemeler"]
    )

    rapor["hatali_deneme_sayisi"] = len(hatali)
    rapor["aktarmali_deneme_sayisi"] = aktarmali

    temel = Path(os.getenv("LOCALAPPDATA") or Path.home())
    dizin = temel / "akilli-ulasim-rota-kontrol"
    dizin.mkdir(parents=True, exist_ok=True)

    zaman = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    dosya = dizin / f"rota_ag_{zaman}.json"
    dosya.write_text(
        json.dumps(rapor, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print("\nDeneme:", len(denemeler))
    print("Aktarmali sonuc veren deneme:", aktarmali)
    print("Hatali deneme:", len(hatali))
    print("Rapor:", dosya)

    for d in hatali:
        print(
            "\nHATA:",
            d["baslangic_kodlari"],
            "->",
            d["hedef_kodlari"],
        )
        for hata in d["hatalar"]:
            print(" -", hata)

    if aktarmali == 0:
        print(
            "Bu orneklemde aktarmali sonuc uretilmedi; "
            "gercek veriyle aktarma kontrolu kapsam disinda kaldi."
        )

    print(
        "\nBu kontrol orneklemlidir. Aktarmali rotalarin "
        "tamamini bulma, en iyi rota, yurunebilirlik ve "
        "sefer uyumu dogrulanmaz."
    )

    return 1 if hatali else 0


if __name__ == "__main__":
    raise SystemExit(main())