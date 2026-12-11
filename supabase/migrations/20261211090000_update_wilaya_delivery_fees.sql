alter table public.wilaya_delivery_fees
    add column if not exists office_fee_dzd integer not null default 0
    check (office_fee_dzd >= 0);

update public.wilaya_delivery_fees as fees
set home_fee_dzd = new_fees.home_fee_dzd,
    office_fee_dzd = new_fees.office_fee_dzd
from (values
    ('01', 1400, 970),
    ('02', 750, 520),
    ('03', 950, 670),
    ('04', 800, 520),
    ('05', 800, 520),
    ('06', 800, 520),
    ('07', 950, 670),
    ('08', 1100, 720),
    ('09', 750, 520),
    ('10', 750, 520),
    ('11', 1600, 1120),
    ('12', 850, 520),
    ('13', 850, 570),
    ('14', 800, 520),
    ('15', 750, 520),
    ('16', 500, 420),
    ('17', 950, 670),
    ('18', 800, 620),
    ('19', 750, 520),
    ('20', 800, 570),
    ('21', 800, 520),
    ('22', 800, 520),
    ('23', 800, 520),
    ('24', 800, 520),
    ('25', 800, 520),
    ('26', 750, 520),
    ('27', 800, 520),
    ('28', 850, 570),
    ('29', 800, 520),
    ('30', 950, 670),
    ('31', 800, 520),
    ('32', 1100, 670),
    ('33', 0, 0),
    ('34', 750, 520),
    ('35', 750, 520),
    ('36', 800, 520),
    ('37', 0, 0),
    ('38', 800, 520),
    ('39', 950, 670),
    ('40', 800, 520),
    ('41', 800, 520),
    ('42', 500, 370),
    ('43', 800, 520),
    ('44', 750, 520),
    ('45', 1100, 670),
    ('46', 800, 520),
    ('47', 950, 670),
    ('48', 800, 520),
    ('49', 1400, 0),
    ('50', 0, 0),
    ('51', 950, 670),
    ('52', 1000, 970),
    ('53', 1600, 0),
    ('54', 1600, 0),
    ('55', 950, 670),
    ('56', 0, 0),
    ('57', 950, 0)
) as new_fees(code, home_fee_dzd, office_fee_dzd)
where fees.code = new_fees.code;

update public.wilaya_delivery_fees
set active = false
where code = '58';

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
    line_total integer;
    order_grams integer := 0;
    order_subtotal integer := 0;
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
       or p_delivery_mode not in ('domicile', 'stopdesk')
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

        line_total := round(product_row.price_per_100g_dzd::numeric * item_grams / 100)::integer;
        order_grams := order_grams + item_grams;
        order_subtotal := order_subtotal + line_total;
    end loop;

    if order_grams < 300 then
        raise exception using errcode = '22023', message = 'Minimum order is 300g';
    end if;

    delivery_fee := case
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
        line_total := round(product_row.price_per_100g_dzd::numeric * item_grams / 100)::integer;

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

create or replace function public.admin_update_order(
    p_order_id uuid,
    p_status public.order_status,
    p_wilaya_code text,
    p_commune text,
    p_delivery_address text,
    p_delivery_mode text,
    p_internal_notes text,
    p_cod_paid boolean,
    p_changed_by uuid
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    wilaya_row public.wilaya_delivery_fees%rowtype;
    delivery_fee integer;
begin
    if p_status is null
       or p_wilaya_code is null
       or coalesce(char_length(trim(p_commune)), 0) not between 2 and 100
       or coalesce(char_length(trim(p_delivery_address)), 0) not between 5 and 250
       or p_delivery_mode is null
       or p_delivery_mode not in ('domicile', 'stopdesk')
       or char_length(coalesce(p_internal_notes, '')) > 5000
       or p_cod_paid is null
       or (p_cod_paid and p_status <> 'DELIVERED') then
        raise exception using errcode = '22023', message = 'Invalid order update';
    end if;

    select * into wilaya_row
    from public.wilaya_delivery_fees
    where code = p_wilaya_code and active;
    if not found then
        raise exception using errcode = '22023', message = 'Invalid wilaya';
    end if;

    perform set_config('app.actor_id', coalesce(p_changed_by::text, ''), true);

    select case
        when p_delivery_mode = 'stopdesk' then wilaya_row.office_fee_dzd
        else wilaya_row.home_fee_dzd
    end
    into delivery_fee
    from public.orders
    where id = p_order_id;

    if not found then
        raise exception using errcode = 'P0002', message = 'Order not found';
    end if;

    update public.orders
    set status = p_status,
        wilaya_code = p_wilaya_code,
        commune = trim(p_commune),
        delivery_address = trim(p_delivery_address),
        delivery_mode = p_delivery_mode,
        delivery_fee_dzd = delivery_fee,
        total_dzd = subtotal_dzd + delivery_fee,
        internal_notes = coalesce(p_internal_notes, ''),
        cod_paid = p_cod_paid,
        paid_at = case when p_cod_paid then coalesce(paid_at, now()) else null end
    where id = p_order_id;
end;
$$;
