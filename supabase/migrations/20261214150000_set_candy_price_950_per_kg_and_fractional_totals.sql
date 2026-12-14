alter table public.orders
    alter column subtotal_dzd type numeric(12, 1)
        using subtotal_dzd::numeric(12, 1),
    alter column total_dzd type numeric(12, 1)
        using total_dzd::numeric(12, 1);

alter table public.order_items
    alter column line_total_dzd type numeric(12, 1)
        using line_total_dzd::numeric(12, 1);

update public.products
set price_per_100g_dzd = 95
where active;

create or replace function public.create_cod_order(
    p_idempotency_key uuid,
    p_customer_name text,
    p_customer_phone text,
    p_wilaya_code text,
    p_commune text,
    p_delivery_address text,
    p_delivery_mode text,
    p_items jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    existing_order_id uuid;
    new_order_id uuid;
    new_order_number text;
    item jsonb;
    product_row public.products%rowtype;
    item_grams integer;
    line_total numeric(12, 1);
    order_grams integer := 0;
    order_subtotal numeric(12, 1) := 0;
    delivery_fee integer := 0;
    wilaya_row public.wilaya_delivery_fees%rowtype;
begin
    select id into existing_order_id
    from public.orders
    where idempotency_key = p_idempotency_key;

    if existing_order_id is not null then
        return public.order_json(existing_order_id);
    end if;

    if p_idempotency_key is null
       or coalesce(char_length(trim(p_customer_name)), 0) not between 2 and 100
       or coalesce(p_customer_phone, '') !~ '^0[567][0-9]{8}$'
       or coalesce(char_length(trim(p_commune)), 0) not between 2 and 100
       or coalesce(char_length(trim(p_delivery_address)), 0) not between 5 and 250
       or p_delivery_mode is null
       or p_delivery_mode not in ('domicile', 'stopdesk', 'tipaza_university')
       or (p_delivery_mode = 'tipaza_university' and p_wilaya_code <> '42')
       or p_items is null
       or jsonb_typeof(p_items) is distinct from 'array' then
        raise exception using errcode = '22023', message = 'Invalid order details';
    end if;

    if jsonb_array_length(p_items) not between 1 and 8 then
        raise exception using errcode = '22023', message = 'Invalid order items';
    end if;

    select * into wilaya_row
    from public.wilaya_delivery_fees
    where code = p_wilaya_code and active;

    if not found then
        raise exception using errcode = '22023', message = 'Invalid wilaya';
    end if;

    for item in select value from jsonb_array_elements(p_items)
    loop
        if jsonb_typeof(item) is distinct from 'object'
           or jsonb_typeof(item->'grams') is distinct from 'number'
           or coalesce(item->>'grams', '') !~ '^[0-9]+$' then
            raise exception using errcode = '22023', message = 'Invalid item quantity';
        end if;

        item_grams := (item->>'grams')::integer;
        if item_grams < 50 or item_grams > 100000 or item_grams % 50 <> 0 then
            raise exception using errcode = '22023', message = 'Invalid item quantity';
        end if;

        select * into product_row
        from public.products
        where id = item->>'productId' and active;

        if not found then
            raise exception using errcode = '22023', message = 'Invalid product';
        end if;

        line_total := product_row.price_per_100g_dzd::numeric * item_grams / 100;
        order_grams := order_grams + item_grams;
        order_subtotal := order_subtotal + line_total;
    end loop;

    if order_grams < 300 then
        raise exception using errcode = '22023', message = 'Minimum order is 300g';
    end if;

    delivery_fee := case
        when p_delivery_mode = 'tipaza_university' then 0
        when p_delivery_mode = 'stopdesk' then wilaya_row.office_fee_dzd
        else wilaya_row.home_fee_dzd
    end;

    new_order_id := gen_random_uuid();
    new_order_number := 'SBDZ-' || lpad(nextval('public.order_number_seq')::text, 6, '0');

    insert into public.orders (
        id, order_number, idempotency_key, customer_name, customer_phone,
        wilaya_code, commune, delivery_address, delivery_mode, total_grams,
        subtotal_dzd, delivery_fee_dzd, total_dzd
    ) values (
        new_order_id, new_order_number, p_idempotency_key, trim(p_customer_name),
        p_customer_phone, p_wilaya_code, trim(p_commune), trim(p_delivery_address),
        p_delivery_mode, order_grams, order_subtotal, delivery_fee, order_subtotal + delivery_fee
    );

    for item in select value from jsonb_array_elements(p_items)
    loop
        item_grams := (item->>'grams')::integer;
        select * into product_row
        from public.products
        where id = item->>'productId' and active;
        line_total := product_row.price_per_100g_dzd::numeric * item_grams / 100;

        insert into public.order_items (
            order_id, product_id, product_name_ar, product_name_en,
            quantity_grams, price_per_100g_dzd, line_total_dzd
        ) values (
            new_order_id, product_row.id, product_row.name_ar, product_row.name_en,
            item_grams, product_row.price_per_100g_dzd, line_total
        );
    end loop;

    return public.order_json(new_order_id);
exception
    when unique_violation then
        select id into existing_order_id
        from public.orders
        where idempotency_key = p_idempotency_key;
        if existing_order_id is not null then
            return public.order_json(existing_order_id);
        end if;
        raise;
end;
$$;
