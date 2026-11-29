
-- ==========================================
-- LAMINA DATABASE MIGRATION
-- 003 - Plant Trait Value Translations
-- ==========================================

CREATE TABLE plant_trait_value_translations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    trait_id INTEGER NOT NULL,
    value_code VARCHAR(150) NOT NULL,
    language_code VARCHAR(5) NOT NULL,
    display_name VARCHAR(150) NOT NULL,

    CONSTRAINT trait_value_translations_trait_fk
        FOREIGN KEY (trait_id)
        REFERENCES plant_traits(id)
        ON DELETE CASCADE,

    CONSTRAINT trait_value_translations_language_check
        CHECK (language_code IN ('ar', 'en')),

    CONSTRAINT trait_value_translations_unique
        UNIQUE (trait_id, value_code, language_code)
);