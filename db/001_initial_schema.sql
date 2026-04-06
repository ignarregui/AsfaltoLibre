-- ============================================================
-- Migration 001: Initial schema
-- Project: AsfaltoLibre - Public motorcycle routes database
-- ============================================================

-- Enable UUID generation
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- Enable fuzzy string matching
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- ============================================================
-- TABLE: zone
-- Geographic areas that group segments
-- ============================================================
CREATE TABLE zone (
    id              UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    name            VARCHAR(100)    NOT NULL,
    region          VARCHAR(100)    NOT NULL,
    country         VARCHAR(50)     NOT NULL DEFAULT 'Spain',
    description     TEXT,
    created_at      TIMESTAMP       NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP       NOT NULL DEFAULT NOW()
);

-- ============================================================
-- TABLE: segment_type_enum
-- Available segment types that can be assigned to segments
-- ============================================================
CREATE TABLE segment_type_enum (
    id          SMALLINT        PRIMARY KEY,
    name        VARCHAR(30)     NOT NULL UNIQUE
);

-- Populate with initial types
INSERT INTO segment_type_enum (id, name) VALUES
    (1, 'Montaña'),
    (2, 'Costa'),
    (3, 'Urbano'),
    (4, 'Pueblo');

-- ============================================================
-- TABLE: segment
-- Minimum unit of information: a limited road stretch
-- ============================================================
CREATE TABLE segment (
    id                      UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    name                    VARCHAR(150)    NOT NULL,
    zone_id                 UUID            REFERENCES zone(id) ON DELETE SET NULL,
    road_code               VARCHAR(30),                        -- e.g. M-506, N-110
    start_point             VARCHAR(100)    NOT NULL,           -- town or reference
    end_point               VARCHAR(100)    NOT NULL,
    start_lat               DECIMAL(9,6),
    start_lon               DECIMAL(9,6),
    end_lat                 DECIMAL(9,6),
    end_lon                 DECIMAL(9,6),
    start_km                DECIMAL(9,6),
    end_km                  DECIMAL(9,6),
    distance_km             DECIMAL(5,2),
    surface_type            VARCHAR(30)     CHECK (surface_type IN ('asphalt', 'gravel', 'mixed')),
    surface_condition       VARCHAR(30)     CHECK (surface_condition IN ('good', 'regular', 'poor')),
    difficulty              SMALLINT        CHECK (difficulty BETWEEN 1 AND 5),
    traffic_level           VARCHAR(20)     CHECK (traffic_level IN ('low', 'medium', 'high')),
    recommended_seasons     VARCHAR(50),                        -- e.g. 'spring,autumn'
    description             TEXT,                               -- free text, key for LLM
    contributor             VARCHAR(100),
    data_source             VARCHAR(20)     NOT NULL DEFAULT 'formulario'
                                            CHECK (data_source IN ('formulario', 'scrapper', 'otro')),
    status                  VARCHAR(20)     NOT NULL DEFAULT 'pending'
                                            CHECK (status IN ('pending', 'validated', 'rejected')),
    created_at              TIMESTAMP       NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMP       NOT NULL DEFAULT NOW()
);

-- ============================================================
-- TABLE: segment_segment_types
-- Junction table: many-to-many relationship between segments and types
-- ============================================================
CREATE TABLE segment_segment_types (
    segment_id      UUID        NOT NULL REFERENCES segment(id) ON DELETE CASCADE,
    segment_type_id SMALLINT    NOT NULL REFERENCES segment_type_enum(id),
    PRIMARY KEY (segment_id, segment_type_id)
);

-- ============================================================
-- TABLE: zone_aliases
-- Maps user-submitted zone names to actual zones
-- ============================================================
CREATE TABLE zone_aliases (
    id                  UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    zone_id             UUID            NOT NULL REFERENCES zone(id) ON DELETE CASCADE,
    alias_name          VARCHAR(150)    NOT NULL UNIQUE,
    match_confidence    SMALLINT        DEFAULT 100 CHECK (match_confidence BETWEEN 0 AND 100),
    created_at          TIMESTAMP       NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMP       NOT NULL DEFAULT NOW()
);

-- ============================================================
-- TABLE: point_of_interest
-- Notable spots linked to a segment
-- ============================================================
CREATE TABLE point_of_interest (
    id              UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    segment_id      UUID            NOT NULL REFERENCES segment(id) ON DELETE CASCADE,
    name            VARCHAR(150)    NOT NULL,
    type            VARCHAR(50)     CHECK (type IN ('viewpoint', 'gas', 'restaurant', 'rest', 'workshop', 'other')),
    description     TEXT,
    lat             DECIMAL(9,6),
    lon             DECIMAL(9,6),
    created_at      TIMESTAMP       NOT NULL DEFAULT NOW()
);

-- ============================================================
-- TABLE: rating
-- Community ratings per segment
-- ============================================================
CREATE TABLE rating (
    id              UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    segment_id      UUID            NOT NULL REFERENCES segment(id) ON DELETE CASCADE,
    contributor     VARCHAR(100),
    score           SMALLINT        NOT NULL CHECK (score BETWEEN 1 AND 5),
    comment         TEXT,
    created_at      TIMESTAMP       NOT NULL DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================

-- Segments: most common filters
CREATE INDEX idx_segment_status       ON segment(status);
CREATE INDEX idx_segment_road_code    ON segment(road_code);
CREATE INDEX idx_segment_difficulty   ON segment(difficulty);
CREATE INDEX idx_segment_zone         ON segment(zone_id);

-- Segment types: lookup by segment and type
CREATE INDEX idx_segment_types_segment ON segment_segment_types(segment_id);
CREATE INDEX idx_segment_types_type    ON segment_segment_types(segment_type_id);

-- Zone aliases: fast lookup for user input
CREATE INDEX idx_zone_aliases_exact   ON zone_aliases(alias_name);
CREATE INDEX idx_zone_aliases_zone    ON zone_aliases(zone_id);

-- Zone name: fuzzy search with trigram
CREATE INDEX idx_zone_name_trgm       ON zone USING gist(name gist_trgm_ops);

-- POIs: lookup by segment
CREATE INDEX idx_poi_segment          ON point_of_interest(segment_id);

-- Ratings: lookup by segment
CREATE INDEX idx_rating_segment       ON rating(segment_id);

-- ============================================================
-- FUNCTION: auto-update updated_at on row change
-- ============================================================
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- FUNCTION: find_zone_by_user_input
-- Fuzzy match user text to actual zone with priority:
-- 1. Exact match in aliases
-- 2. Similar zone name (similarity > 0.6)
-- 3. Similar alias name (similarity > 0.6)
-- ============================================================
CREATE OR REPLACE FUNCTION find_zone_by_user_input(search_text VARCHAR)
RETURNS TABLE(zone_id UUID, match_type VARCHAR, similarity_score FLOAT) AS $$
BEGIN
    -- 1. Try exact alias match (case insensitive)
    RETURN QUERY
    SELECT za.zone_id, 'exact_alias'::VARCHAR, 1.0::FLOAT
    FROM zone_aliases za
    WHERE LOWER(za.alias_name) = LOWER(search_text)
    LIMIT 1;

    -- If no exact match, try fuzzy matching
    IF NOT FOUND THEN
        RETURN QUERY
        -- 2. Match against zone names
        SELECT z.id, 'fuzzy_zone'::VARCHAR, SIMILARITY(z.name, search_text)::FLOAT
        FROM zone z
        WHERE SIMILARITY(z.name, search_text) > 0.6
        ORDER BY SIMILARITY(z.name, search_text) DESC
        LIMIT 1;
    END IF;

    -- 3. If still nothing, try aliases
    IF NOT FOUND THEN
        RETURN QUERY
        SELECT za.zone_id, 'fuzzy_alias'::VARCHAR, SIMILARITY(za.alias_name, search_text)::FLOAT
        FROM zone_aliases za
        WHERE SIMILARITY(za.alias_name, search_text) > 0.6
        ORDER BY SIMILARITY(za.alias_name, search_text) DESC
        LIMIT 1;
    END IF;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- FUNCTION: get_zone_suggestions
-- Return top suggestions prioritizing aliases (proven patterns by users)
-- then fallback to actual zone names if needed
-- ============================================================
CREATE OR REPLACE FUNCTION get_zone_suggestions(search_text VARCHAR, limit_results INT DEFAULT 5)
RETURNS TABLE(zone_id UUID, zone_name VARCHAR, similarity_score FLOAT, is_alias BOOLEAN) AS $$
BEGIN
    RETURN QUERY
    -- 1. Aliases first (proven user patterns)
    SELECT za.zone_id, za.alias_name, SIMILARITY(za.alias_name, search_text)::FLOAT, TRUE
    FROM zone_aliases za
    WHERE SIMILARITY(za.alias_name, search_text) > 0.3
    UNION ALL
    -- 2. Then actual zone names (fallback)
    SELECT z.id, z.name, SIMILARITY(z.name, search_text)::FLOAT, FALSE
    FROM zone z
    WHERE SIMILARITY(z.name, search_text) > 0.3
    ORDER BY is_alias DESC, similarity_score DESC  -- Aliases first, then by similarity
    LIMIT limit_results;
END;
$$ LANGUAGE plpgsql;

-- Attach trigger to tables that have updated_at
CREATE TRIGGER trg_zone_updated_at
    BEFORE UPDATE ON zone
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_segment_updated_at
    BEFORE UPDATE ON segment
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_zone_aliases_updated_at
    BEFORE UPDATE ON zone_aliases
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();