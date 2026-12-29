from alembic import op

revision = "0003"
down_revision = "0002"


def upgrade() -> None:
    op.execute("""
        ALTER TABLE plants
            DROP CONSTRAINT plants_review_status_check,
            ADD CONSTRAINT plants_review_status_check
                CHECK (review_status IN ('demo', 'pending', 'sourced', 'approved'))
    """)
    op.execute("""
        INSERT INTO plant_trait_value_translations
            (trait_id, value_code, language_code, display_name)
        SELECT t.id, v.value_code, v.language_code, v.display_name
        FROM (
            VALUES
                ('leaf_shape', 'lanceolate', 'ar', 'رمحي'),
                ('leaf_shape', 'lanceolate', 'en', 'Lance-shaped'),
                ('leaf_shape', 'narrow', 'ar', 'ضيّق'),
                ('leaf_shape', 'narrow', 'en', 'Narrow'),
                ('leaf_shape', 'scale', 'ar', 'حرشفي'),
                ('leaf_shape', 'scale', 'en', 'Scale-like'),
                ('leaf_shape', 'needle', 'ar', 'إبري'),
                ('leaf_shape', 'needle', 'en', 'Needle-like'),
                ('leaf_shape', 'lobed', 'ar', 'مفصّص'),
                ('leaf_shape', 'lobed', 'en', 'Lobed'),
                ('leaf_shape', 'fan', 'ar', 'مروحي'),
                ('leaf_shape', 'fan', 'en', 'Fan-shaped'),
                ('leaf_color', 'grey_green', 'ar', 'أخضر رمادي'),
                ('leaf_color', 'grey_green', 'en', 'Grey-green'),
                ('leaf_color', 'blue_green', 'ar', 'أخضر مزرقّ'),
                ('leaf_color', 'blue_green', 'en', 'Blue-green'),
                ('flower_color', 'green', 'ar', 'أخضر'),
                ('flower_color', 'green', 'en', 'Green'),
                ('flower_color', 'pink', 'ar', 'وردي'),
                ('flower_color', 'pink', 'en', 'Pink')
        ) AS v (trait_name, value_code, language_code, display_name)
        JOIN plant_traits t ON t.trait_name = v.trait_name
        ON CONFLICT (trait_id, value_code, language_code) DO NOTHING
    """)
