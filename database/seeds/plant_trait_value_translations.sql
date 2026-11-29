
-- ==========================================
-- LAMINA PLANT TRAIT VALUE TRANSLATIONS
-- Arabic and English Labels
-- ==========================================

INSERT INTO plant_trait_value_translations (
    trait_id,
    value_code,
    language_code,
    display_name
)
SELECT
    t.id,
    v.value_code,
    v.language_code,
    v.display_name
FROM (
    VALUES
        ('leaf_color', 'green', 'ar', 'أخضر'),
        ('leaf_color', 'green', 'en', 'Green'),

        ('flower_color', 'white', 'ar', 'أبيض'),
        ('flower_color', 'white', 'en', 'White'),

        ('flower_color', 'yellow', 'ar', 'أصفر'),
        ('flower_color', 'yellow', 'en', 'Yellow'),

        ('leaf_shape', 'oval', 'ar', 'بيضاوي'),
        ('leaf_shape', 'oval', 'en', 'Oval'),

        ('leaf_shape', 'compound', 'ar', 'مركّب'),
        ('leaf_shape', 'compound', 'en', 'Compound'),

        ('plant_type', 'tree', 'ar', 'شجرة'),
        ('plant_type', 'tree', 'en', 'Tree'),

        ('plant_type', 'shrub', 'ar', 'شجيرة'),
        ('plant_type', 'shrub', 'en', 'Shrub')
) AS v (
    trait_name,
    value_code,
    language_code,
    display_name
)
JOIN plant_traits t
    ON t.trait_name = v.trait_name

ON CONFLICT (trait_id, value_code, language_code)
DO UPDATE SET
    display_name = EXCLUDED.display_name;