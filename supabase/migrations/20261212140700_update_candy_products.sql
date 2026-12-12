update public.products
set active = false
where id not in (
    'sour-rainbow-worms',
    'sour-watermelon-slices',
    'cola-bottles',
    'sour-belts',
    'marshmallow-puffs',
    'gummy-bears'
);

insert into public.products (
    id,
    name_ar,
    name_en,
    category,
    price_per_100g_dzd,
    active
) values
    ('sour-rainbow-worms', 'ديدان الجيلي بألوان قوس قزح', 'Rainbow Gummy Worms', 'gummies', 150, true),
    ('sour-watermelon-slices', 'شرائح البطيخ الحامضة', 'Sour Watermelon Slices', 'sour', 150, true),
    ('cola-bottles', 'حلوى الكولا المغطاة بالسكر', 'Sugar-Coated Cola', 'sour', 150, true),
    ('sour-belts', 'أشرطة حامضة ملونة', 'Rainbow Sour Belts', 'sour', 150, true),
    ('marshmallow-puffs', 'حلوى الجيلي الوردية والبيضاء المغطاة بالسكر', 'Sugar-Coated Pink & White Jelly Domes', 'gummies', 150, true),
    ('gummy-bears', 'دببة الجيلي', 'Gummy Bears', 'gummies', 150, true)
on conflict (id) do update
set name_ar = excluded.name_ar,
    name_en = excluded.name_en,
    category = excluded.category,
    price_per_100g_dzd = excluded.price_per_100g_dzd,
    active = true;
