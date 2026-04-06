-- ============================================================
-- Migration 003: Add PostGIS support for geospatial data
-- Project: AsfaltoLibre - Public motorcycle routes database
-- ============================================================

-- Enable PostGIS extension for geospatial capabilities
CREATE EXTENSION IF NOT EXISTS postgis;

-- ============================================================
-- Add geospatial columns to segment table
-- ============================================================

-- Add start point as GEOGRAPHY (lat/lon in WGS84)
ALTER TABLE segment ADD COLUMN start_point_geo GEOGRAPHY(POINT, 4326);

-- Add end point as GEOGRAPHY (lat/lon in WGS84)
ALTER TABLE segment ADD COLUMN end_point_geo GEOGRAPHY(POINT, 4326);

-- Populate geospatial columns from existing decimal coordinates
UPDATE segment
SET start_point_geo = ST_SetSRID(ST_MakePoint(start_lon, start_lat), 4326)
WHERE start_lat IS NOT NULL AND start_lon IS NOT NULL;

UPDATE segment
SET end_point_geo = ST_SetSRID(ST_MakePoint(end_lon, end_lat), 4326)
WHERE end_lat IS NOT NULL AND end_lon IS NOT NULL;

-- ============================================================
-- Add geospatial column to point_of_interest table
-- ============================================================

ALTER TABLE point_of_interest ADD COLUMN location GEOGRAPHY(POINT, 4326);

-- Populate geospatial column from existing coordinates
UPDATE point_of_interest
SET location = ST_SetSRID(ST_MakePoint(lon, lat), 4326)
WHERE lat IS NOT NULL AND lon IS NOT NULL;

-- ============================================================
-- Create spatial indexes for performance
-- ============================================================

-- Index for segment start points
CREATE INDEX idx_segment_start_geo ON segment USING gist(start_point_geo);

-- Index for segment end points
CREATE INDEX idx_segment_end_geo ON segment USING gist(end_point_geo);

-- Index for POI locations
CREATE INDEX idx_poi_location ON point_of_interest USING gist(location);

-- ============================================================
-- Optional: Add constraints to ensure coordinates are valid
-- ============================================================

-- Ensure start_point_geo is within valid lat/lon ranges (optional, PostGIS handles this)
-- ALTER TABLE segment ADD CONSTRAINT chk_start_point_geo CHECK (ST_Y(start_point_geo) BETWEEN -90 AND 90 AND ST_X(start_point_geo) BETWEEN -180 AND 180);

-- ============================================================
-- Example functions using PostGIS (optional additions)
-- ============================================================

-- Function to calculate distance between two points in meters
CREATE OR REPLACE FUNCTION calculate_distance(point1 GEOGRAPHY, point2 GEOGRAPHY)
RETURNS FLOAT AS $$
BEGIN
    RETURN ST_Distance(point1, point2);
END;
$$ LANGUAGE plpgsql;

-- Function to find segments within a certain distance from a point (in meters)
CREATE OR REPLACE FUNCTION find_nearby_segments(target_lat FLOAT, target_lon FLOAT, max_distance_meters FLOAT DEFAULT 1000)
RETURNS TABLE(segment_id UUID, segment_name VARCHAR, distance_meters FLOAT) AS $$
BEGIN
    RETURN QUERY
    SELECT s.id, s.name, ST_Distance(s.start_point_geo, ST_SetSRID(ST_MakePoint(target_lon, target_lat), 4326))::FLOAT
    FROM segment s
    WHERE ST_DWithin(s.start_point_geo, ST_SetSRID(ST_MakePoint(target_lon, target_lat), 4326), max_distance_meters)
    ORDER BY ST_Distance(s.start_point_geo, ST_SetSRID(ST_MakePoint(target_lon, target_lat), 4326));
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- Notes:
-- - SRID 4326 is WGS84 (standard GPS coordinates)
-- - Keep original DECIMAL columns for backward compatibility if needed
-- - You can drop DECIMAL columns later if PostGIS columns are sufficient
-- - Test with: SELECT ST_AsText(start_point_geo) FROM segment LIMIT 1;
-- ============================================================