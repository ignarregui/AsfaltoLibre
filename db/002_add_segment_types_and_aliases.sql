-- ============================================================
-- Migration 002: Add segment types many-to-many and zone aliases
-- Project: AsfaltoLibre - Public motorcycle routes database
-- ============================================================

-- Enable fuzzy string matching (if not already enabled)
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- ============================================================
-- TABLE: segment_type_enum
-- Available segment types that can be assigned to segments
-- ============================================================
CREATE TABLE IF NOT EXISTS segment_type_enum (
    id          SMALLINT        PRIMARY KEY,
    name        VARCHAR(30)     NOT NULL UNIQUE
);

-- Populate with initial types (only if not exists)
INSERT INTO segment_type_enum (id, name) VALUES
    (1, 'Montaña'),
    (2, 'Costa'),
    (3, 'Urbano'),
    (4, 'Pueblo')
ON CONFLICT (id) DO NOTHING;

-- ============================================================
-- TABLE: segment_segment_types
-- Junction table: many-to-many relationship between segments and types
-- ============================================================
CREATE TABLE IF NOT EXISTS segment_segment_types (
    segment_id      UUID        NOT NULL REFERENCES segment(id) ON DELETE CASCADE,
    segment_type_id SMALLINT    NOT NULL REFERENCES segment_type_enum(id),
    PRIMARY KEY (segment_id, segment_type_id)
);

-- ============================================================
-- TABLE: zone_aliases
-- Maps user-submitted zone names to actual zones
-- ============================================================
CREATE TABLE IF NOT EXISTS zone_aliases (
    id                  UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    zone_id             UUID            NOT NULL REFERENCES zone(id) ON DELETE CASCADE,
    alias_name          VARCHAR(150)    NOT NULL UNIQUE,
    match_confidence    SMALLINT        DEFAULT 100 CHECK (match_confidence BETWEEN 0 AND 100),
    created_at          TIMESTAMP       NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMP       NOT NULL DEFAULT NOW()
);

-- ============================================================
-- INDEXES (only create if not exist)
-- ============================================================

-- Segment types: lookup by segment and type
CREATE INDEX IF NOT EXISTS idx_segment_types_segment ON segment_segment_types(segment_id);
CREATE INDEX IF NOT EXISTS idx_segment_types_type    ON segment_segment_types(segment_type_id);

-- Zone aliases: fast lookup for user input
CREATE INDEX IF NOT EXISTS idx_zone_aliases_exact   ON zone_aliases(alias_name);
CREATE INDEX IF NOT EXISTS idx_zone_aliases_zone    ON zone_aliases(zone_id);

-- Zone name: fuzzy search with trigram (if not exists)
CREATE INDEX IF NOT EXISTS idx_zone_name_trgm       ON zone USING gist(name gist_trgm_ops);

-- ============================================================
-- FUNCTIONS
-- ============================================================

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

-- ============================================================
-- TRIGGERS (only create if not exist)
-- ============================================================

-- Trigger for zone_aliases updated_at
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_zone_aliases_updated_at') THEN
        CREATE TRIGGER trg_zone_aliases_updated_at
            BEFORE UPDATE ON zone_aliases
            FOR EACH ROW EXECUTE FUNCTION update_updated_at();
    END IF;
END $$;