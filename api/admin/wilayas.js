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

        const result = await supabaseRequest(
            '/rest/v1/wilaya_delivery_fees?select=code,name_ar,name_en,home_fee_dzd,office_fee_dzd&active=eq.true&order=code.asc',
            { serviceRole: true }
        );
        if (!result.response.ok || !Array.isArray(result.data)) {
            throw new Error('Could not load wilayas');
        }
        return sendJson(res, 200, { wilayas: result.data });
    } catch (error) {
        console.error('Admin wilaya list failed:', error.message);
        return sendJson(res, 502, { error: 'Could not load wilayas' });
    }
};
