
-- ==========================================
-- LAMINA DATABASE MIGRATION
-- 001 - Plant Translations
-- ==========================================

CREATE TABLE plant_translations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    plant_id UUID NOT NULL,

    language_code VARCHAR(5) NOT NULL,

    common_name VARCHAR(255) NOT NULL,
    description TEXT,
    native_habitat TEXT,
    toxicity_information TEXT,
    care_instructions TEXT,

    CONSTRAINT plant_translations_plant_fk
        FOREIGN KEY (plant_id)
        REFERENCES plants(id)
        ON DELETE CASCADE,

    CONSTRAINT plant_translations_language_check
        CHECK (language_code IN ('ar', 'en')),

    CONSTRAINT plant_translations_unique
        UNIQUE (plant_id, language_code)
);

CREATE INDEX idx_plant_translations_name
    ON plant_translations(common_name);