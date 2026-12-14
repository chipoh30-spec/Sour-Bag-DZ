update public.products
set price_per_100g_dzd = case id
    when 'sour-belts' then 90
    else 150
end
where active
  and id in (
      'sour-belts',
      'gummy-bears',
      'cola-bottles',
      'marshmallow-puffs',
      'sour-rainbow-worms',
      'sour-watermelon-slices'
  );
