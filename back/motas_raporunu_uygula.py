import argparse
import json
import math
from collections import Counter
from pathlib import Path

from db import baglanti_ac
from motas_karsilastir import farklari_bul, koordinat


def oku(dosya):
    return json.loads(dosya.read_text(encoding="utf-8-sig"))


def vt_oku(cur):
    cur.execute(
        "SELECT hat_kodu, hat_adi, kaynak_aktif FROM public.hatlar"
    )
    hatlar = {
        str(k): {"hat_adi": ad, "kaynak_aktif": aktif}
        for k, ad, aktif in cur.fetchall()
    }

    cur.execute(
        "SELECT durak_kodu, durak_adi, enlem, boylam "
        "FROM public.duraklar"
    )
    duraklar = {
        str(k): {
            "durak_adi": ad,
            "enlem": lat,
            "boylam": lon,
        }
        for k, ad, lat, lon in cur.fetchall()
    }

    cur.execute(
        "SELECT hat_kodu, yon, sira, durak_kodu "
        "FROM public.hat_duraklar ORDER BY hat_kodu, yon, sira"
    )
    yollar = {}
    for hat, yon, sira, durak in cur.fetchall():
        anahtar = (str(hat), yon)
        yol = yollar.setdefault(anahtar, [])
        if sira != len(yol) + 1:
            raise ValueError(f"{hat}/{yon}: Durak sıraları kesintili.")
        yol.append(str(durak))

    return hatlar, yollar, duraklar


def kaynaklari_oku(rapor, dizin):
    hatlar = {}
    for dosya in sorted((dizin / "kaynaklar").glob("*.json")):
        hat = oku(dosya)
        kod = hat["kod"]

        if not isinstance(kod, str) or kod in hatlar:
            raise ValueError("Kaynaklarda geçersiz veya tekrarlı hat.")

        if set(hat["yonler"]) != {"gidis", "donus"}:
            raise ValueError(f"{kod}: Yön bilgileri eksik.")

        if not isinstance(hat["ad"], str) or not hat["ad"].strip():
            raise ValueError(f"{kod}: Hat adı geçersiz.")

        for yon, duraklar in hat["yonler"].items():
            if not isinstance(duraklar, list):
                raise ValueError(f"{kod}/{yon}: Durak listesi geçersiz.")
            for durak in duraklar:
                if (
                    not isinstance(durak["kod"], str)
                    or not durak["kod"].strip()
                    or not isinstance(durak["ad"], str)
                    or not durak["ad"].strip()
                ):
                    raise ValueError(f"{kod}: Durak bilgisi geçersiz.")
                lat, lon = koordinat(
                    durak["enlem"], durak["boylam"]
                )
                if lat == 0 and lon == 0:
                    raise ValueError(f"{kod}: Sıfır koordinat bulundu.")

        hatlar[kod] = hat

    kayitlar = rapor["hatlar"]
    kodlar = {h["kod"] for h in kayitlar}

    if (
        len(kodlar) != len(kayitlar)
        or set(hatlar) != kodlar
        or len(hatlar) != rapor["liste_baglanti_sayisi"]
        or len(hatlar) != rapor["vt_hat_sayisi"]
    ):
        raise ValueError("Rapor veya kaynak kapsamı eksik.")

    for kayit in kayitlar:
        if hatlar[kayit["kod"]]["url"] != kayit["url"]:
            raise ValueError("Rapor ile kaynak adresleri uyuşmuyor.")

    return hatlar


def farklar(kaynaklar, durum, esik):
    hatlar, yollar, duraklar = durum

    if set(hatlar) != set(kaynaklar):
        raise ValueError("Veritabanındaki hat kapsamı değişmiş.")

    return {
        kod: farklari_bul(
            kaynak, hatlar[kod], yollar, duraklar, esik
        )
        for kod, kaynak in kaynaklar.items()
    }


def uygula(cur, kaynaklar, plan):
    yeni_duraklar = {}

    for fark_listesi in plan.values():
        for fark in fark_listesi:
            if fark["tur"] == "vtde_olmayan_durak":
                durak = fark["motas"]
                kod = durak["kod"]
                if kod in yeni_duraklar and yeni_duraklar[kod] != durak:
                    raise ValueError(f"{kod}: Çelişen yeni durak.")
                yeni_duraklar[kod] = durak

    for kod, durak in yeni_duraklar.items():
        cur.execute(
            "INSERT INTO public.duraklar "
            "(durak_kodu, durak_adi, enlem, boylam) "
            "VALUES (%s, %s, %s, %s)",
            (kod, durak["ad"], durak["enlem"], durak["boylam"]),
        )

    for kod, fark_listesi in plan.items():
        kaynak = kaynaklar[kod]

        for fark in fark_listesi:
            tur = fark["tur"]

            if tur == "hat_adi":
                cur.execute(
                    "UPDATE public.hatlar SET hat_adi = %s "
                    "WHERE hat_kodu = %s",
                    (fark["motas"], kod),
                )
            elif tur == "aktiflik":
                cur.execute(
                    "UPDATE public.hatlar SET kaynak_aktif = %s "
                    "WHERE hat_kodu = %s",
                    (fark["motas"], kod),
                )
            elif tur == "durak_adi":
                cur.execute(
                    "UPDATE public.duraklar SET durak_adi = %s "
                    "WHERE durak_kodu = %s",
                    (fark["motas"], fark["kod"]),
                )
            elif tur == "koordinat":
                lat, lon = fark["motas"]
                cur.execute(
                    "UPDATE public.duraklar SET enlem = %s, boylam = %s "
                    "WHERE durak_kodu = %s",
                    (lat, lon, fark["kod"]),
                )
            elif tur == "durak_sirasi":
                yon = fark["yon"]
                duraklar = kaynak["yonler"][yon]

                if not duraklar:
                    raise ValueError(
                        f"{kod}/{yon}: Boş liste otomatik uygulanamaz."
                    )

                cur.execute(
                    "DELETE FROM public.hat_duraklar "
                    "WHERE hat_kodu = %s AND yon = %s",
                    (kod, yon),
                )
                cur.executemany(
                    "INSERT INTO public.hat_duraklar "
                    "(hat_kodu, yon, sira, durak_kodu) "
                    "VALUES (%s, %s, %s, %s)",
                    [
                        (kod, yon, sira, durak["kod"])
                        for sira, durak in enumerate(duraklar, 1)
                    ],
                )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--rapor", required=True, type=Path)
    parser.add_argument("--uygula", action="store_true")
    args = parser.parse_args()

    rapor = oku(args.rapor)
    if (
        rapor["durum"] not in {
            "FARK_BULUNDU", "KONTROL_EDILEN_ALANLAR_AYNI"
        }
        or rapor["hatalar"]
        or rapor["yeni_hatlar"]
        or rapor["listede_gorulmeyen_hatlar"]
    ):
        raise ValueError("Tamamlanmamış veya kapsamı değişmiş rapor.")

    esik = float(rapor["koordinat_esigi_metre"])
    if not math.isfinite(esik) or esik < 0:
        raise ValueError("Koordinat eşiği geçersiz.")

    kaynaklar = kaynaklari_oku(rapor, args.rapor.parent)
    beklenen = {h["kod"]: h["farklar"] for h in rapor["hatlar"]}
    izinli = {
        "hat_adi", "aktiflik", "durak_adi", "koordinat",
        "durak_sirasi", "vtde_olmayan_durak",
    }

    if any(
        f["tur"] not in izinli
        for liste in beklenen.values()
        for f in liste
    ):
        raise ValueError("Desteklenmeyen fark türü.")

    with baglanti_ac() as conn:
        with conn.cursor() as cur:
            cur.execute("SET LOCAL lock_timeout = '10s'")
            cur.execute("SET LOCAL statement_timeout = '60s'")

            if args.uygula:
                cur.execute(
                    "LOCK TABLE public.hatlar, public.duraklar, "
                    "public.hat_duraklar IN SHARE ROW EXCLUSIVE MODE"
                )
            else:
                cur.execute("SET TRANSACTION READ ONLY")

            plan = farklar(kaynaklar, vt_oku(cur), esik)

            if not any(plan.values()):
                print("Kaynakla karşılaştırılan alanlar zaten aynı.")
                conn.rollback()
                return

            if plan != beklenen:
                raise ValueError(
                    "Veritabanı veya kaynaklar rapordan farklı. "
                    "Yeni karşılaştırma raporu oluştur."
                )

            sayilar = Counter(
                f["tur"]
                for liste in plan.values()
                for f in liste
            )
            print("Etkilenen hat:", sum(bool(v) for v in plan.values()))
            for tur, adet in sorted(sayilar.items()):
                print(f"{tur}: {adet}")

            yeni = {
                f["motas"]["kod"]
                for liste in plan.values()
                for f in liste
                if f["tur"] == "vtde_olmayan_durak"
            }
            print("Eklenecek benzersiz durak:", len(yeni))

            if not args.uygula:
                conn.rollback()
                print("Ön kontrol geçti. Veritabanı değiştirilmedi.")
                return

            uygula(cur, kaynaklar, plan)
            kalan = farklar(kaynaklar, vt_oku(cur), esik)

            if any(kalan.values()):
                raise ValueError(
                    "Son kontrolde fark kaldı. İşlem geri alınacak."
                )

        conn.commit()
        print("Güncelleme kaydedildi. Son karşılaştırmada fark yok.")
        print("Güzergâh çizgileri ve sefer saatleri değiştirilmedi.")


if __name__ == "__main__":
    main()