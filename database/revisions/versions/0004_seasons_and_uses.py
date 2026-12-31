from alembic import op

revision = "0004"
down_revision = "0003"


def upgrade() -> None:
    add_uses_and_seasons()
    allow_new_source_facts()
    add_habitat_trait()


def add_uses_and_seasons() -> None:
    op.execute("ALTER TABLE plant_translations ADD COLUMN uses TEXT")

    op.execute("""
        CREATE TABLE plant_seasons (
            id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
            plant_id UUID NOT NULL REFERENCES plants(id) ON DELETE CASCADE,
            kind VARCHAR(20) NOT NULL,
            place_ar VARCHAR(100) NOT NULL,
            place_en VARCHAR(100) NOT NULL,
            months SMALLINT[] NOT NULL,

            CONSTRAINT plant_seasons_kind_check CHECK (kind IN ('flowering', 'planting')),
            CONSTRAINT plant_seasons_months_check
                CHECK (
                    cardinality(months) > 0
                    AND months <@ ARRAY[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]::SMALLINT[]
                ),
            CONSTRAINT plant_seasons_unique UNIQUE (plant_id, kind, place_en)
        )
    """)


def allow_new_source_facts() -> None:
    op.execute("""
        ALTER TABLE plant_sources
            DROP CONSTRAINT plant_sources_fact_check,
            ADD CONSTRAINT plant_sources_fact_check
                CHECK (fact IN (
                    'common_name', 'family', 'description', 'native_habitat',
                    'toxicity_information', 'care_instructions', 'uses',
                    'plant_type', 'leaf_shape', 'leaf_color', 'flower_color',
                    'habitat', 'seasons'
                ))
    """)


def add_habitat_trait() -> None:
    op.execute("""
        INSERT INTO plant_traits (trait_name, description)
        VALUES ('habitat', 'Landscapes where the plant grows')
        ON CONFLICT (trait_name) DO NOTHING
    """)
    op.execute("""
        INSERT INTO plant_trait_translations (trait_id, language_code, display_name)
        SELECT t.id, v.language_code, v.display_name
        FROM (VALUES ('ar', 'البيئة'), ('en', 'Landscape')) AS v (language_code, display_name)
        JOIN plant_traits t ON t.trait_name = 'habitat'
        ON CONFLICT (trait_id, language_code) DO NOTHING
    """)
    op.execute("""
        INSERT INTO plant_trait_value_translations
            (trait_id, value_code, language_code, display_name)
        SELECT t.id, v.value_code, v.language_code, v.display_name
        FROM (
            VALUES
                ('habitat', 'mountains', 'ar', 'الجبال'),
                ('habitat', 'mountains', 'en', 'Mountains'),
                ('habitat', 'valleys', 'ar', 'الأودية'),
                ('habitat', 'valleys', 'en', 'Valleys'),
                ('habitat', 'sands', 'ar', 'الرمال'),
                ('habitat', 'sands', 'en', 'Sands'),
                ('habitat', 'plains', 'ar', 'السهول والروضات'),
                ('habitat', 'plains', 'en', 'Plains and meadows'),
                ('habitat', 'coasts', 'ar', 'السواحل والسبخات'),
                ('habitat', 'coasts', 'en', 'Coasts and salt flats'),
                ('flower_color', 'red', 'ar', 'أحمر'),
                ('flower_color', 'red', 'en', 'Red')
        ) AS v (trait_name, value_code, language_code, display_name)
        JOIN plant_traits t ON t.trait_name = v.trait_name
        ON CONFLICT (trait_id, value_code, language_code) DO NOTHING
    """)
