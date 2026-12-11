do $$
declare
    constraint_row record;
begin
    for constraint_row in
        select conname
        from pg_constraint
        where conrelid = 'public.orders'::regclass
          and pg_get_constraintdef(oid) ilike '%cod_paid%'
    loop
        execute format(
            'alter table public.orders drop constraint %I',
            constraint_row.conname
        );
    end loop;
end;
$$;

alter table public.orders
    add constraint orders_cod_paid_paid_at
    check (cod_paid or paid_at is null);

create or replace function public.admin_set_order_status(
    p_order_id uuid,
    p_status public.order_status,
    p_cod_paid boolean,
    p_changed_by uuid
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
    if p_status is null or p_cod_paid is null then
        raise exception using errcode = '22023', message = 'Invalid status update';
    end if;

    perform set_config('app.actor_id', coalesce(p_changed_by::text, ''), true);

    update public.orders
    set status = p_status,
        cod_paid = p_cod_paid,
        paid_at = case
            when p_cod_paid then coalesce(paid_at, now())
            else null
        end,
        updated_at = now()
    where id = p_order_id;

    if not found then
        raise exception using errcode = 'P0002', message = 'Order not found';
    end if;
end;
$$;

create or replace function public.admin_delete_order(
    p_order_id uuid,
    p_changed_by uuid
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
    order_status public.order_status;
begin
    select status into order_status
    from public.orders
    where id = p_order_id;

    if not found then
        raise exception using errcode = 'P0002', message = 'Order not found';
    end if;

    if order_status not in ('DELIVERED', 'CANCELLED', 'RETURNED') then
        raise exception using errcode = '22023', message = 'Order cannot be deleted yet';
    end if;

    perform set_config('app.actor_id', coalesce(p_changed_by::text, ''), true);

    delete from public.orders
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
        'candySubtotal', coalesce(sum(subtotal_dzd) filter (
            where status not in ('CANCELLED', 'RETURNED')
        ), 0),
        'cashExpected', coalesce(sum(total_dzd) filter (
            where not cod_paid
              and status not in ('CANCELLED', 'RETURNED')
        ), 0),
        'paidCandySubtotal', coalesce(sum(subtotal_dzd) filter (
            where cod_paid
              and status = 'DELIVERED'
        ), 0),
        'new', count(*) filter (where status = 'NEW'),
        'pendingConfirmation', count(*) filter (where status = 'PENDING_CONFIRMATION'),
        'confirmed', count(*) filter (where status = 'CONFIRMED'),
        'preparing', count(*) filter (where status = 'PREPARING'),
        'shipped', count(*) filter (where status = 'SHIPPED'),
        'delivered', count(*) filter (where status = 'DELIVERED'),
        'cancelled', count(*) filter (where status = 'CANCELLED'),
        'returned', count(*) filter (where status = 'RETURNED'),
        'completedRevenue', coalesce(sum(total_dzd) filter (
            where status = 'DELIVERED' and cod_paid
        ), 0)
    )
    from public.orders;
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
    then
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
        paid_at = case
            when p_cod_paid then coalesce(paid_at, now())
            else null
        end,
        updated_at = now()
    where id = p_order_id;
end;
$$;

revoke all on function public.admin_set_order_status(uuid, public.order_status, boolean, uuid) from public, anon, authenticated;
revoke all on function public.admin_delete_order(uuid, uuid) from public, anon, authenticated;
revoke all on function public.admin_order_metrics() from public, anon, authenticated;
revoke all on function public.admin_update_order(uuid, public.order_status, text, text, text, text, text, boolean, uuid) from public, anon, authenticated;

grant execute on function public.admin_set_order_status(uuid, public.order_status, boolean, uuid) to service_role;
grant execute on function public.admin_delete_order(uuid, uuid) to service_role;
grant execute on function public.admin_order_metrics() to service_role;
grant execute on function public.admin_update_order(uuid, public.order_status, text, text, text, text, text, boolean, uuid) to service_role;
