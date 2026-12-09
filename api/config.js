const {
    getSupabaseAnonKey,
    getSupabaseUrl,
    sendJson
} = require('../server/supabase-rest');

module.exports = function handler(req, res) {
    if (req.method !== 'GET') {
        res.setHeader('Allow', 'GET');
        return sendJson(res, 405, { error: 'Method not allowed' });
    }

    try {
        return sendJson(res, 200, {
            supabaseUrl: getSupabaseUrl(),
            supabaseAnonKey: getSupabaseAnonKey()
        });
    } catch (error) {
        return sendJson(res, 503, { error: error.message });
    }
};
