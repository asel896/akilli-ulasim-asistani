import json
from pathlib import Path


dosya = Path("veriler/2a-maliye-mbb-masti-2osb-inonu-myo.json")

with dosya.open("r", encoding="utf-8") as f:
    veri = json.load(f)

print("Anahtarlar:", list(veri.keys()))


aranacak_sozcukler = (
    "saat",
    "sefer",
    "departure",
    "arrival",
    "schedule",
    "time",
)

bulunan = 0


def alanlari_ara(deger, yol="root"):
    global bulunan

    if isinstance(deger, dict):
        for anahtar, icerik in deger.items():
            yeni_yol = f"{yol}.{anahtar}"

            if any(sozcuk in anahtar.casefold() for sozcuk in aranacak_sozcukler):
                print(f"\n{yeni_yol}: {str(icerik)[:1000]}")
                bulunan += 1

                if bulunan >= 30:
                    return

            alanlari_ara(icerik, yeni_yol)

            if bulunan >= 30:
                return

    elif isinstance(deger, list):
        for sira, oge in enumerate(deger):
            alanlari_ara(oge, f"{yol}[{sira}]")

            if bulunan >= 30:
                return


alanlari_ara(veri)

if bulunan == 0:
    print("Sefer saatiyle ilgili alan bulunamadı.")

print("\nİlk çizelgenin tamamı:")
print(json.dumps(veri["schedules"][0], ensure_ascii=False, indent=2))