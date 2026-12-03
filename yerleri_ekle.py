from db import baglanti_ac

# (kimlik, ad, tur, enlem, boylam, [alternatif_adlar])
ONEMLI_YERLER = [
    # AVM ve Merkezler
    ("malatya-park", "Malatya Park AVM", "avm", 38.3489, 38.2886, ["MalatyaPark", "Malatya Park", "Park AVM"]),
    ("sire-pazari", "Şire Pazarı", "pazar", 38.3522, 38.3106, ["Kayısı Pazarı", "Malatya Kayısı Pazarı"]),

    # Üniversiteler ve Fakülteler
    ("inonu-uni", "İnönü Üniversitesi", "universite", 38.3318, 38.4385, ["İnönü Üni", "İnönü Üniversitesi Merkez Kampüsü", "Kampüs"]),
    ("mtu-battalgazi", "Malatya Turgut Özal Üniversitesi Battalgazi Yerleşkesi", "universite", 38.4265, 38.3665, ["MTÜ Battalgazi", "Turgut Özal Üniversitesi"]),
    ("mtu-yesilyurt", "Malatya Turgut Özal Üniversitesi Yeşilyurt Yerleşkesi", "universite", 38.3312, 38.2485, ["MTÜ Yeşilyurt", "Turgut Özal Üniversitesi Yeşilyurt"]),
    ("inonu-dis", "İnönü Üniversitesi Diş Hekimliği Fakültesi", "fakulte", 38.3324, 38.4368, ["Diş Hekimliği Fakültesi"]),
    ("inonu-ilahiyat", "İnönü Üniversitesi İlahiyat Fakültesi", "fakulte", 38.3309, 38.4401, ["İlahiyat Fakültesi"]),
    ("inonu-muhendislik", "İnönü Üniversitesi Mühendislik Fakültesi", "fakulte", 38.3335, 38.4420, ["Mühendislik Fakültesi"]),
    ("inonu-egitim", "İnönü Üniversitesi Eğitim Fakültesi", "fakulte", 38.3315, 38.4435, ["Eğitim Fakültesi"]),
    ("inonu-hukuk", "İnönü Üniversitesi Hukuk Fakültesi", "fakulte", 38.3298, 38.4415, ["Hukuk Fakültesi"]),
    ("inonu-besyo", "İnönü Üniversitesi Spor Bilimleri Fakültesi", "fakulte", 38.3285, 38.4450, ["BESYO", "Spor Kompleksi"]),
    ("inonu-teknokent", "Malatya Teknokent", "universite_binasi", 38.3260, 38.4485, ["Teknokent", "İnönü Teknokent"]),

    # Hastaneler
    ("totm", "Turgut Özal Tıp Merkezi", "hastane", 38.3338, 38.4316, ["Turgut Özal Hastanesi", "Üniversite Hastanesi", "Araştırma Hastanesi", "İnönü Üniversitesi Hastanesi"]),
    ("meah", "Malatya Eğitim ve Araştırma Hastanesi", "hastane", 38.3485, 38.2810, ["Eğitim Araştırma Hastanesi", "Devlet Hastanesi", "Araştırma Hastanesi", "Malatya Devlet Hastanesi"]),
    ("battalgazi-dh", "Battalgazi Devlet Hastanesi", "hastane", 38.3618, 38.3285, ["Battalgazi Hastanesi", "Devlet Hastanesi"]),
    ("dis-hastanesi", "Malatya Ağız ve Diş Sağlığı Hastanesi", "hastane", 38.3472, 38.2835, ["Diş Hastanesi"]),
    ("gozde-akademi", "Özel Gözde Akademi Hastanesi", "hastane", 38.3498, 38.2995, ["Gözde Hastanesi", "Gözde Akademi"]),
    ("park-hospital", "Özel Malatya Park Hospital", "hastane", 38.3465, 38.2950, ["Park Hospital"]),

    # Ulaşım
    ("masti", "MAŞTİ Otogar", "otogar", 38.3462, 38.2598, ["MAŞTİ", "Otogar", "Malatya Otogarı", "Şehirlerarası Otobüs Terminali"]),
    ("tren-gari", "Malatya Tren Garı", "gar", 38.3596, 38.2948, ["Tren Garı", "TCDD Gar", "İstasyon"]),

    # Resmi Kurumlar ve Sosyal Tesisler
    ("buyuksehir", "Malatya Büyükşehir Belediyesi", "resmi_kurum", 38.3488, 38.2925, ["Büyükşehir Belediyesi", "Belediye"]),
    ("valilik", "Malatya Valiliği", "resmi_kurum", 38.3496, 38.3095, ["Valilik", "Hükümet Konağı"]),
    ("adliye", "Malatya Adliyesi", "resmi_kurum", 38.3478, 38.2772, ["Adliye", "Adalet Sarayı"]),
    ("nikah-sarayi", "Nikah Sarayı", "resmi_kurum", 38.3367, 38.2763, ["Malatya Nikah Sarayı"]),

    # Parklar, Stadyum ve Gezi Yerleri
    ("yeni-stadyum", "Yeni Malatya Stadyumu", "stadyum", 38.3358, 38.4215, ["Malatya Stadyumu", "Stadyum", "Malatya Arena"]),
    ("kernek", "Kernek Şelalesi ve Parkı", "park", 38.3422, 38.3168, ["Kernek", "Kernek Parkı", "Kernek Meydanı"]),
    ("sumer-park", "Sümer Park", "park", 38.3532, 38.2942, ["Sümerpark"]),
    ("hurriyet-parki", "Hürriyet Parkı", "park", 38.3455, 38.3112, ["Hürriyet Parkı"]),
    ("abdullah-gul-parki", "Abdullah Gül Parkı", "park", 38.3410, 38.2965, ["Abdullah Gül Parkı"]),
    ("orduzu-pinarbasi", "Orduzu Pınarbaşı", "park", 38.3625, 38.3740, ["Pınarbaşı", "Orduzu"]),
    ("mismis-park", "Mişmiş Park Fuar Alanı", "gezi_yeri", 38.3612, 38.3635, ["Fuar Alanı", "Mişmiş Park"]),
    ("arslantepe", "Arslantepe Höyüğü", "tarihi_yer", 38.3818, 38.3612, ["Arslantepe"]),
    ("malatya-muzesi", "Malatya Müzesi", "muze", 38.3448, 38.3135, ["Arkeoloji Müzesi"]),

    # Yurtlar
    ("battalgazi-yurt", "Battalgazi Erkek Öğrenci Yurdu", "yurt", 38.3535, 38.3955, ["Battalgazi Yurdu", "KYK Battalgazi"]),
    ("esref-bitlis-yurt", "Eşref Bitlis Kız Öğrenci Yurdu", "yurt", 38.3352, 38.4295, ["Eşref Bitlis Yurdu", "KYK Eşref Bitlis"]),
]


def yukle():
    with baglanti_ac() as conn:
        with conn.cursor() as cur:
            for kimlik, ad, tur, lat, lon, diger_adlar in ONEMLI_YERLER:
                cur.execute(
                    """
                    INSERT INTO yerler (ad, tur, enlem, boylam, kaynak, kaynak_kimligi)
                    VALUES (%s, %s, %s, %s, 'manuel', %s)
                    ON CONFLICT (kaynak, kaynak_kimligi) DO UPDATE SET
                        ad = EXCLUDED.ad,
                        tur = EXCLUDED.tur,
                        enlem = EXCLUDED.enlem,
                        boylam = EXCLUDED.boylam,
                        guncellendi = now()
                    RETURNING yer_id
                    """,
                    (ad, tur, lat, lon, kimlik),
                )
                yer_id = cur.fetchone()[0]
                cur.execute("DELETE FROM yer_adlari WHERE yer_id = %s", (yer_id,))
                if diger_adlar:
                    cur.executemany(
                        "INSERT INTO yer_adlari (yer_id, ad) VALUES (%s, %s) ON CONFLICT DO NOTHING",
                        [(yer_id, a) for a in diger_adlar],
                    )
        conn.commit()
    print(f"Tamamlandı! {len(ONEMLI_YERLER)} önemli yer ve alternatif adları eklendi.")


if __name__ == "__main__":
    yukle()