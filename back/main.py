import re
from time import perf_counter
from typing import Literal

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from db import baglanti_ac
from geocoding import adresi_koordinata_cevir, GeocodingError
from yer_aramasi import yer_ara, yer_getir, yer_koordinat_kaydi
from rota_api import router as rota_router, _duraklari_yukle, Koordinat
from konum_onerileri import router as konum_oneri_router
from durak_grubu import durak_grubunu_coz
from datetime import datetime

from rota_motoru import (
    adaylari_bul,
    mesafe,
    rota_bul,
    yakin_duraklari_genislet,
)

from adres_coz import (
    adresleri_coz,
    metni_normalize_et,
    durak_ara,
    dogrudan_hatlari_bul,
    tek_aktarmali_hatlari_bul,
    hat_duraklarini_getir,
    sefer_saatlerini_getir,
)


app = FastAPI(
    title="Akıllı Ulaşım Asistanı API",
    description="Malatya toplu taşıma hatları için yönlendirme servisi",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(rota_router)
app.include_router(konum_oneri_router)


class GeocodingRequest(BaseModel):
    adres: str


class YolTarifiIstegi(BaseModel):
    soru: str
    gun: str | None = None


class AdresCozIstegi(BaseModel):
    metin: str
    baslangic_turu: Literal["otomatik", "durak", "adres"] = "otomatik"
    hedef_turu: Literal["otomatik", "durak", "adres"] = "otomatik"
    baslangic_yer_id: int | None = None
    hedef_yer_id: int | None = None


class DogalDilRotaIstegi(BaseModel):
    baslangic_durak_kodlari: list[str] | None = Field(
        default=None,
        min_length=2,
        max_length=50,
    )
    hedef_durak_kodlari: list[str] | None = Field(
        default=None,
        min_length=2,
        max_length=50,
    )
    yakindaki_duraklari_kullan: bool = False
    baslangic_metni: str | None = Field(
        default=None,
        min_length=1,
        max_length=300,
    )
    baslangic_durak_kodu: str | None = Field(
        default=None,
        pattern=r"^[0-9]{5}$",
    )
    hedef_durak_kodu: str | None = Field(
        default=None,
        pattern=r"^[0-9]{5}$",
    )
    soru: str = Field(min_length=1, max_length=1000)
    baslangic_koordinati: Koordinat | None = None
    baslangic_kaynagi: Literal["cihaz", "harita"] = "cihaz"
    hedef_koordinati: Koordinat | None = None
    baslangic_dogruluk_metre: float | None = Field(
        default=None,
        ge=0,
        allow_inf_nan=False,
    )
    hedef_metni: str | None = Field(
        default=None,
        min_length=1,
        max_length=300,
    )
    baslangic_turu: Literal["otomatik", "durak", "adres"] = "otomatik"
    hedef_turu: Literal["otomatik", "durak", "adres"] = "otomatik"
    baslangic_yer_id: int | None = None
    hedef_yer_id: int | None = None
    yaricap_metre: float = Field(
        default=1000,
        gt=0,
        le=5000,
        allow_inf_nan=False,
    )
    aday_limiti: int = Field(default=10, ge=1, le=50)
    sonuc_limiti: int = Field(default=5, ge=1, le=50)


GUNLER = [
    "Pazartesi",
    "Salı",
    "Çarşamba",
    "Perşembe",
    "Cuma",
    "Cumartesi",
    "Pazar",
]

GENEL_YERLER = {
    "malatya",
    "yesilyurt",
    "battalgazi",
    "merkez",
    "turkiye",
}


def gunu_duzenle(girilen_gun):
    if not girilen_gun:
        return None

    for gun in GUNLER:
        if metni_normalize_et(girilen_gun) == metni_normalize_et(gun):
            return gun

    return None


def duraklari_jsona_cevir(durak_satirlari):
    return [
        {
            "sira": sira,
            "durak_kodu": kod,
            "durak_adi": ad,
        }
        for sira, kod, ad in durak_satirlari
    ]


def eslesme_metin_temizle(metin):
    from durak_eslestirme import eslestirme_metni

    return eslestirme_metni(metin)


def yer_cok_genel_mi(yer):
    if not yer:
        return False

    return metni_normalize_et(yer).strip() in GENEL_YERLER


def durak_eslesmelerini_jsona_cevir(durak_satirlari, aranan_yer):
    temiz_aranan = eslesme_metin_temizle(aranan_yer)
    sonuc = []

    for kod, ad, enlem, boylam in durak_satirlari:
        temiz_ad = eslesme_metin_temizle(ad)

        if temiz_ad == temiz_aranan:
            eslesme_turu = "tam"
        elif temiz_ad.startswith(temiz_aranan):
            eslesme_turu = "baslangictan"
        elif temiz_aranan in temiz_ad:
            eslesme_turu = "iceriyor"
        else:
            eslesme_turu = "diger"

        sonuc.append(
            {
                "durak_kodu": kod,
                "durak_adi": ad,
                "enlem": enlem,
                "boylam": boylam,
                "eslesme_turu": eslesme_turu,
            }
        )

    return sonuc


def adresi_geocode_et(adres):
    if not adres or not adres.strip():
        return None, None

    try:
        return adresi_koordinata_cevir(adres), None
    except GeocodingError as hata:
        return None, str(hata)


def saatleri_jsona_cevir(hat_kodu, yon, gun):
    if not gun:
        return []

    saat_satirlari = sefer_saatlerini_getir(hat_kodu, yon, gun)

    return [
        {
            "saat": (
                saat.strftime("%H:%M")
                if hasattr(saat, "strftime")
                else str(saat)
            ),
            "aciklama": aciklama,
        }
        for saat, aciklama in saat_satirlari
    ]


def sefer_saati_notunu_hazirla(ilk_durak_sirasi):
    if ilk_durak_sirasi != 1:
        return (
            "Sefer saatleri hattın başlangıç durağı içindir; "
            "bu güzergâhtaki biniş veya aktarma durağından "
            "geçiş saatini göstermez."
        )

    return None


def konum_turunu_belirle(yer, tercih="otomatik"):
    if tercih != "otomatik":
        return tercih

    temiz = metni_normalize_et(yer or "")

    if re.search(r"\b(durak\w*|durag\w*)\b", temiz):
        return "durak"

    if re.search(
        r"\b(kilise\w*|muze\w*|turbe\w*|kulliye\w*|hoyuk\w*|"
        r"dershane\w*|otel\w*|hastane\w*|universite\w*|fakulte\w*|"
        r"cadde\w*|sokak\w*|mahallesi|bulvari|"
        r"avm\w*|park\w*|meydan\w*|stadyum\w*)\b",
        temiz,
    ):
        return "adres"

    return "otomatik"


def _konumu_coz_onceki(yer, tercih="otomatik", yer_id=None):
    tur = konum_turunu_belirle(yer, tercih)

    sonuc = {
        "anlasilan_yer": yer,
        "eslesme_sayisi": 0,
        "birden_fazla_eslesme": False,
        "konum_turu": tur,
        "cozum_turu": "bulunamadi",
        "adres_koordinati": None,
        "durak_eslesmeleri": [],
        "ayni_adli_duraklar": [],
        "geocoding_hatasi": None,
    }

    if not yer:
        return sonuc, "Yer bilgisi anlaşılamadı."

    genel_yerler = {
        "belediye", "belediyesi",
        "yurt", "yurdu",
        "hastane", "hastanesi",
        "universite", "universitesi",
        "okul", "okulu",
        "avm",
    }

    if (
        yer_id is None
        and tercih != "durak"
        and metni_normalize_et(yer).strip() in genel_yerler
    ):
        sonuc["cozum_turu"] = "adres_netlestirme_gerekli"
        sonuc["netlestirme_gerekli"] = True
        return sonuc, (
            f"“{yer}” tek başına yeterince açık değil. "
            "Gitmek istediğin yerin tam adını, mahallesini "
            "veya ilçesini yaz."
        )

    if yer_cok_genel_mi(yer):
        sonuc["cozum_turu"] = "yetersiz_bilgi"
        return sonuc, (
            "Yer çok genel. Mahalle, cadde, kurumun tam adı "
            "veya durak adı belirt."
        )

    kod_eslesmesi = re.search(
        r"(?<!\w)([0-9]{5})\s+kodlu\b",
        str(yer),
        flags=re.IGNORECASE,
    )

    if kod_eslesmesi is None:
        kod_eslesmesi = re.fullmatch(
            r"\s*([0-9]{5})\s*",
            str(yer),
        )

    if tur != "adres" and kod_eslesmesi:
        durak_kodu = kod_eslesmesi.group(1)

        try:
            with baglanti_ac() as baglanti:
                kayit = baglanti.execute(
                    """
                    SELECT durak_kodu, durak_adi, enlem, boylam
                    FROM duraklar
                    WHERE durak_kodu = %s
                    """,
                    (durak_kodu,),
                ).fetchone()
        except Exception as hata:
            raise HTTPException(
                status_code=503,
                detail="Durak kodu sorgulanırken veritabanına ulaşılamadı.",
            ) from hata

        sonuc["konum_turu"] = "durak"

        if kayit is None:
            return sonuc, f"{durak_kodu} kodlu durak bulunamadı."

        kod, ad, enlem, boylam = kayit

        sonuc["durak_eslesmeleri"] = [
            {
                "durak_kodu": str(kod),
                "durak_adi": ad,
                "enlem": float(enlem) if enlem is not None else None,
                "boylam": float(boylam) if boylam is not None else None,
                "eslesme_turu": "kod",
            }
        ]

        sonuc["eslesme_sayisi"] = 1
        sonuc["cozum_turu"] = "durak_eslesmesi"
        return sonuc, None

    kullanici_durak_istedi = (
        tercih == "durak"
        or bool(
            re.search(
                r"\b(durak\w*|durag\w*)\b",
                metni_normalize_et(yer or ""),
            )
        )
    )

    if yer_id is not None or not kullanici_durak_istedi:
        secilen = None

        if yer_id is not None:
            secilen = yer_getir(yer_id)
            katalog = {
                "durum": "kesin" if secilen else "bulunamadi",
                "yerler": [],
            }
        else:
            katalog = yer_ara(yer)

        if yer_id is not None and secilen is None:
            sonuc["cozum_turu"] = "gecersiz_yer_secimi"
            return sonuc, (
                "Seçilen yer artık bulunamıyor. "
                "Yer adını yeniden yaz."
            )

        if katalog["durum"] == "secim_gerekli":
            toplam = katalog.get("toplam_aday", 0)
            adaylar = katalog.get("yerler") or []

            sonuc["eslesme_sayisi"] = toplam
            sonuc["birden_fazla_eslesme"] = toplam > 1

            if (
                adaylar
                and katalog.get("eslesme_turu") != "ad_sorguda"
            ):
                sonuc["cozum_turu"] = "yer_secimi_gerekli"
                sonuc["yer_adaylari"] = [
                    {
                        "yer_id": aday["yer_id"],
                        "ad": aday["ad"],
                        "tur": aday["tur"],
                    }
                    for aday in adaylar
                ]

                return sonuc, (
                    "Benzer bir yer bulundu. Onaylayarak devam et."
                    if toplam == 1
                    else "Birden fazla yer bulundu. Gitmek istediğin yeri seç."
                )

            sonuc["cozum_turu"] = "adres_netlestirme_gerekli"
            sonuc["netlestirme_gerekli"] = True

            return sonuc, (
                "Yazdığın yer kesin olarak eşleştirilemedi. "
                "Kurumun tam adını, mahallesini veya açık adresini yaz."
            )

        if katalog["durum"] == "kesin":
            if secilen is None:
                adaylar = katalog.get("yerler") or []

                if adaylar:
                    secilen = yer_getir(adaylar[0]["yer_id"])

            if secilen is None:
                sonuc["cozum_turu"] = "gecersiz_yer_secimi"
                return sonuc, "Yer kaydı değişmiş. Yeniden arama yap."

            koordinat, hata = adresi_geocode_et(secilen["ad"])
            sonuc["geocoding_hatasi"] = hata

            if hata:
                sonuc["cozum_turu"] = "servis_hatasi"
                return sonuc, (
                    "Konum arama servisine şu an ulaşılamıyor. "
                    "Daha sonra tekrar dene."
                )

            if koordinat is None:
                if (
                    secilen.get("enlem") is not None
                    and secilen.get("boylam") is not None
                ):
                    koordinat = yer_koordinat_kaydi(secilen)
                else:
                    sonuc["cozum_turu"] = "konum_dogrulanamadi"
                    return sonuc, (
                        "Bu yerin harita konumu bulunamadı. "
                        "Mahalle, ilçe veya açık adres ekleyerek "
                        "yeniden ara."
                    )

            sonuc["anlasilan_yer"] = secilen["ad"]
            sonuc["konum_turu"] = "adres"
            sonuc["adres_koordinati"] = koordinat
            sonuc["cozum_turu"] = "geocoding"
            sonuc["eslesme_sayisi"] = 1

            return sonuc, None

    duraklar = durak_eslesmelerini_jsona_cevir(
        durak_ara(yer),
        yer,
    )

    if tur != "adres":
        sonuc["eslesme_sayisi"] = len(duraklar)
        sonuc["birden_fazla_eslesme"] = len(duraklar) > 1

        if len(duraklar) > 1:
            sonuc["konum_turu"] = "durak"
            sonuc["cozum_turu"] = "yer_secimi_gerekli"
            sonuc["netlestirme_gerekli"] = True
            sonuc["eslesme_sayisi"] = len(duraklar)
            sonuc["birden_fazla_eslesme"] = True
            sonuc["adres_koordinati"] = None

            # Seçilmemiş adayları kesin eşleşme olarak kullanma.
            sonuc["durak_eslesmeleri"] = []
            sonuc["yer_adaylari"] = []
            sonuc["durak_onerileri"] = duraklar

            return sonuc, (
                "Birden fazla durak bulundu. "
                "Gitmek istediğin durağı listeden seç."
            )

        if duraklar:
            sonuc["konum_turu"] = "durak"
            sonuc["cozum_turu"] = "durak_eslesmesi"
            sonuc["durak_eslesmeleri"] = duraklar
            return sonuc, None

    acikca_durak = (
        tercih == "durak"
        or bool(
            re.search(
                r"\b(durak\w*|durag\w*)\b",
                metni_normalize_et(yer or ""),
            )
        )
    )

    if tur == "durak" and acikca_durak:
        return sonuc, (
            "İstenen durak bulunamadı. "
            "Durak kodunu veya tam durak adını yaz."
        )

    koordinat, hata = adresi_geocode_et(yer)
    sonuc["geocoding_hatasi"] = hata

    if hata:
        sonuc["cozum_turu"] = "servis_hatasi"
        return sonuc, (
            "Konum arama servisine şu an ulaşılamıyor. "
            "Daha sonra tekrar dene."
        )

    if koordinat is not None:
        sonuc["konum_turu"] = "adres"
        sonuc["adres_koordinati"] = koordinat
        sonuc["cozum_turu"] = "geocoding"
        return sonuc, None

    return sonuc, (
        "Konum bulunamadı. Mahalle, ilçe, kurumun tam adı "
        "veya açık adres ekleyerek yeniden ara."
    )


@app.get("/")
def ana_sayfa():
    return {"mesaj": "Akıllı Ulaşım Asistanı API çalışıyor."}


@app.get("/saglik")
def saglik_kontrolu():
    return {"durum": "çalışıyor"}


@app.get("/hat/{hat_kodu}/saatler", tags=["Backend ve Rota"])
def hat_sefer_saatleri(
    hat_kodu: str,
    yon: Literal["gidis", "donus"] = "gidis",
    gun: str | None = None,
):
    secili_gun = gunu_duzenle(gun) if gun else GUNLER[datetime.now().weekday()]
    if not secili_gun:
        raise HTTPException(
            status_code=422,
            detail=(
                "Gün; Pazartesi, Salı, Çarşamba, Perşembe, "
                "Cuma, Cumartesi veya Pazar olmalı."
            ),
        )

    saatler = saatleri_jsona_cevir(hat_kodu.strip(), yon, secili_gun)
    return {
        "basarili": True,
        "hat_kodu": hat_kodu.strip(),
        "yon": yon,
        "gun": secili_gun,
        "saatler": saatler,
        "not": "Sefer saatleri hattın ilk durağından kalkış saatleridir.",
    }


@app.get("/hat/{hat_kodu}/sonraki-sefer", tags=["Backend ve Rota"])
def sonraki_sefer(
    hat_kodu: str,
    yon: Literal["gidis", "donus"] = "gidis",
):
    simdi = datetime.now()
    bugun = GUNLER[simdi.weekday()]
    saatler = saatleri_jsona_cevir(hat_kodu.strip(), yon, bugun)

    en_yakin = None
    en_kucuk_fark = None
    simdi_dk = simdi.hour * 60 + simdi.minute

    for kayit in saatler:
        saat_str = str(kayit.get("saat") or "")
        parcalar = saat_str.split(":")
        if len(parcalar) < 2:
            continue
        try:
            saat_dk = int(parcalar[0]) * 60 + int(parcalar[1])
        except ValueError:
            continue

        fark = saat_dk - simdi_dk
        if fark >= 0 and (en_kucuk_fark is None or fark < en_kucuk_fark):
            en_kucuk_fark = fark
            en_yakin = saat_str

    return {
        "basarili": True,
        "hat_kodu": hat_kodu.strip(),
        "yon": yon,
        "gun": bugun,
        "sonraki_saat": en_yakin,
        "kalan_dakika": en_kucuk_fark,
    }


@app.get("/hat/{hat_kodu}/duraklar", tags=["Backend ve Rota"])
def hat_duraklari(
    hat_kodu: str,
    yon: Literal["gidis", "donus"] = "gidis",
):
    hat = hat_kodu.strip()
    durak_satirlari = hat_duraklarini_getir(hat, yon, 1, 9999)
    duraklar = duraklari_jsona_cevir(durak_satirlari)

    satirlar, _ = _duraklari_yukle()
    duraklar = harita_koordinatlarini_ekle(duraklar, satirlar)

    return {
        "basarili": True,
        "hat_kodu": hat,
        "yon": yon,
        "durak_sayisi": len(duraklar),
        "duraklar": duraklar,
    }


@app.post("/harita/ters-adres")
def ters_adres_bul(nokta: Koordinat):
    from urllib.parse import urlsplit

    from geocoding import NOMINATIM_URL
    from nominatim_istemcisi import ara, NominatimHatasi

    if nokta.enlem == 0 and nokta.boylam == 0:
        raise HTTPException(
            status_code=422,
            detail="Geçerli bir konum gerekli.",
        )

    parca = urlsplit(NOMINATIM_URL)
    ters_url = f"{parca.scheme}://{parca.netloc}/reverse"

    try:
        sonuc = ara(
            ters_url,
            {
                "lat": str(nokta.enlem),
                "lon": str(nokta.boylam),
                "format": "jsonv2",
                "addressdetails": 1,
                "accept-language": "tr",
            },
            (
                "AkilliUlasimAsistani/1.3 "
                "(https://github.com/asel896/akilli-ulasim-asistani)"
            ),
            ters_arama=True,
            hiz_anahtari=NOMINATIM_URL,
        )
    except NominatimHatasi as hata:
        raise HTTPException(
            status_code=503,
            detail="Yaklaşık adres şu anda alınamıyor.",
        ) from hata

    adres = sonuc.get("display_name")

    if not isinstance(adres, str) or not adres.strip():
        return {
            "basarili": False,
            "adres": None,
        }

    return {
        "basarili": True,
        "adres": adres.strip(),
        "kaynak": "OpenStreetMap Nominatim",
        "not": "Bu, seçilen noktaya yakın yaklaşık bir adrestir.",
    }

@app.post("/geocode")
def geocode_endpoint(girdi: GeocodingRequest):
    try:
        sonuc = adresi_koordinata_cevir(girdi.adres)
    except ValueError as hata:
        raise HTTPException(
            status_code=400,
            detail=str(hata),
        )
    except GeocodingError as hata:
        raise HTTPException(
            status_code=502,
            detail=str(hata),
        )

    if sonuc is None:
        return {
            "basarili": False,
            "mesaj": "Bu adres için koordinat bulunamadı.",
        }

    return {
        "basarili": True,
        "adres": girdi.adres,
        **sonuc,
    }


@app.post("/adres-coz")
def adres_coz_api(istek: AdresCozIstegi):
    metin = istek.metin.strip()

    if not metin:
        raise HTTPException(
            status_code=422,
            detail="Adres metni boş olamaz.",
        )

    try:
        adresler = adresleri_coz(metin)
    except Exception as hata:
        kod = (
            getattr(hata, "code", None)
            or getattr(hata, "status_code", None)
        )

        raise HTTPException(
            status_code=429 if str(kod) == "429" else 503,
            detail="Adres çözümleme servisi şu an kullanılamıyor.",
        ) from hata

    baslangic, baslangic_hatasi = konumu_coz(
        adresler.get("baslangic"),
        istek.baslangic_turu,
        istek.baslangic_yer_id,
    )

    hedef, hedef_hatasi = konumu_coz(
        adresler.get("hedef"),
        istek.hedef_turu,
        istek.hedef_yer_id,
    )

    hatalar = []

    if baslangic_hatasi:
        hatalar.append("Başlangıç: " + baslangic_hatasi)

    if hedef_hatasi:
        hatalar.append("Hedef: " + hedef_hatasi)

    return {
        "basarili": not hatalar,
        "baslangic": baslangic,
        "hedef": hedef,
        "hatalar": hatalar,
    }


@app.post("/yol-tarifi")
def yol_tarifi(istek: YolTarifiIstegi):
    soru = istek.soru.strip()

    if not soru:
        raise HTTPException(
            status_code=422,
            detail="Yol tarifi isteği boş olamaz.",
        )

    gun = None

    if istek.gun:
        gun = gunu_duzenle(istek.gun)

        if not gun:
            raise HTTPException(
                status_code=422,
                detail=(
                    "Gün; Pazartesi, Salı, Çarşamba, Perşembe, "
                    "Cuma, Cumartesi veya Pazar olmalı."
                ),
            )

    try:
        adresler = adresleri_coz(soru)
    except Exception as hata:
        kod = (
            getattr(hata, "code", None)
            or getattr(hata, "status_code", None)
        )

        raise HTTPException(
            status_code=429 if str(kod) == "429" else 503,
            detail="Adres çözümleme servisi şu an kullanılamıyor.",
        ) from hata

    baslangic_yeri = adresler.get("baslangic")
    hedef_yeri = adresler.get("hedef")

    if not baslangic_yeri or not hedef_yeri:
        raise HTTPException(
            status_code=422,
            detail="İstekten başlangıç ve hedef yeri anlaşılamadı.",
        )

    if yer_cok_genel_mi(baslangic_yeri):
        return {
            "basarili": False,
            "mesaj": (
                "Başlangıç yeri çok genel. "
                "Cadde, mahalle veya durak adı belirt."
            ),
            "anlasilan_baslangic": baslangic_yeri,
            "anlasilan_hedef": hedef_yeri,
        }

    if yer_cok_genel_mi(hedef_yeri):
        return {
            "basarili": False,
            "mesaj": (
                "Hedef yeri çok genel. "
                "Cadde, mahalle veya durak adı belirt."
            ),
            "anlasilan_baslangic": baslangic_yeri,
            "anlasilan_hedef": hedef_yeri,
        }

    baslangic_duraklari = durak_ara(baslangic_yeri)
    hedef_duraklari = durak_ara(hedef_yeri)

    if len(baslangic_duraklari) > 1 or len(hedef_duraklari) > 1:
        return {
            "basarili": False,
            "mesaj": (
                "Başlangıç veya hedef birden fazla durakla eşleşti. "
                "Durak kodu ya da daha ayrıntılı durak adı belirt."
            ),
            "anlasilan_baslangic": baslangic_yeri,
            "anlasilan_hedef": hedef_yeri,
            "secenekler": [],
        }

    if not baslangic_duraklari:
        return {
            "basarili": False,
            "mesaj": "Başlangıç yeriyle eşleşen durak bulunamadı.",
            "anlasilan_baslangic": baslangic_yeri,
            "anlasilan_hedef": hedef_yeri,
        }

    if not hedef_duraklari:
        return {
            "basarili": False,
            "mesaj": "Hedef yeriyle eşleşen durak bulunamadı.",
            "anlasilan_baslangic": baslangic_yeri,
            "anlasilan_hedef": hedef_yeri,
        }

    ortak_cevap = {
        "basarili": True,
        "anlasilan_baslangic": baslangic_yeri,
        "anlasilan_hedef": hedef_yeri,
        "gun": gun,
    }

    dogrudan_hatlar = dogrudan_hatlari_bul(
        baslangic_duraklari,
        hedef_duraklari,
    )

    if dogrudan_hatlar:
        secenekler = []

        for hat in dogrudan_hatlar:
            (
                hat_kodu,
                hat_adi,
                yon,
                ilk_sira,
                son_sira,
                baslangic_kodu,
                hedef_kodu,
                baslangic_durak_adi,
                hedef_durak_adi,
                durak_araligi,
            ) = hat

            durak_satirlari = hat_duraklarini_getir(
                hat_kodu,
                yon,
                ilk_sira,
                son_sira,
            )

            secenekler.append(
                {
                    "hat_kodu": hat_kodu,
                    "hat_adi": hat_adi,
                    "yon": yon,
                    "binis_duragi": {
                        "durak_kodu": baslangic_kodu,
                        "durak_adi": baslangic_durak_adi,
                    },
                    "inis_duragi": {
                        "durak_kodu": hedef_kodu,
                        "durak_adi": hedef_durak_adi,
                    },
                    "durak_sayisi": len(durak_satirlari),
                    "duraklar": duraklari_jsona_cevir(durak_satirlari),
                    "sefer_saatleri": saatleri_jsona_cevir(
                        hat_kodu,
                        yon,
                        gun,
                    ),
                    "sefer_saati_notu": sefer_saati_notunu_hazirla(
                        ilk_sira
                    ),
                }
            )

        return {
            **ortak_cevap,
            "sonuc_turu": "dogrudan",
            "secenekler": secenekler,
        }

    aktarmali_hatlar = tek_aktarmali_hatlari_bul(
        baslangic_duraklari,
        hedef_duraklari,
    )

    if not aktarmali_hatlar:
        return {
            **ortak_cevap,
            "basarili": False,
            "sonuc_turu": None,
            "mesaj": "Doğrudan veya tek aktarmalı güzergâh bulunamadı.",
            "secenekler": [],
        }

    secenekler = []

    for secenek in aktarmali_hatlar:
        (
            hat1_kodu,
            hat1_adi,
            yon1,
            bas_sira,
            aktarma1_sira,
            bas_kodu,
            aktarma1_kodu,
            bas_adi,
            hat2_kodu,
            hat2_adi,
            yon2,
            aktarma2_sira,
            hedef_sira,
            hedef_kodu,
            aktarma1_adi,
            aktarma2_adi,
            yuru_mesafesi,
            toplam_durak_araligi,
        ) = secenek

        birinci_etap = hat_duraklarini_getir(
            hat1_kodu,
            yon1,
            bas_sira,
            aktarma1_sira,
        )

        ikinci_etap = hat_duraklarini_getir(
            hat2_kodu,
            yon2,
            aktarma2_sira,
            hedef_sira,
        )

        secenekler.append(
            {
                "birinci_hat": {
                    "hat_kodu": hat1_kodu,
                    "hat_adi": hat1_adi,
                    "yon": yon1,
                    "duraklar": duraklari_jsona_cevir(birinci_etap),
                    "sefer_saatleri": saatleri_jsona_cevir(
                        hat1_kodu,
                        yon1,
                        gun,
                    ),
                    "sefer_saati_notu": sefer_saati_notunu_hazirla(
                        bas_sira
                    ),
                },
                "aktarma": {
                    "inilecek_durak": aktarma1_adi,
                    "binilecek_durak": aktarma2_adi,
                    "yurume_mesafesi_metre": round(yuru_mesafesi),
                },
                "ikinci_hat": {
                    "hat_kodu": hat2_kodu,
                    "hat_adi": hat2_adi,
                    "yon": yon2,
                    "duraklar": duraklari_jsona_cevir(ikinci_etap),
                    "sefer_saatleri": saatleri_jsona_cevir(
                        hat2_kodu,
                        yon2,
                        gun,
                    ),
                    "sefer_saati_notu": sefer_saati_notunu_hazirla(
                        aktarma2_sira
                    ),
                },
                "bilgi": (
                    "Aktarmalı sefer saatlerinin birbirine uygunluğu "
                    "hesaplanmıyor."
                ),
            }
        )

    return {
        **ortak_cevap,
        "sonuc_turu": "tek_aktarma",
        "secenekler": secenekler,
    }


def harita_koordinatlarini_ekle(veri, satirlar):
    import math

    koordinatlar = {}

    for kod, ad, lat, lon in satirlar:
        try:
            lat, lon = float(lat), float(lon)
        except (ValueError, TypeError, OverflowError):
            continue

        if (
            math.isfinite(lat)
            and math.isfinite(lon)
            and -90 <= lat <= 90
            and -180 <= lon <= 180
            and (lat != 0 or lon != 0)
        ):
            koordinatlar[str(kod)] = (lat, lon)

    def ekle(nesne):
        if isinstance(nesne, dict):
            nokta = koordinatlar.get(
                str(nesne.get("durak_kodu", ""))
            )
            sonuc = {k: ekle(v) for k, v in nesne.items()}

            if nokta:
                sonuc.update(enlem=nokta[0], boylam=nokta[1])

            return sonuc

        if isinstance(nesne, list):
            return [ekle(v) for v in nesne]

        return nesne

    return ekle(veri)


def koordinattan_genis_durak_bul(
    cozum: dict,
    satirlar: list,
    yaricaplar: tuple[int, ...] = (1000, 1500, 2000),
    max_durak: int = 5,
) -> tuple[list[dict], int | None]:
    """İlk aramada durak bulunamazsa koordinat çevresinde daha geniş yarıçapta durak arar."""
    koord = (cozum or {}).get("adres_koordinati") or {}
    try:
        enlem = float(koord["enlem"])
        boylam = float(koord["boylam"])
    except (KeyError, TypeError, ValueError):
        return [], None

    gorulen: dict[str, dict] = {}
    for satir in satirlar:
        try:
            kod, ad, d_enlem, d_boylam = satir
            kod = str(kod).strip()
            d_enlem = float(d_enlem)
            d_boylam = float(d_boylam)
        except (TypeError, ValueError):
            continue

        if not kod or kod in gorulen:
            continue

        uzaklik = mesafe((enlem, boylam), (d_enlem, d_boylam))
        gorulen[kod] = {
            "durak_kodu": kod,
            "durak_adi": ad or "",
            "enlem": d_enlem,
            "boylam": d_boylam,
            "mesafe_metre": round(uzaklik, 1),
        }

    for yaricap in yaricaplar:
        bulunanlar = [d for d in gorulen.values() if d["mesafe_metre"] <= yaricap]
        if bulunanlar:
            bulunanlar.sort(key=lambda x: x["mesafe_metre"])
            return bulunanlar[:max_durak], yaricap

    return [], None


@app.post(
    "/rota/dogal-dil",
    tags=["Backend ve Rota"],
    summary="Doğal dildeki yolculuk isteğinden rota bul",
)
def dogal_dilden_rota(istek: DogalDilRotaIstegi):
    baslama = perf_counter()

    if not istek.soru.strip():
        raise HTTPException(
            status_code=422,
            detail="Soru boş olamaz.",
        )

    # Durak grubu ile tek durak veya yer seçimini karıştırma.
    for etiket, kodlar, tek_kod, yer_id, tur in (
        (
            "Başlangıç",
            istek.baslangic_durak_kodlari,
            istek.baslangic_durak_kodu,
            istek.baslangic_yer_id,
            istek.baslangic_turu,
        ),
        (
            "Hedef",
            istek.hedef_durak_kodlari,
            istek.hedef_durak_kodu,
            istek.hedef_yer_id,
            istek.hedef_turu,
        ),
    ):
        if kodlar is not None and (
            tek_kod is not None
            or yer_id is not None
            or tur == "adres"
        ):
            raise HTTPException(
                status_code=422,
                detail=(
                    f"{etiket}: Durak grubu, tek durak veya "
                    "yer/adres seçimiyle birlikte gönderilemez."
                ),
            )

    if (
        istek.baslangic_durak_kodlari is not None
        and istek.baslangic_koordinati is not None
    ):
        raise HTTPException(
            status_code=422,
            detail=(
                "Başlangıç durak grubu ile cihaz konumu "
                "birlikte gönderilemez."
            ),
        )

    # Önceden var olan tek durak/yer seçimi kontrolü.
    for kod, yer_id, tur in (
        (
            istek.baslangic_durak_kodu,
            istek.baslangic_yer_id,
            istek.baslangic_turu,
        ),
        (
            istek.hedef_durak_kodu,
            istek.hedef_yer_id,
            istek.hedef_turu,
        ),
    ):
        if kod is not None and (yer_id is not None or tur == "adres"):
            raise HTTPException(
                status_code=422,
                detail=(
                    "Durak kodu yer/adres seçimiyle "
                    "birlikte gönderilemez."
                ),
            )

    if istek.baslangic_koordinati is not None:
        if (
            istek.baslangic_yer_id is not None
            or istek.baslangic_turu == "durak"
            or istek.baslangic_durak_kodu is not None
        ):
            raise HTTPException(
                status_code=422,
                detail=(
                    "Başlangıç koordinatı, durak veya yer kimliği "
                    "seçimiyle birlikte gönderilemez."
                ),
            )

        hedef_metni = (istek.hedef_metni or "").strip()

        if not hedef_metni and istek.hedef_koordinati is None:
            raise HTTPException(
                status_code=422,
                detail="Cihaz konumuyla arama için hedef_metni gerekli.",
            )

        nokta = istek.baslangic_koordinati

        if nokta.enlem == 0 and nokta.boylam == 0:
            raise HTTPException(
                status_code=422,
                detail="Geçerli bir cihaz konumu gerekli.",
            )

        baslangic = {
            "anlasilan_yer": (
                "Haritadan seçilen başlangıç"
                if istek.baslangic_kaynagi == "harita"
                else "Konumum"
            ),
            "eslesme_sayisi": 1,
            "birden_fazla_eslesme": False,
            "konum_turu": "adres",
            "cozum_turu": "geocoding",
            "adres_koordinati": {
                "enlem": nokta.enlem,
                "boylam": nokta.boylam,
                "bulunan_adres": (
                    "Haritadan seçilen başlangıç noktası"
                    if istek.baslangic_kaynagi == "harita"
                    else "Cihazdan alınan başlangıç konumu"
                ),
                "kaynak": (
                    "harita_secimi"
                    if istek.baslangic_kaynagi == "harita"
                    else "cihaz_konumu"
                ),
                
                "dogruluk_metre": istek.baslangic_dogruluk_metre,
                "alan_geojson": None,
            },
            "durak_eslesmeleri": [],
            "ayni_adli_duraklar": [],
            "geocoding_hatasi": None,
        }

        bas_hata = None
        yerler = {"hedef": hedef_metni}

    else:
        if istek.baslangic_dogruluk_metre is not None:
            raise HTTPException(
                status_code=422,
                detail="Doğruluk bilgisi için başlangıç koordinatı gerekli.",
            )

        bas_metin = (istek.baslangic_metni or "").strip()
        hedef_metin = (istek.hedef_metni or "").strip()

        if istek.baslangic_metni is not None and not bas_metin:
            raise HTTPException(
                status_code=422,
                detail="Başlangıç metni boş olamaz.",
            )

        if istek.hedef_metni is not None and not hedef_metin:
            raise HTTPException(
                status_code=422,
                detail="Hedef metni boş olamaz.",
            )

        bas_gerekli = (
            not bas_metin
            and istek.baslangic_durak_kodu is None
            and istek.baslangic_durak_kodlari is None
        )
        hedef_gerekli = (
            not hedef_metin
            and istek.hedef_koordinati is None
            and istek.hedef_durak_kodu is None
            and istek.hedef_durak_kodlari is None
        )

        yerler = {}
        if bas_gerekli or hedef_gerekli:
            try:
                cozulen = adresleri_coz(istek.soru)
            except Exception as hata:
                kod = (
                    getattr(hata, "code", None)
                    or getattr(hata, "status_code", None)
                )

                raise HTTPException(
                    status_code=429 if str(kod) == "429" else 503,
                    detail="Adres çözümleme servisi şu an kullanılamıyor.",
                ) from hata

            if isinstance(cozulen, dict):
                yerler = dict(cozulen)

        if bas_metin:
            yerler["baslangic"] = bas_metin
        if hedef_metin:
            yerler["hedef"] = hedef_metin

        if istek.baslangic_durak_kodlari is not None:
            baslangic, bas_hata = durak_grubunu_coz(
                istek.baslangic_durak_kodlari
            )
        else:
            baslangic, bas_hata = konumu_coz(
                (
                    f"{istek.baslangic_durak_kodu} kodlu durak"
                    if istek.baslangic_durak_kodu
                    else yerler.get("baslangic")
                ),
                (
                    "durak"
                    if istek.baslangic_durak_kodu
                    else istek.baslangic_turu
                ),
                istek.baslangic_yer_id,
            )

    if istek.hedef_koordinati is not None:
        hedef_nokta = istek.hedef_koordinati

        if hedef_nokta.enlem == 0 and hedef_nokta.boylam == 0:
            raise HTTPException(
                status_code=422,
                detail="Geçerli bir hedef konumu gerekli.",
            )

        hedef = {
            "anlasilan_yer": "Haritadan seçilen hedef",
            "eslesme_sayisi": 1,
            "birden_fazla_eslesme": False,
            "konum_turu": "adres",
            "cozum_turu": "geocoding",
            "adres_koordinati": {
                "enlem": hedef_nokta.enlem,
                "boylam": hedef_nokta.boylam,
                "bulunan_adres": "Haritadan seçilen hedef konumu",
                "kaynak": "harita_secimi",
                "alan_geojson": None,
            },
            "durak_eslesmeleri": [],
            "ayni_adli_duraklar": [],
            "geocoding_hatasi": None,
        }
        hedef_hata = None

    elif istek.hedef_durak_kodlari is not None:
        hedef, hedef_hata = durak_grubunu_coz(
            istek.hedef_durak_kodlari
        )
    else:
        hedef, hedef_hata = konumu_coz(
            (
                f"{istek.hedef_durak_kodu} kodlu durak"
                if istek.hedef_durak_kodu
                else yerler.get("hedef")
            ),
            (
                "durak"
                if istek.hedef_durak_kodu
                else istek.hedef_turu
            ),
            istek.hedef_yer_id,
        )

    ortak = {
        "baslangic": baslangic,
        "hedef": hedef,
    }

    hatalar = [
        f"{etiket}: {hata}"
        for etiket, hata in (
            ("Başlangıç", bas_hata),
            ("Hedef", hedef_hata),
        )
        if hata
    ]

    def bitir(sonuc):
        return {
            **ortak,
            **sonuc,
            "hatalar": hatalar,
            "islem_suresi_ms": round(
                (perf_counter() - baslama) * 1000,
                3,
            ),
        }

    if hatalar:
        return bitir(
            {
                "basarili": False,
                "sonuc_turu": None,
                "secenekler": [],
            }
        )

    bk = {
        str(d["durak_kodu"])
        for d in baslangic["durak_eslesmeleri"]
    }

    hk = {
        str(d["durak_kodu"])
        for d in hedef["durak_eslesmeleri"]
    }

    if bk and bk == hk:
        tek = len(bk) == 1

        return bitir(
            {
                "basarili": tek,
                "sonuc_turu": (
                    "ayni_durak"
                    if tek
                    else "konum_secimi_gerekli"
                ),
                "secenekler": [],
                "mesaj": (
                    "Başlangıç ve hedef aynı durak."
                    if tek
                    else (
                        "Başlangıç ve hedef aynı durak adaylarıyla "
                        "eşleşti. Farklı konum belirt."
                    )
                ),
            }
        )

    satirlar, _ = _duraklari_yukle()

    bas = adaylari_bul(
        baslangic,
        satirlar,
        istek.yaricap_metre,
    )

    son = adaylari_bul(
        hedef,
        satirlar,
        istek.yaricap_metre,
    )

    bas_yaricap_notu = None
    son_yaricap_notu = None

    if not bas:
        bas, bas_yaricap = koordinattan_genis_durak_bul(baslangic, satirlar)
        if bas_yaricap:
            bas_yaricap_notu = (
                f"Başlangıç çevresinde ilk yarıçapta durak bulunamadığı için "
                f"{bas_yaricap} m çevresindeki duraklar arandı."
            )

    if not son:
        son, son_yaricap = koordinattan_genis_durak_bul(hedef, satirlar)
        if son_yaricap:
            son_yaricap_notu = (
                f"Hedef çevresinde ilk yarıçapta durak bulunamadığı için "
                f"{son_yaricap} m çevresindeki duraklar arandı."
            )

    from durak_secimi import binis_adaylarini_isaretle

    bas = binis_adaylarini_isaretle(baslangic, bas)

    for konum, adaylar in (
        (baslangic, bas),
        (hedef, son),
    ):
        if konum["cozum_turu"] == "geocoding":
            if (
                konum.get("adres_koordinati") or {}
            ).get("kaynak") == "cihaz_konumu":
                konum["arama_kapsami"] = (
                    f"Cihaz konumunun {istek.yaricap_metre:g} m "
                    "kuş uçuşu çevresindeki duraklar."
                )
                continue

            konum["arama_kapsami"] = (
                "Harita kaydının alan sınırları içindeki duraklar."
                if any(d.get("alan_icinde") for d in adaylar)
                else (
                    "Harita noktasının çevresindeki duraklar aranıyor. "
                    "Erişim mesafeleri kuş uçuşudur."
                )
            )

    bas_onceki = len(bas)
    son_onceki = len(son)

    bas = yakin_duraklari_genislet(bas, satirlar, max_mesafe=250)
    son = yakin_duraklari_genislet(son, satirlar, max_mesafe=250)

    bas_genisletildi = len(bas) > bas_onceki
    son_genisletildi = len(son) > son_onceki

    cevap = rota_bul(
        bas,
        son,
        istek.sonuc_limiti,
    )

    if not cevap["basarili"]:
        yeni_bas, bas_y = koordinattan_genis_durak_bul(
            baslangic, satirlar, yaricaplar=(1000, 1500), max_durak=10
        )
        yeni_son, son_y = koordinattan_genis_durak_bul(
            hedef, satirlar, yaricaplar=(1000, 1500), max_durak=10
        )
        if yeni_bas or yeni_son:
            bas = yeni_bas or bas
            son = yeni_son or son
            cevap = rota_bul(bas, son, istek.sonuc_limiti)
            if cevap["basarili"]:
                if bas_y and not bas_yaricap_notu:
                    bas_yaricap_notu = (
                        f"İlk yarıçapta uygun bağlantı bulunamadığı için başlangıçta "
                        f"{bas_y} m çevresindeki duraklar da arandı."
                    )
                if son_y and not son_yaricap_notu:
                    son_yaricap_notu = (
                        f"İlk yarıçapta uygun bağlantı bulunamadığı için hedefte "
                        f"{son_y} m çevresindeki duraklar da arandı."
                    )

    cevap = harita_koordinatlarini_ekle(
        cevap,
        satirlar,
    )

    genisletme_notu = None
    if bas_genisletildi and son_genisletildi:
        genisletme_notu = (
            "Tek durak eşleşmesi nedeniyle başlangıç ve hedef çevresindeki "
            "250 m içindeki yakın/karşı yön duraklar da değerlendirildi."
        )
    elif bas_genisletildi:
        genisletme_notu = (
            "Başlangıçta tek durak eşleşmesi olduğu için 250 m çevresindeki "
            "yakın/karşı yön duraklar da değerlendirildi."
        )
    elif son_genisletildi:
        genisletme_notu = (
            "Hedefte tek durak eşleşmesi olduğu için 250 m çevresindeki "
            "yakın/karşı yön duraklar da değerlendirildi."
        )

    notlar = [
        n
        for n in (bas_yaricap_notu, son_yaricap_notu, genisletme_notu)
        if n
    ]
    genisletme_notu = " ".join(notlar) if notlar else None

    return bitir(
        {
            **cevap,
            "baslangic_aday_sayisi": len(bas),
            "hedef_aday_sayisi": len(son),
            "baslangic_genisletildi": bas_genisletildi,
            "hedef_genisletildi": son_genisletildi,
            "genisletme_notu": genisletme_notu,
            "adaylar_kisitlandi": False,
        }
    )


def konumu_coz(yer, tercih="otomatik", yer_id=None):
    from konum_cozumu import konumu_coz_genel

    return konumu_coz_genel(
        yer,
        tercih,
        yer_id,
        _konumu_coz_onceki,
    )