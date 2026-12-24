-- Demo search fixtures only, copied from the three existing test records.
-- These assignments are not scientifically verified.
INSERT INTO plant_trait_values (plant_id, trait_id, trait_value)
SELECT p.id, t.id, demo.value_code
FROM (VALUES
    ('Ziziphus spina-christi', 'leaf_color', 'green'),
    ('Ziziphus spina-christi', 'flower_color', 'yellow'),
    ('Ziziphus spina-christi', 'leaf_shape', 'oval'),
    ('Ziziphus spina-christi', 'plant_type', 'tree'),
    ('Calotropis procera', 'leaf_color', 'green'),
    ('Calotropis procera', 'flower_color', 'white'),
    ('Calotropis procera', 'leaf_shape', 'oval'),
    ('Calotropis procera', 'plant_type', 'shrub'),
    ('Vachellia tortilis', 'leaf_color', 'green'),
    ('Vachellia tortilis', 'flower_color', 'white'),
    ('Vachellia tortilis', 'leaf_shape', 'compound'),
    ('Vachellia tortilis', 'plant_type', 'tree')
) AS demo(scientific_name, trait_name, value_code)
JOIN plants p ON p.scientific_name = demo.scientific_name
JOIN plant_traits t ON t.trait_name = demo.trait_name;
