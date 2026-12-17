"""Nominatim icin kalici onbellek ve sinirli HTTP denemesi."""

import hashlib
import json
import math
import os
import sqlite3
import time
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path

import requests


_OTURUM = requests.Session()
_POZITIF_TTL = 86400
_BOS_TTL = 300


class NominatimHatasi(Exception):
    def __init__(self, mesaj, tur, http_durumu=None, bekle=None):
        super().__init__(mesaj)
        self.tur = tur
        self.http_durumu = http_durumu
        self.yeniden_deneme_saniye = bekle


def _dosya():
    ayar = os.environ.get("NOMINATIM_CACHE_DIR")

    if ayar:
        klasor = Path(ayar)
    else:
        temel = os.environ.get(
            "LOCALAPPDATA",
            str(Path.home() / ".cache"),
        )
        klasor = Path(temel) / "akilli-ulasim" / "cache"

    klasor.mkdir(parents=True, exist_ok=True)
    return klasor / "nominatim_v1.sqlite3"


def _retry_after(deger):
    if not deger:
        return None

    try:
        saniye = float(deger)
    except (TypeError, ValueError):
        try:
            tarih = parsedate_to_datetime(str(deger))

            if tarih.tzinfo is None:
                tarih = tarih.replace(tzinfo=timezone.utc)

            saniye = (
                tarih - datetime.now(timezone.utc)
            ).total_seconds()
        except (TypeError, ValueError, OverflowError):
            return None

    return max(0.0, saniye) if math.isfinite(saniye) else None


def _oku(conn, anahtar):
    kayit = conn.execute(
        "SELECT bitis, veri FROM cevaplar WHERE anahtar = ?",
        (anahtar,),
    ).fetchone()

    if kayit is None or kayit[0] <= time.time():
        return None

    try:
        veri = json.loads(kayit[1])
        return veri if isinstance(veri, (list, dict)) else None
    except (TypeError, ValueError):
        return None


def ara(
    url,
    parametreler,
    user_agent,
    son_zaman=None,
    *,
    ters_arama=False,
    hiz_anahtari=None,
):
    hedef = hiz_anahtari or url
    if son_zaman is None:
        son_zaman = time.monotonic() + 20

    anahtar = hashlib.sha256(
        json.dumps(
            {"url": url, "params": parametreler},
            sort_keys=True,
            ensure_ascii=False,
        ).encode("utf-8")
    ).hexdigest()

    conn = None

    try:
        conn = sqlite3.connect(
            _dosya(),
            timeout=max(0.05, son_zaman - time.monotonic()),
            isolation_level=None,
        )

        conn.execute(
            "CREATE TABLE IF NOT EXISTS cevaplar "
            "(anahtar TEXT PRIMARY KEY, "
            "bitis REAL NOT NULL, veri TEXT NOT NULL)"
        )
        conn.execute(
            "CREATE TABLE IF NOT EXISTS hiz "
            "(hedef TEXT PRIMARY KEY, son REAL NOT NULL, "
            "engel REAL NOT NULL, http INTEGER)"
        )

        veri = _oku(conn, anahtar)

        if veri is not None:
            return veri

        # Backend ve kontrol scripti ayni dosya kilidini kullanir.
        conn.execute("BEGIN IMMEDIATE")

        try:
            veri = _oku(conn, anahtar)

            if veri is not None:
                return veri

            conn.execute(
                "INSERT OR IGNORE INTO hiz VALUES (?, 0, 0, NULL)",
                (hedef,),
            )

            son, engel, onceki_http = conn.execute(
                "SELECT son, engel, http FROM hiz WHERE hedef = ?",
                (hedef,),
            ).fetchone()

            if engel > time.time():
                kalan = math.ceil(engel - time.time())

                raise NominatimHatasi(
                    f"Harita servisi HTTP {onceki_http} sonrasinda "
                    f"beklemede; {kalan} saniye sonra yeniden denenebilir.",
                    "servis_beklemede",
                    onceki_http,
                    kalan,
                )

            hata = None

            for deneme in range(2):
                bekleme = max(
                    0.0,
                    1.1 - max(0.0, time.time() - son),
                )
                kalan = son_zaman - time.monotonic()

                if kalan <= bekleme + 0.1:
                    raise hata or NominatimHatasi(
                        "Harita aramasinin sure siniri doldu.",
                        "zaman_asimi",
                    )

                if bekleme:
                    time.sleep(bekleme)

                kalan = son_zaman - time.monotonic()
                cevap = None
                tekrar_bekle = 2.0
                denenebilir = False

                try:
                    cevap = _OTURUM.get(
                        url,
                        params=parametreler,
                        headers={"User-Agent": user_agent},
                        timeout=(
                            min(2.0, kalan * 0.3),
                            min(5.0, kalan * 0.7),
                        ),
                    )
                    cevap.raise_for_status()

                    try:
                        veri = cevap.json()
                    except ValueError as sebep:
                        raise NominatimHatasi(
                            "Harita servisi gecersiz JSON dondurdu.",
                            "gecersiz_yanit",
                        ) from sebep

                    if ters_arama:
                        if not isinstance(veri, dict):
                            raise NominatimHatasi(
                                "Ters adres servisi gecersiz yanit dondurdu.",
                                "gecersiz_yanit",
                            )
                    elif not isinstance(veri, list):
                        raise NominatimHatasi(
                            "Harita servisi liste yerine farkli bir yanit dondurdu.",
                            "gecersiz_yanit",
                        )

                    ttl = _POZITIF_TTL if veri else _BOS_TTL

                    conn.execute(
                        "INSERT OR REPLACE INTO cevaplar VALUES (?, ?, ?)",
                        (
                            anahtar,
                            time.time() + ttl,
                            json.dumps(veri, ensure_ascii=False),
                        ),
                    )
                    conn.execute(
                        "DELETE FROM cevaplar WHERE bitis <= ?",
                        (time.time(),),
                    )

                    return veri

                except requests.exceptions.SSLError as sebep:
                    raise NominatimHatasi(
                        "Harita servisiyle guvenli TLS "
                        "baglantisi kurulamadi.",
                        "tls_hatasi",
                    ) from sebep

                except requests.Timeout:
                    hata = NominatimHatasi(
                        "Harita istegi zaman asimina ugradi.",
                        "zaman_asimi",
                    )
                    denenebilir = True

                except requests.ConnectionError:
                    hata = NominatimHatasi(
                        "Harita servisine ag baglantisi kurulamadi.",
                        "baglanti_hatasi",
                    )
                    denenebilir = True

                except requests.HTTPError as sebep:
                    kod = (
                        cevap.status_code
                        if cevap is not None
                        else None
                    )
                    sure = (
                        _retry_after(cevap.headers.get("Retry-After"))
                        if cevap is not None
                        else None
                    )

                    hata = NominatimHatasi(
                        f"Harita servisi HTTP {kod} hatasi dondurdu.",
                        "http_hatasi",
                        kod,
                        sure,
                    )

                    if kod in {403, 429}:
                        sure = (
                            sure
                            if sure is not None
                            else (900 if kod == 403 else 60)
                        )

                        conn.execute(
                            "UPDATE hiz SET engel = ?, http = ? "
                            "WHERE hedef = ?",
                            (time.time() + sure, kod, hedef),
                        )

                        raise NominatimHatasi(
                            str(hata),
                            "http_hatasi",
                            kod,
                            sure,
                        ) from sebep

                    denenebilir = kod in {
                        408, 500, 502, 503, 504,
                    }

                    if sure is not None:
                        tekrar_bekle = max(1.1, sure)
                        kalan = son_zaman - time.monotonic() - 0.1

                        if (
                            deneme == 1
                            or tekrar_bekle > min(5.0, kalan)
                        ):
                            conn.execute(
                                "UPDATE hiz SET engel = ?, http = ? "
                                "WHERE hedef = ?",
                                (time.time() + sure, kod, hedef),
                            )
                            raise hata from sebep

                except requests.RequestException as sebep:
                    raise NominatimHatasi(
                        "Harita istegi tamamlanamadi.",
                        "istek_hatasi",
                    ) from sebep

                finally:
                    son = time.time()

                    conn.execute(
                        "UPDATE hiz SET son = ? WHERE hedef = ?",
                        (son, hedef),
                    )

                    if cevap is not None:
                        cevap.close()

                if not denenebilir or deneme == 1:
                    raise hata

                if (
                    time.monotonic() + tekrar_bekle + 0.1
                    >= son_zaman
                ):
                    raise hata

                time.sleep(tekrar_bekle)

            raise hata

        finally:
            conn.commit()

    except NominatimHatasi:
        raise

    except (OSError, sqlite3.Error) as sebep:
        raise NominatimHatasi(
            "Yerel harita onbellegi acilamadi veya mesgul.",
            "onbellek_hatasi",
        ) from sebep

    finally:
        if conn is not None:
            conn.close()