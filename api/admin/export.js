const {
    authenticateAdmin,
    sendJson,
    supabaseRequest
} = require('../../server/supabase-rest');
const { getOrderFilters } = require('../../server/admin-orders');
const { approximatePieces, totalApproximatePieces } = require('../../candy-piece-counts');

function csvCell(value) {
    let text = String(value == null ? '' : value);
    if (/^[\t\r=+@-]/.test(text)) {
        text = `'${text}`;
    }
    return `"${text.replace(/"/g, '""')}"`;
}

module.exports = async function handler(req, res) {
    if (req.method !== 'GET') {
        res.setHeader('Allow', 'GET');
        return sendJson(res, 405, { error: 'Method not allowed' });
    }

    try {
        const admin = await authenticateAdmin(req);
        if (admin.error) {
            return sendJson(res, admin.status, { error: admin.error });
        }

        const url = new URL(req.url, 'https://sourbag.invalid');
        const { filters, error } = getOrderFilters(url.searchParams);
        if (error) {
            return sendJson(res, 400, { error });
        }
        filters.set('select', 'order_number,customer_name,customer_phone,wilaya_code,commune,delivery_address,delivery_mode,subtotal_dzd,delivery_fee_dzd,total_dzd,status,cod_paid,created_at,order_items(product_id,product_name_en,quantity_grams,line_total_dzd)');
        filters.set('limit', '1000');
        filters.set('offset', '0');
        const firstPage = await supabaseRequest(`/rest/v1/orders?${filters.toString()}`, {
            serviceRole: true,
            prefer: 'count=exact'
        });
        if (!firstPage.response.ok || !Array.isArray(firstPage.data)) {
            throw new Error('Could not export orders');
        }
        const total = Number((firstPage.response.headers.get('content-range') || '').split('/')[1] || 0);
        if (total > 5000) {
            return sendJson(res, 413, { error: 'More than 5,000 orders match. Apply filters and export in smaller batches.' });
        }
        const orders = firstPage.data.slice();
        for (let offset = 1000; offset < total; offset += 1000) {
            filters.set('offset', String(offset));
            const page = await supabaseRequest(`/rest/v1/orders?${filters.toString()}`, { serviceRole: true });
            if (!page.response.ok || !Array.isArray(page.data)) {
                throw new Error('Could not export all orders');
            }
            orders.push(...page.data);
        }
        if (orders.length !== total) {
            throw new Error('Order export was incomplete');
        }

        const rows = [
            ['Order ID', 'Customer', 'Phone', 'Wilaya', 'Commune', 'Delivery Address', 'Delivery Method', 'Candy Subtotal DZD', 'Delivery Fee DZD', 'COD Total DZD', 'Status', 'Paid', 'Approx. Piece Total', 'Packing Items', 'Created At'],
            ...orders.map(order => {
                const items = order.order_items || [];
                const totalPieces = totalApproximatePieces(items, 'product_id', 'quantity_grams');
                return [
                    order.order_number,
                    order.customer_name,
                    order.customer_phone,
                    order.wilaya_code,
                    order.commune,
                    order.delivery_address,
                    order.delivery_mode === 'tipaza_university'
                        ? 'Tipaza University (Free)'
                        : order.delivery_mode === 'stopdesk' ? 'Stopdesk' : 'Home delivery',
                    order.subtotal_dzd,
                    order.delivery_fee_dzd,
                    order.total_dzd,
                    order.status,
                    order.cod_paid ? 'Yes' : 'No',
                    totalPieces === null ? 'Unavailable' : `~${totalPieces} pcs`,
                    items.map(item => {
                        const pieces = approximatePieces(item.product_id, Number(item.quantity_grams));
                        return `${item.product_name_en} ${item.quantity_grams}g (${pieces === null ? 'piece estimate unavailable' : `~${pieces} pcs`})`;
                    }).join('; '),
                    order.created_at
                ];
            })
        ];
        const csv = rows.map(row => row.map(csvCell).join(',')).join('\r\n');
        res.statusCode = 200;
        res.setHeader('Content-Type', 'text/csv; charset=utf-8');
        res.setHeader('Content-Disposition', 'attachment; filename="sour-bag-orders.csv"');
        res.setHeader('Cache-Control', 'no-store');
        return res.end(`\uFEFF${csv}`);
    } catch (error) {
        console.error('Admin CSV export failed:', error.message);
        return sendJson(res, 502, { error: 'Could not export orders' });
    }
};
