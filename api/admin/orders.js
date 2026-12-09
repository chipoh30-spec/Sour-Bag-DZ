const {
    authenticateAdmin,
    sendJson,
    supabaseRequest
} = require('../../server/supabase-rest');
const { getOrderFilters } = require('../../server/admin-orders');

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

        const page = Number(url.searchParams.get('page') || 1);
        if (!Number.isInteger(page) || page < 1 || page > 100000) {
            return sendJson(res, 400, { error: 'Invalid page number' });
        }
        filters.set('limit', '50');
        filters.set('offset', String((page - 1) * 50));
        const result = await supabaseRequest(`/rest/v1/orders?${filters.toString()}`, {
            serviceRole: true,
            prefer: 'count=exact'
        });
        if (!result.response.ok || !Array.isArray(result.data)) {
            throw new Error('Could not load orders');
        }

        const range = result.response.headers.get('content-range') || '';
        const total = Number(range.split('/')[1] || 0);
        return sendJson(res, 200, { orders: result.data, total, page, pageSize: 50 });
    } catch (error) {
        console.error('Admin order listing failed:', error.message);
        return sendJson(res, 502, { error: 'Could not load orders' });
    }
};
