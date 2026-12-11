"""Harita kayıtlarını kaynak kimliğiyle saklar."""
from math import isfinite

from psycopg.types.json import Jsonb

from db import baglanti_ac


KAYNAK = "OpenStreetMap Nominatim"


def harita_adaylarini_kaydet(adaylar):
    sonuc = []

    with baglanti_ac() as baglanti:
        with baglanti.transaction():
            for aday in adaylar:
                enlem = float(aday["enlem"])
                boylam = float(aday["boylam"])
                osm_turu = aday["osm_turu"]
                osm_kimligi = int(
                    aday["osm_kimligi"]
                )

                if not (
                    isfinite(enlem)
                    and isfinite(boylam)
                    and -90 <= enlem <= 90
                    and -180 <= boylam <= 180
                    and (
                        enlem != 0
                        or boylam != 0
                    )
                    and osm_turu in {
                        "node", "way", "relation",
                    }
                    and osm_kimligi > 0
                ):
                    raise ValueError(
                        "Geçersiz harita adayı."
                    )

                kimlik = (
                    f"{osm_turu}/{osm_kimligi}"
                )

                yer_id = baglanti.execute(
                    """
                    INSERT INTO yerler (
                        ad, tur, enlem, boylam,
                        alan_geojson, kaynak,
                        kaynak_kimligi
                    )
                    VALUES (
                        %s, 'harita_yeri',
                        %s, %s, %s, %s, %s
                    )
                    ON CONFLICT (
                        kaynak, kaynak_kimligi
                    )
                    DO UPDATE SET
                        ad = EXCLUDED.ad,
                        enlem = EXCLUDED.enlem,
                        boylam = EXCLUDED.boylam,
                        alan_geojson =
                            EXCLUDED.alan_geojson,
                        guncellendi = now()
                    RETURNING yer_id
                    """,
                    (
                        aday["ad"],
                        enlem,
                        boylam,
                        Jsonb(
                            aday.get(
                                "alan_geojson"
                            )
                        ),
                        KAYNAK,
                        kimlik,
                    ),
                ).fetchone()[0]

                baglanti.execute(
                    """
                    INSERT INTO
                        yer_harita_kayitlari (
                            yer_id,
                            osm_turu,
                            osm_kimligi,
                            bulunan_adres
                        )
                    VALUES (%s, %s, %s, %s)
                    ON CONFLICT (yer_id)
                    DO UPDATE SET
                        bulunan_adres =
                            EXCLUDED.bulunan_adres,
                        alindi = now()
                    """,
                    (
                        yer_id,
                        osm_turu,
                        osm_kimligi,
                        aday["bulunan_adres"],
                    ),
                )

                sonuc.append({
                    "yer_id": yer_id,
                    "ad": aday["ad"],
                    "tur": "harita_yeri",
                    "adres": (
                        aday["bulunan_adres"]
                    ),
                })

    return sonuc


def harita_yerini_getir(yer_id):
    with baglanti_ac() as baglanti:
        satir = baglanti.execute(
            """
            SELECT
                y.ad,
                y.enlem,
                y.boylam,
                y.alan_geojson,
                h.osm_turu,
                h.osm_kimligi,
                h.bulunan_adres,
                h.alindi >=
                    now() - interval '30 days'
            FROM yerler y
            JOIN yer_harita_kayitlari h
                ON h.yer_id = y.yer_id
            WHERE y.yer_id = %s
              AND y.kaynak = %s
              AND y.kaynak_kimligi =
                  h.osm_turu || '/' ||
                  h.osm_kimligi::text
            """,
            (yer_id, KAYNAK),
        ).fetchone()

    if satir is None:
        return None

    (
        ad,
        enlem,
        boylam,
        alan,
        osm_turu,
        osm_id,
        adres,
        guncel,
    ) = satir

    enlem = float(enlem)
    boylam = float(boylam)

    if not (
        isfinite(enlem)
        and isfinite(boylam)
        and -90 <= enlem <= 90
        and -180 <= boylam <= 180
        and (
            enlem != 0
            or boylam != 0
        )
    ):
        return None

    return {
        "ad": ad,
        "guncel": guncel,
        "enlem": enlem,
        "boylam": boylam,
        "bulunan_adres": adres,
        "alan_geojson": alan,
        "kaynak": KAYNAK,
        "atif": (
            "© OpenStreetMap contributors"
        ),
        "osm_turu": osm_turu,
        "osm_kimligi": int(osm_id),
        "yer_id": yer_id,
    }