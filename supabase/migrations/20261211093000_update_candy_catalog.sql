update public.products
set active = false
where id in (
    'gummy-bears',
    'sour-strawberry-pineapple',
    'sour-peach-berry-hearts'
);

update public.products
set price_per_100g_dzd = 135
where active;

insert into public.products (
    id,
    name_ar,
    name_en,
    category,
    price_per_100g_dzd,
    active
) values (
    'sugar-coated-bananas',
    'موز حامض مطلي بالسكر',
    'Sugar-Coated Bananas',
    'sour',
    135,
    true
)
on conflict (id) do update
set name_ar = excluded.name_ar,
    name_en = excluded.name_en,
    category = excluded.category,
    price_per_100g_dzd = excluded.price_per_100g_dzd,
    active = true;
