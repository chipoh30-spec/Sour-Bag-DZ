const {
    authenticateAdmin,
    sendJson,
    supabaseRequest
} = require('../../server/supabase-rest');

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

        const result = await supabaseRequest('/rest/v1/rpc/admin_order_metrics', {
            method: 'POST',
            serviceRole: true,
            body: {}
        });
        if (!result.response.ok || !result.data) {
            throw new Error('Could not load order metrics');
        }

        return sendJson(res, 200, result.data);
    } catch (error) {
        console.error('Admin metrics request failed:', error.message);
        return sendJson(res, 502, { error: 'Could not load order metrics' });
    }
};
