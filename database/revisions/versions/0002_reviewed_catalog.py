from alembic import op

revision = "0002"
down_revision = "0001"


def upgrade() -> None:
    op.execute("""
        ALTER TABLE plants
            ADD COLUMN review_status VARCHAR(20) NOT NULL DEFAULT 'demo',
            ADD COLUMN reviewed_by VARCHAR(255),
            ADD COLUMN reviewed_on DATE,
            ADD CONSTRAINT plants_review_status_check
                CHECK (review_status IN ('demo', 'pending', 'approved')),
            ADD CONSTRAINT plants_approval_check
                CHECK (
                    review_status <> 'approved'
                    OR (reviewed_by IS NOT NULL AND reviewed_on IS NOT NULL)
                )
    """)
    op.execute("ALTER TABLE plants ALTER COLUMN review_status SET DEFAULT 'pending'")

    op.execute("""
        CREATE TABLE plant_sources (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            plant_id UUID NOT NULL REFERENCES plants(id) ON DELETE CASCADE,
            fact VARCHAR(50) NOT NULL,
            title TEXT NOT NULL,
            url TEXT NOT NULL,

            CONSTRAINT plant_sources_fact_check
                CHECK (fact IN (
                    'common_name', 'family', 'description', 'native_habitat',
                    'toxicity_information', 'care_instructions',
                    'plant_type', 'leaf_shape', 'leaf_color', 'flower_color'
                )),
            CONSTRAINT plant_sources_url_check CHECK (url ~ '^https?://'),
            CONSTRAINT plant_sources_unique UNIQUE (plant_id, fact, url)
        )
    """)

    op.execute("""
        ALTER TABLE plant_images
            ADD COLUMN photographer VARCHAR(255),
            ADD COLUMN license VARCHAR(50),
            ADD COLUMN source_url TEXT,
            ADD CONSTRAINT plant_images_source_url_check CHECK (source_url ~ '^https?://')
    """)

    op.execute(r"""
        CREATE FUNCTION normalize_name(value TEXT) RETURNS TEXT
        LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
        AS $$
            SELECT lower(translate(
                value,
                E'\u0622\u0623\u0625\u0671\u0649\u0626\u0624\u0629'
                    || E'\u0640\u064B\u064C\u064D\u064E\u064F\u0650\u0651\u0652\u0653\u0654\u0655\u0670',
                E'\u0627\u0627\u0627\u0627\u064A\u064A\u0648\u0647'
            ))
        $$
    """)

    op.execute("""
        INSERT INTO plant_traits (trait_name, description)
        VALUES
            ('leaf_color', 'Color of the plant leaves'),
            ('flower_color', 'Color of the plant flowers'),
            ('leaf_shape', 'Shape of the plant leaves'),
            ('plant_type', 'General type of the plant')
        ON CONFLICT (trait_name) DO NOTHING
    """)
    op.execute("""
        INSERT INTO plant_trait_value_translations
            (trait_id, value_code, language_code, display_name)
        SELECT t.id, v.value_code, v.language_code, v.display_name
        FROM (
            VALUES
                ('flower_color', 'purple', 'ar', 'بنفسجي'),
                ('flower_color', 'purple', 'en', 'Purple'),
                ('plant_type', 'herb', 'ar', 'عشبة'),
                ('plant_type', 'herb', 'en', 'Herb'),
                ('plant_type', 'grass', 'ar', 'نبات نجيلي'),
                ('plant_type', 'grass', 'en', 'Grass'),
                ('plant_type', 'palm', 'ar', 'نخلة'),
                ('plant_type', 'palm', 'en', 'Palm')
        ) AS v (trait_name, value_code, language_code, display_name)
        JOIN plant_traits t ON t.trait_name = v.trait_name
        ON CONFLICT (trait_id, value_code, language_code) DO NOTHING
    """)
