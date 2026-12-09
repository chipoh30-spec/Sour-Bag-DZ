const ORDER_STATUSES = [
    'NEW',
    'PENDING_CONFIRMATION',
    'CONFIRMED',
    'PREPARING',
    'SHIPPED',
    'DELIVERED',
    'CANCELLED',
    'RETURNED'
];

function getOrderFilters(searchParams) {
    const status = searchParams.get('status') || '';
    const wilayaCode = searchParams.get('wilaya') || '';
    const from = searchParams.get('from') || '';
    const to = searchParams.get('to') || '';
    const search = (searchParams.get('q') || '').trim().slice(0, 60);

    if (status && !ORDER_STATUSES.includes(status)) {
        return { error: 'Invalid order status filter' };
    }
    if (wilayaCode && !/^(0[1-9]|[1-5][0-9])$/.test(wilayaCode)) {
        return { error: 'Invalid wilaya filter' };
    }
    const isDate = value => {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
            return false;
        }
        const date = new Date(`${value}T00:00:00Z`);
        return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
    };
    if ((from && !isDate(from)) || (to && !isDate(to))) {
        return { error: 'Invalid date filter' };
    }

    const filters = new URLSearchParams({
        select: '*,order_items(*),order_status_history(*)',
        order: 'created_at.desc'
    });
    if (status) {
        filters.set('status', `eq.${status}`);
    }
    if (wilayaCode) {
        filters.set('wilaya_code', `eq.${wilayaCode}`);
    }
    const dateFilters = [];
    if (from) {
        dateFilters.push(`created_at.gte.${from}T00:00:00Z`);
    }
    if (to) {
        const nextDay = new Date(`${to}T00:00:00Z`);
        nextDay.setUTCDate(nextDay.getUTCDate() + 1);
        const exclusiveEnd = nextDay.toISOString();
        dateFilters.push(`created_at.lt.${exclusiveEnd}`);
    }
    if (dateFilters.length) {
        filters.set('and', `(${dateFilters.join(',')})`);
    }
    if (search) {
        const term = search.replace(/[(),*%\\]/g, ' ').trim();
        if (term) {
            filters.set('or', `(order_number.ilike.*${term}*,customer_name.ilike.*${term}*,customer_phone.ilike.*${term}*)`);
        }
    }

    return { filters };
}

module.exports = { ORDER_STATUSES, getOrderFilters };
