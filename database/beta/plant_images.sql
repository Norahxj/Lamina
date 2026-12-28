-- Licensed photos for the three beta plants. Files are in frontend/web/photos.
-- Run separately, after deploying the web app. A plant that already has an
-- image is skipped, so running this again adds nothing.
INSERT INTO plant_images (plant_id, image_url, image_type, attribution)
SELECT p.id, photo.image_url, photo.image_type, photo.attribution
FROM (
    VALUES
        ('Ziziphus spina-christi', '/photos/ziziphus-spina-christi.webp', 'flower',
         'Photo: © Abu Hamas, CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/), via iNaturalist (https://www.inaturalist.org/observations/147616242), resized and cropped'),
        ('Calotropis procera', '/photos/calotropis-procera.webp', 'flower',
         'Photo: © Johnny Altomonte, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/), via iNaturalist (https://www.inaturalist.org/observations/415250844), resized and cropped'),
        ('Vachellia tortilis', '/photos/vachellia-tortilis.webp', 'habit',
         'Photo: © Rabah Al-Shammary, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/), via iNaturalist (https://www.inaturalist.org/observations/63056936), resized and cropped')
) AS photo (scientific_name, image_url, image_type, attribution)
JOIN plants p ON p.scientific_name = photo.scientific_name
WHERE NOT EXISTS (SELECT 1 FROM plant_images i WHERE i.plant_id = p.id);
