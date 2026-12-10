grant select on table
    public.admin_users,
    public.orders,
    public.order_items,
    public.order_status_history,
    public.wilaya_delivery_fees
to service_role;

grant update (telegram_notification_status, telegram_notified_at)
on table public.orders
to service_role;
