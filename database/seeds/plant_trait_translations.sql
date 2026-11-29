
-- ==========================================
-- LAMINA PLANT TRAIT TRANSLATIONS
-- Arabic and English Labels
-- ==========================================

INSERT INTO plant_trait_translations (
    trait_id,
    language_code,
    display_name
)
SELECT
    t.id,
    translations.language_code,
    translations.display_name
FROM (
    VALUES
        ('leaf_color', 'ar', 'لون الأوراق'),
        ('leaf_color', 'en', 'Leaf Color'),

        ('flower_color', 'ar', 'لون الأزهار'),
        ('flower_color', 'en', 'Flower Color'),

        ('leaf_shape', 'ar', 'شكل الأوراق'),
        ('leaf_shape', 'en', 'Leaf Shape'),

        ('plant_type', 'ar', 'نوع النبات'),
        ('plant_type', 'en', 'Plant Type'),

        ('flowering_season', 'ar', 'موسم الإزهار'),
        ('flowering_season', 'en', 'Flowering Season'),

        ('habitat_type', 'ar', 'نوع الموطن الطبيعي'),
        ('habitat_type', 'en', 'Habitat Type')
) AS translations (
    trait_name,
    language_code,
    display_name
)
JOIN plant_traits t
    ON t.trait_name = translations.trait_name

ON CONFLICT (trait_id, language_code)
DO UPDATE SET
    display_name = EXCLUDED.display_name;