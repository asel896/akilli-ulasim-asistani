CREATE TABLE IF NOT EXISTS yerler (
    yer_id BIGSERIAL PRIMARY KEY,
    ad TEXT NOT NULL,
    tur TEXT NOT NULL,
    enlem DOUBLE PRECISION NOT NULL,
    boylam DOUBLE PRECISION NOT NULL,
    alan_geojson JSONB,
    kaynak TEXT NOT NULL,
    kaynak_kimligi TEXT NOT NULL,
    guncellendi TIMESTAMPTZ NOT NULL DEFAULT now(),

    UNIQUE (kaynak, kaynak_kimligi),

    CHECK (enlem BETWEEN -90 AND 90),
    CHECK (boylam BETWEEN -180 AND 180),
    CHECK (enlem <> 0 OR boylam <> 0)
);


CREATE TABLE IF NOT EXISTS yer_adlari (
    yer_id BIGINT NOT NULL
        REFERENCES yerler(yer_id) ON DELETE CASCADE,
    ad TEXT NOT NULL,

    PRIMARY KEY (yer_id, ad)
);

CREATE INDEX IF NOT EXISTS idx_yerler_tur ON yerler(tur);


CREATE TABLE IF NOT EXISTS yer_harita_kayitlari (
    yer_id BIGINT PRIMARY KEY
        REFERENCES yerler(yer_id) ON DELETE CASCADE,
    osm_turu TEXT NOT NULL
        CHECK (osm_turu IN ('node', 'way', 'relation')),
    osm_kimligi BIGINT NOT NULL CHECK (osm_kimligi > 0),
    bulunan_adres TEXT NOT NULL,
    alindi TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (osm_turu, osm_kimligi)
);