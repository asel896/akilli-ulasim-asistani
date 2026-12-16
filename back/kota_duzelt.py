from pathlib import Path


def degistir(metin, eski, yeni, adet=1):
    if metin.count(eski) != adet:
        raise ValueError("Beklenen kod bloğu bulunamadı. Dosyalara dokunulmadı.")
    return metin.replace(eski, yeni)


def main():
    klasor = Path(__file__).resolve().parent
    api = klasor / "main.py"
    test = klasor / "adres_testi.py"
    api_eski = api.read_text(encoding="utf-8-sig")
    test_eski = test.read_text(encoding="utf-8-sig")

    eski = """    except Exception as hata:
        raise HTTPException(
            status_code=503,
            detail=(
                "Adres çözümleme sırasında hata oluştu: """
    yeni = """    except Exception as hata:
        kod = getattr(hata, "code", None)
        if kod is None:
            kod = getattr(hata, "status_code", None)

        if str(kod) == "429":
            raise HTTPException(
                status_code=429,
                detail="Adres çözümleme servisi kullanım sınırına ulaştı.",
            ) from hata

        raise HTTPException(
            status_code=503,
            detail=(
                "Adres çözümleme sırasında hata oluştu: """
    api_yeni = degistir(api_eski, eski, yeni, adet=2)

    test_yeni = degistir(
        test_eski,
        "def testleri_calistir(testler):",
        "def testleri_calistir(testler, aralik):",
    )
    test_yeni = degistir(
        test_yeni,
        '            "istekler_arasi_saniye": 2,',
        '            "istekler_arasi_saniye": aralik,',
    )
    test_yeni = degistir(
        test_yeni,
        '            if sira < len(altin["testler"]):\n                time.sleep(2)',
        '''            if sonuc.get("http_durumu") == 429:
                print(f"Kullanım sınırı: test {sira}. sorguda durduruldu.")
                break

            if sira < len(altin["testler"]):
                time.sleep(aralik)''',
    )
    test_yeni = degistir(
        test_yeni,
        '        "genel": sonuclari_ozetle(sonuclar),',
        '''        "genel": {
            **sonuclari_ozetle(sonuclar),
            "planlanan_sorgu": len(altin["testler"]),
            "kalan_sorgu": len(altin["testler"]) - len(sonuclar),
        },''',
    )
    test_yeni = degistir(
        test_yeni,
        "    args = parser.parse_args()",
        '''    parser.add_argument("--aralik", type=float, default=2.0)
    args = parser.parse_args()
    if not 1 <= args.aralik <= 3600:
        parser.error("--aralik 1 ile 3600 saniye arasında olmalı.")''',
    )
    test_yeni = degistir(
        test_yeni,
        "            testleri_calistir(testler)",
        "            testleri_calistir(testler, args.aralik)",
    )

    compile(api_yeni, str(api), "exec")
    compile(test_yeni, str(test), "exec")

    for yol, eski_icerik in ((api, api_eski), (test, test_eski)):
        yedek = yol.with_suffix(".py.kota_yedek")
        with yedek.open("x", encoding="utf-8") as dosya:
            dosya.write(eski_icerik)

    api.write_text(api_yeni, encoding="utf-8")
    test.write_text(test_yeni, encoding="utf-8")
    print("429 ve test bekleme ayarı eklendi. Eski dosyalar yedeklendi.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, SyntaxError) as hata:
        raise SystemExit(str(hata))
