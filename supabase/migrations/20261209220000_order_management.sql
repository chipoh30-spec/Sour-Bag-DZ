create extension if not exists pgcrypto with schema extensions;

create type public.order_status as enum (
    'NEW',
    'PENDING_CONFIRMATION',
    'CONFIRMED',
    'PREPARING',
    'SHIPPED',
    'DELIVERED',
    'CANCELLED',
    'RETURNED'
);

create table public.products (
    id text primary key,
    name_ar text not null,
    name_en text not null,
    category text not null,
    price_per_100g_dzd integer not null check (price_per_100g_dzd > 0),
    active boolean not null default true,
    created_at timestamptz not null default now()
);

create table public.wilaya_delivery_fees (
    code text primary key check (code ~ '^[0-9]{2}$'),
    name_ar text not null,
    name_en text not null,
    home_fee_dzd integer not null check (home_fee_dzd >= 0),
    active boolean not null default true
);

create sequence public.order_number_seq start with 1000;

create table public.orders (
    id uuid primary key default gen_random_uuid(),
    order_number text not null unique,
    idempotency_key uuid not null unique,
    customer_name text not null check (char_length(customer_name) between 2 and 100),
    customer_phone text not null check (customer_phone ~ '^0[567][0-9]{8}$'),
    wilaya_code text not null references public.wilaya_delivery_fees(code),
    commune text not null check (char_length(commune) between 2 and 100),
    delivery_address text not null check (char_length(delivery_address) between 5 and 250),
    delivery_mode text not null check (delivery_mode in ('domicile', 'stopdesk')),
    total_grams integer not null check (total_grams >= 300),
    subtotal_dzd integer not null check (subtotal_dzd >= 0),
    delivery_fee_dzd integer not null check (delivery_fee_dzd >= 0),
    total_dzd integer not null check (total_dzd = subtotal_dzd + delivery_fee_dzd),
    status public.order_status not null default 'NEW',
    cod_paid boolean not null default false,
    paid_at timestamptz,
    internal_notes text not null default '' check (char_length(internal_notes) <= 5000),
    telegram_notification_status text not null default 'PENDING'
        check (telegram_notification_status in ('PENDING', 'SENT', 'FAILED', 'NOT_CONFIGURED')),
    telegram_notified_at timestamptz,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    check (not cod_paid or (status = 'DELIVERED' and paid_at is not null)),
    check (cod_paid or paid_at is null)
);

create table public.order_items (
    id bigint generated always as identity primary key,
    order_id uuid not null references public.orders(id) on delete cascade,
    product_id text not null references public.products(id),
    product_name_ar text not null,
    product_name_en text not null,
    quantity_grams integer not null check (quantity_grams between 50 and 100000 and quantity_grams % 50 = 0),
    price_per_100g_dzd integer not null check (price_per_100g_dzd > 0),
    line_total_dzd integer not null check (line_total_dzd >= 0),
    created_at timestamptz not null default now()
);

create table public.order_status_history (
    id bigint generated always as identity primary key,
    order_id uuid not null references public.orders(id) on delete cascade,
    previous_status public.order_status,
    new_status public.order_status not null,
    changed_by uuid references auth.users(id) on delete set null,
    note text not null default '' check (char_length(note) <= 1000),
    changed_at timestamptz not null default now()
);

create table public.admin_users (
    user_id uuid primary key references auth.users(id) on delete cascade,
    created_at timestamptz not null default now()
);

create index orders_created_at_idx on public.orders (created_at desc);
create index orders_status_created_at_idx on public.orders (status, created_at desc);
create index orders_wilaya_created_at_idx on public.orders (wilaya_code, created_at desc);
create index order_items_order_id_idx on public.order_items (order_id);
create index order_status_history_order_id_idx on public.order_status_history (order_id, changed_at desc);

insert into public.products (id, name_ar, name_en, category, price_per_100g_dzd)
values
    ('sour-rainbow-worms', 'ديدان قوس قزح الحامضة', 'Sour Rainbow Gummy Worms', 'sour', 260),
    ('sour-watermelon-slices', 'شرائح البطيخ الحامضة', 'Sour Watermelon Slices', 'sour', 250),
    ('sour-strawberry-pineapple', 'ميكس الفراولة والأناناس الحامض', 'Sour Strawberry & Pineapple Mix', 'sour', 270),
    ('sour-peach-berry-hearts', 'قلوب الخوخ والتوت الحامضة', 'Sour Peach & Berry Hearts', 'sour', 280),
    ('cola-bottles', 'زجاجات الكولا الحامضة', 'Sour Cola Bottles', 'sour', 240),
    ('sour-belts', 'أشرطة حامضة ملونة', 'Rainbow Sour Belts', 'sour', 250),
    ('marshmallow-puffs', 'مارشميلو وردي ناعم', 'Pink Marshmallow Puffs', 'mallows', 210),
    ('gummy-bears', 'دببة الجيلي الكلاسيكية', 'Classic Gummy Bears', 'gummies', 230);

insert into public.wilaya_delivery_fees (code, name_ar, name_en, home_fee_dzd)
values
    ('16', 'الجزائر', 'Alger', 400),
    ('09', 'البليدة', 'Blida', 400),
    ('35', 'بومرداس', 'Boumerdès', 400),
    ('42', 'تيبازة', 'Tipaza', 400),
    ('31', 'وهران', 'Oran', 550),
    ('25', 'قسنطينة', 'Constantine', 550),
    ('19', 'سطيف', 'Sétif', 550),
    ('23', 'عنابة', 'Annaba', 600),
    ('06', 'بجاية', 'Béjaïa', 550),
    ('15', 'تيزي وزو', 'Tizi Ouzou', 500),
    ('01', 'أدرار', 'Adrar', 850),
    ('02', 'الشلف', 'Chlef', 550),
    ('03', 'الأغواط', 'Laghouat', 700),
    ('04', 'أم البواقي', 'Oum El Bouaghi', 600),
    ('05', 'باتنة', 'Batna', 600),
    ('07', 'بسكرة', 'Biskra', 650),
    ('08', 'بشار', 'Béchar', 850),
    ('10', 'البويرة', 'Bouira', 500),
    ('11', 'تمنراست', 'Tamanrasset', 950),
    ('12', 'تبسة', 'Tébessa', 650),
    ('13', 'تلمسان', 'Tlemcen', 600),
    ('14', 'تيارت', 'Tiaret', 600),
    ('17', 'الجلفة', 'Djelfa', 650),
    ('18', 'جيجل', 'Jijel', 550),
    ('20', 'سعيدة', 'Saïda', 600),
    ('21', 'سكيكدة', 'Skikda', 600),
    ('22', 'سيدي بلعباس', 'Sidi Bel Abbès', 600),
    ('24', 'قالمة', 'Guelma', 600),
    ('26', 'المدية', 'Médéa', 450),
    ('27', 'مستغانم', 'Mostaganem', 550),
    ('28', 'المسيلة', 'M''Sila', 600),
    ('29', 'معسكر', 'Mascara', 600),
    ('30', 'ورقلة', 'Ouargla', 750),
    ('32', 'البيض', 'El Bayadh', 750),
    ('33', 'إليزي', 'Illizi', 950),
    ('34', 'برج بوعريريج', 'Bordj Bou Arréridj', 550),
    ('36', 'الطارف', 'El Tarf', 650),
    ('37', 'تندوف', 'Tindouf', 950),
    ('38', 'تيسمسيلت', 'Tissemsilt', 600),
    ('39', 'الوادي', 'El Oued', 750),
    ('40', 'خنشلة', 'Khenchela', 600),
    ('41', 'سوق أهراس', 'Souk Ahras', 650),
    ('43', 'ميلة', 'Mila', 550),
    ('44', 'عين الدفلى', 'Aïn Defla', 500),
    ('45', 'النعامة', 'Naâma', 750),
    ('46', 'عين تموشنت', 'Aïn Témouchent', 600),
    ('47', 'غرداية', 'Ghardaïa', 750),
    ('48', 'غليزان', 'Relizane', 550),
    ('49', 'تيميمون', 'Timimoun', 900),
    ('50', 'برج باجي مختار', 'Bordj Badji Mokhtar', 950),
    ('51', 'أولاد جلال', 'Ouled Djellal', 700),
    ('52', 'بني عباس', 'Béni Abbès', 850),
    ('53', 'عين صالح', 'In Salah', 900),
    ('54', 'عين قزام', 'In Guezzam', 950),
    ('55', 'تقرت', 'Touggourt', 750),
    ('56', 'جانت', 'Djanet', 950),
    ('57', 'المغير', 'El M''Ghair', 750),
    ('58', 'المنيعة', 'El Meniaa', 800);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select exists (
        select 1
        from public.admin_users
        where user_id = auth.uid()
    );
$$;

revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

create or replace function public.set_order_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
    new.updated_at := now();
    return new;
end;
$$;

create trigger orders_set_updated_at
before update on public.orders
for each row execute function public.set_order_updated_at();

create or replace function public.record_order_status_history()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    actor_id uuid;
begin
    actor_id := nullif(current_setting('app.actor_id', true), '')::uuid;
    if tg_op = 'INSERT' then
        insert into public.order_status_history (order_id, new_status, changed_by)
        values (new.id, new.status, actor_id);
    elsif new.status is distinct from old.status then
        insert into public.order_status_history (order_id, previous_status, new_status, changed_by)
        values (new.id, old.status, new.status, actor_id);
    end if;
    return new;
end;
$$;

create trigger orders_record_initial_status
after insert on public.orders
for each row execute function public.record_order_status_history();

create trigger orders_record_status_change
after update of status on public.orders
for each row execute function public.record_order_status_history();

create or replace function public.order_json(p_order_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select jsonb_build_object(
        'id', o.id,
        'orderNumber', o.order_number,
        'customerName', o.customer_name,
        'customerPhone', o.customer_phone,
        'wilayaCode', o.wilaya_code,
        'wilayaNameAr', w.name_ar,
        'wilayaNameEn', w.name_en,
        'wilayaName', w.name_en,
        'commune', o.commune,
        'address', o.delivery_address,
        'deliveryAddress', o.delivery_address,
        'deliveryMode', o.delivery_mode,
        'totalGrams', o.total_grams,
        'subtotal', o.subtotal_dzd,
        'shippingCost', o.delivery_fee_dzd,
        'deliveryFee', o.delivery_fee_dzd,
        'grandTotal', o.total_dzd,
        'total', o.total_dzd,
        'status', o.status,
        'paid', o.cod_paid,
        'notificationStatus', o.telegram_notification_status,
        'createdAt', o.created_at,
        'items', coalesce((
            select jsonb_agg(jsonb_build_object(
                'productId', i.product_id,
                'nameAr', i.product_name_ar,
                'nameEn', i.product_name_en,
                'productName', i.product_name_en,
                'grams', i.quantity_grams,
                'quantity', i.quantity_grams,
                'pricePer100g', i.price_per_100g_dzd,
                'lineTotal', i.line_total_dzd
            ) order by i.id)
            from public.order_items i
            where i.order_id = o.id
        ), '[]'::jsonb)
    )
    from public.orders o
    join public.wilaya_delivery_fees w on w.code = o.wilaya_code
    where o.id = p_order_id;
$$;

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

    if order_grams < 1000 then
        delivery_fee := case
            when p_delivery_mode = 'stopdesk' then greatest(250, wilaya_row.home_fee_dzd - 150)
            else wilaya_row.home_fee_dzd
        end;
    end if;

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
        when total_grams >= 1000 then 0
        when p_delivery_mode = 'stopdesk' then greatest(250, wilaya_row.home_fee_dzd - 150)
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

create or replace function public.admin_order_metrics()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
    select jsonb_build_object(
        'total', count(*),
        'new', count(*) filter (where status = 'NEW'),
        'pendingConfirmation', count(*) filter (where status = 'PENDING_CONFIRMATION'),
        'confirmed', count(*) filter (where status = 'CONFIRMED'),
        'preparing', count(*) filter (where status = 'PREPARING'),
        'shipped', count(*) filter (where status = 'SHIPPED'),
        'delivered', count(*) filter (where status = 'DELIVERED'),
        'cancelled', count(*) filter (where status = 'CANCELLED'),
        'returned', count(*) filter (where status = 'RETURNED'),
        'completedRevenue', coalesce(sum(total_dzd) filter (where status = 'DELIVERED' and cod_paid), 0)
    )
    from public.orders;
$$;

revoke all on function public.order_json(uuid) from public, anon, authenticated;
revoke all on function public.create_cod_order(uuid, text, text, text, text, text, text, jsonb) from public, anon, authenticated;
revoke all on function public.admin_update_order(uuid, public.order_status, text, text, text, text, text, boolean, uuid) from public, anon, authenticated;
revoke all on function public.admin_order_metrics() from public, anon, authenticated;
grant execute on function public.create_cod_order(uuid, text, text, text, text, text, text, jsonb) to service_role;
grant execute on function public.admin_update_order(uuid, public.order_status, text, text, text, text, text, boolean, uuid) to service_role;
grant execute on function public.admin_order_metrics() to service_role;

alter table public.products enable row level security;
alter table public.wilaya_delivery_fees enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_status_history enable row level security;
alter table public.admin_users enable row level security;

create policy "Admins can read orders"
on public.orders for select to authenticated
using (public.is_admin());

create policy "Admins can read order items"
on public.order_items for select to authenticated
using (public.is_admin());

create policy "Admins can read status history"
on public.order_status_history for select to authenticated
using (public.is_admin());
