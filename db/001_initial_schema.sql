-- ============================================================
-- Migration 001: Initial schema
-- Project: AsfaltoLibre - Public motorcycle routes database
-- ============================================================

-- Enable UUID generation
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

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
-- TABLE: segment
-- Minimum unit of information: a concrete road stretch
-- ============================================================
CREATE TABLE segment (
    id                      UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    name                    VARCHAR(150)    NOT NULL,
    zone_id                 UUID            NOT NULL REFERENCES zone(id) ON DELETE CASCADE,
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
    status                  VARCHAR(20)     NOT NULL DEFAULT 'pending'
                                            CHECK (status IN ('pending', 'validated', 'rejected')),
    created_at              TIMESTAMP       NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMP       NOT NULL DEFAULT NOW()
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

-- Attach trigger to tables that have updated_at
CREATE TRIGGER trg_zone_updated_at
    BEFORE UPDATE ON zone
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_segment_updated_at
    BEFORE UPDATE ON segment
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();