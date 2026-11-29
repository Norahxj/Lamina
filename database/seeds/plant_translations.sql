
-- ==========================================
-- LAMINA PLANT TRANSLATIONS
-- Initial Arabic and English Names
-- ==========================================

INSERT INTO plant_translations (
    plant_id,
    language_code,
    common_name
)
SELECT
    p.id,
    translations.language_code,
    translations.common_name
FROM (
    VALUES
        ('Ziziphus spina-christi', 'ar', 'السدر'),
        ('Ziziphus spina-christi', 'en', 'Sidr'),

        ('Calotropis procera', 'ar', 'العشر'),
        ('Calotropis procera', 'en', 'Sodom Apple'),

        ('Vachellia tortilis', 'ar', 'السمر'),
        ('Vachellia tortilis', 'en', 'Umbrella Thorn')
) AS translations (
    scientific_name,
    language_code,
    common_name
)
JOIN plants p
    ON p.scientific_name = translations.scientific_name

ON CONFLICT (plant_id, language_code)
DO UPDATE SET
    common_name = EXCLUDED.common_name;