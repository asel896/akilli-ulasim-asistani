import json
from pathlib import Path


for dosya_yolu in Path("veriler").glob("*.json"):
    with dosya_yolu.open("r", encoding="utf-8") as dosya:
        veri = json.load(dosya)

    if str(veri.get("code")) in {"100", "253"}:
        print(f"\nDosya: {dosya_yolu.name}")
        print(f"Hat: {veri.get('code')} - {veri.get('name')}")

        cizelgeler = veri.get("schedules", [])
        print(f"Çizelge sayısı: {len(cizelgeler)}")

        for cizelge in cizelgeler:
            print(
                f"{cizelge.get('day')}: "
                f"gidiş={len(cizelge.get('departure', []))}, "
                f"dönüş={len(cizelge.get('arrival', []))}"
            )