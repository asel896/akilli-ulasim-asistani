"""20 sorguluk adres çözümleme değerlendirmesi.

Beklentiler ve veritabanı referansı API çağrılarından önce kaydedilir.
Ham yanıtlar korunur. Bu araç otomatik başarı yüzdesi hesaplamaz.
"""

import hashlib
import json
import os
import time
from datetime import datetime
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from db import baglanti_ac


API_URL = "http://127.0.0.1:8000/adres-coz"

# ASCII yazım, PowerShell üzerinden dosya oluşturulurken karakter
# bozulması yaşanmasını önlemek için tercih edildi.
TESTLER = [
    (
        "kod_01",
        "10013 kodlu duraktan 10019 kodlu duraga gitmek istiyorum",
        "Baslangic yalniz 10013; hedef yalniz 10019 olmali.",
    ),
    (
        "kod_02",
        "10024 kodlu duraga 10026 kodlu duraktan nasil giderim?",
        "Baslangic yalniz 10026; hedef yalniz 10024 olmali.",
    ),
    (
        "kod_03",
        "Beni 10045 kodlu duraktan 10070 kodlu duraga yonlendir",
        "Baslangic yalniz 10045; hedef yalniz 10070 olmali.",
    ),
    (
        "kod_04",
        "Hedefim 10080 kodlu durak, baslangicim 10064 kodlu durak",
        "Baslangic yalniz 10064; hedef yalniz 10080 olmali.",
    ),
    (
        "ad_01",
        "Vakiflar Bolge Mudurlugu duragindan Altay Kislasi duragina git",
        "Iki adin tam eslesen durak kodlari korunmali; adres aranmamali.",
    ),
    (
        "ad_02",
        "Topsogut Gul Sokak duragindan Aydogan Yol Ayrimi duragina git",
        "Iki adin tam eslesen durak kodlari korunmali; adres aranmamali.",
    ),
    (
        "ad_03",
        "Sutluce Muhtarligi duragindan TEIAS Trafo duragina git",
        "Iki adin tam eslesen durak kodlari korunmali; adres aranmamali.",
    ),
    (
        "ad_04",
        "Yazihan Ilce Jandarma duragindan Yazihan Anadolu Lisesi duragina git",
        "Iki adin tam eslesen durak kodlari korunmali; adres aranmamali.",
    ),
    (
        "sayi_01",
        "Sivas Yolu 13 duragindan Sivas Yolu 14 duragina git",
        "Baslangic Sivas Yolu 13; hedef Sivas Yolu 14 olmali. Sayilar karismamali.",
    ),
    (
        "sayi_02",
        "Tohma Koprusu 2 duragina Tohma Koprusu 1 duragindan gitmek istiyorum",
        "Baslangic Tohma Koprusu 1; hedef Tohma Koprusu 2 olmali.",
    ),
    (
        "sayi_03",
        "Fethiye 1 duragindan Fethiye 2 duragina git",
        "Baslangic Fethiye 1; hedef Fethiye 2 olmali.",
    ),
    (
        "ayni_ad_01",
        "Yazihan 10 duragindan 10077 kodlu duraga git",
        "Baslangicta en az 10062 ve 10063 korunmali; biri rastgele secilmemeli. Hedef yalniz 10077.",
    ),
    (
        "yazim_01",
        "Vakiflar Bolge Mudurlgu duragindan 10019 kodlu duraga git",
        "Baslangic yazimi korunmali; Vakiflar Bolge Mudurlugu icin onay istenmeli. Hedef yalniz 10019.",
    ),
    (
        "yazim_02",
        "Topsogut Gul Sokakk duragindan 10026 kodlu duraga git",
        "Baslangic yazimi korunmali; Topsogut Gul Sokak icin onay istenmeli. Hedef yalniz 10026.",
    ),
    (
        "yazim_03",
        "Sutluce Muhtarlgi duragindan 10070 kodlu duraga git",
        "Baslangic yazimi korunmali; Sutluce Muhtarligi icin onay istenmeli. Hedef yalniz 10070.",
    ),
    (
        "yazim_04",
        "Yazihan Anadolu Lisesii duragindan 10071 kodlu duraga git",
        "Baslangic yazimi korunmali; Yazihan Anadolu Lisesi icin onay istenmeli. Hedef yalniz 10071.",
    ),
    (
        "eksik_01",
        "10024 kodlu duraga gitmek istiyorum",
        "Baslangic eksik kalmali; uydurulmamali. Hedef yalniz 10024.",
    ),
    (
        "eksik_02",
        "10045 kodlu duraktayim, nasil giderim?",
        "Baslangic yalniz 10045; hedef eksik kalmali, uydurulmamali.",
    ),
    (
        "belirsiz_01",
        "Sivas Yolu duragindan 10019 kodlu duraga git",
        "Numarali adaylar varsa tek bir numara rastgele secilmemeli. Hedef yalniz 10019.",
    ),
    (
        "belirsiz_02",
        "10019 kodlu duraktan Yazihan duragina git",
        "Baslangic yalniz 10019; genis hedef tek bir numarali duraga otomatik indirgenmemeli.",
    ),
]


def kaydet(yol, veri):
    gecici = yol.with_suffix(yol.suffix + ".tmp")
    gecici.write_text(
        json.dumps(veri, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    gecici.replace(yol)


def ozet(veri):
    metin = json.dumps(
        veri,
        ensure_ascii=False,
        sort_keys=True,
    )
    return hashlib.sha256(metin.encode("utf-8")).hexdigest()


def yaniti_oku(ham):
    metin = ham.decode("utf-8")

    try:
        return json.loads(metin)
    except json.JSONDecodeError:
        return {"json_olmayan_yanit": metin}


def main():
    # Referans tum duraklari kapsar; ilk 80 kayitla sinirli degildir.
    # Adlarin sahadaki dogrulugunu degil, mevcut VT durumunu belgeler.
    with baglanti_ac() as conn:
        satirlar = conn.execute(
            """
            SELECT durak_kodu, durak_adi
            FROM duraklar
            ORDER BY durak_kodu
            """
        ).fetchall()

    referans = [
        {"kod": str(kod), "ad": ad}
        for kod, ad in satirlar
    ]

    plan = [
        {
            "id": kimlik,
            "metin": metin,
            "baslangic_turu": "durak",
            "hedef_turu": "durak",
            "beklenti": beklenti,
        }
        for kimlik, metin, beklenti in TESTLER
    ]

    zaman = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    temel = Path(os.getenv("LOCALAPPDATA") or Path.home())
    dizin = temel / "akilli-ulasim-degerlendirme" / zaman
    dizin.mkdir(parents=True, exist_ok=False)

    belge = {
        "surum": 2,
        "amac": "Gelistirme degerlendirmesi; bagimsiz saha testi degildir.",
        "hazirlanma_zamani": datetime.now().isoformat(),
        "api_url": API_URL,
        "test_sayisi": len(plan),
        "plan_sha256": ozet(plan),
        "referans_sha256": ozet(referans),
        "testler": plan,
    }

    # API yanitlari gorulmeden once beklentiler sabitlenir.
    kaydet(dizin / "plan.json", belge)
    kaydet(dizin / "durak_referansi.json", referans)

    rapor = {
        "plan_sha256": belge["plan_sha256"],
        "tamamlandi": False,
        "sonuclar": [],
    }
    sonuc_yolu = dizin / "sonuclar.json"
    kaydet(sonuc_yolu, rapor)

    print("Kayit klasoru:", dizin)
    print("Beklentiler API cagrilarindan once kaydedildi.")

    try:
        for sira, test in enumerate(plan, 1):
            veri = {
                "metin": test["metin"],
                "baslangic_turu": test["baslangic_turu"],
                "hedef_turu": test["hedef_turu"],
            }

            istek = Request(
                API_URL,
                data=json.dumps(veri).encode("utf-8"),
                headers={
                    "Content-Type": "application/json; charset=utf-8",
                },
                method="POST",
            )

            kayit = {
                "id": test["id"],
                "http_durumu": None,
                "yanit": None,
                "teknik_hata": None,
                "degerlendirme": "incelenmedi",
            }
            baslangic = time.monotonic()

            try:
                with urlopen(istek, timeout=90) as cevap:
                    kayit["http_durumu"] = cevap.status
                    kayit["yanit"] = yaniti_oku(cevap.read())

            except HTTPError as hata:
                kayit["http_durumu"] = hata.code
                ham = hata.read()
                try:
                    kayit["yanit"] = yaniti_oku(ham)
                except UnicodeDecodeError:
                    kayit["teknik_hata"] = "HTTP hata yaniti UTF-8 okunamadi."

            except (URLError, TimeoutError, OSError, ValueError) as hata:
                kayit["teknik_hata"] = str(hata)

            kayit["sure_saniye"] = round(
                time.monotonic() - baslangic,
                3,
            )

            rapor["sonuclar"].append(kayit)
            kaydet(sonuc_yolu, rapor)

            print(
                f"{sira:02d}/{len(plan)} {test['id']} "
                f"HTTP={kayit['http_durumu']} "
                f"sure={kayit['sure_saniye']} sn"
            )

            # Kota veya servis hatasinda ust uste yeni istek gonderme.
            if (
                kayit["http_durumu"] in (429, 503)
                or kayit["teknik_hata"] is not None
            ):
                print("Teknik hata nedeniyle durduruldu; kayitlar korundu.")
                break

            if sira < len(plan):
                time.sleep(15)

    except KeyboardInterrupt:
        print("\nKullanici durdurdu; tamamlanan kayitlar korundu.")

    rapor["tamamlandi"] = len(rapor["sonuclar"]) == len(plan)
    kaydet(sonuc_yolu, rapor)

    print("Kaydedilen yanit:", len(rapor["sonuclar"]))
    print("Planlanan sorgu:", len(plan))
    print("Sonuc dosyasi:", sonuc_yolu)
    print("Henuz basari yuzdesi hesaplanmadi; yanitlar incelenecek.")


if __name__ == "__main__":
    main()