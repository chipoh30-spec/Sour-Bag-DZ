function getSupabaseUrl() {
    const value = process.env.SUPABASE_URL;
    if (!value) {
        throw new Error('Supabase is not configured');
    }

    return value.replace(/\/+$/, '');
}

function getSupabaseAnonKey() {
    const value = process.env.SUPABASE_ANON_KEY;
    if (!value) {
        throw new Error('Supabase is not configured');
    }

    return value;
}

function getServiceRoleKey() {
    const value = process.env.SUPABASE_SERVICE_ROLE_KEY;
    if (!value) {
        throw new Error('Supabase server credentials are not configured');
    }

    return value;
}

async function supabaseRequest(path, options = {}) {
    const key = options.serviceRole ? getServiceRoleKey() : getSupabaseAnonKey();
    const headers = {
        apikey: key,
        Authorization: `Bearer ${options.accessToken || key}`,
        Accept: 'application/json',
        ...(options.body === undefined ? {} : { 'Content-Type': 'application/json' }),
        ...(options.prefer ? { Prefer: options.prefer } : {}),
        ...(options.headers || {})
    };
    const response = await fetch(`${getSupabaseUrl()}${path}`, {
        method: options.method || 'GET',
        headers,
        body: options.body === undefined ? undefined : JSON.stringify(options.body),
        signal: AbortSignal.timeout(8000)
    });

    const text = await response.text();
    let data = null;
    if (text) {
        try {
            data = JSON.parse(text);
        } catch {
            data = text;
        }
    }

    return { response, data };
}

function sendJson(res, status, data) {
    res.statusCode = status;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store');
    res.end(JSON.stringify(data));
}

function readJsonBody(req) {
    if (req.body && typeof req.body === 'object') {
        return req.body;
    }
    if (typeof req.body === 'string') {
        return JSON.parse(req.body);
    }
    if (typeof req.rawBody === 'string' || Buffer.isBuffer(req.rawBody)) {
        return JSON.parse(req.rawBody.toString());
    }
    throw new Error('Request body must be JSON');
}

function requireSameOrigin(req, res) {
    const origin = req.headers.origin;
    if (!origin) {
        return true;
    }

    const host = req.headers['x-forwarded-host'] || req.headers.host;
    try {
        if (host && new URL(origin).host === host) {
            return true;
        }
    } catch {
        // Reject malformed origins below.
    }

    sendJson(res, 403, { error: 'Cross-origin request rejected' });
    return false;
}

async function authenticateAdmin(req) {
    const authorization = req.headers.authorization || '';
    const tokenMatch = authorization.match(/^Bearer\s+([^\s]+)$/i);
    if (!tokenMatch) {
        return { error: 'Sign in required', status: 401 };
    }

    const token = tokenMatch[1];
    const authResult = await supabaseRequest('/auth/v1/user', {
        accessToken: token
    });
    if (!authResult.response.ok || !authResult.data || !authResult.data.id) {
        return { error: 'Your session is invalid or expired', status: 401 };
    }

    const membership = await supabaseRequest(
        `/rest/v1/admin_users?select=user_id&user_id=eq.${encodeURIComponent(authResult.data.id)}&limit=1`,
        { serviceRole: true }
    );
    if (!membership.response.ok) {
        throw new Error('Could not verify administrator access');
    }
    if (!Array.isArray(membership.data) || membership.data.length !== 1) {
        return { error: 'Administrator access is required', status: 403 };
    }

    return { user: authResult.data };
}

module.exports = {
    authenticateAdmin,
    getSupabaseAnonKey,
    getSupabaseUrl,
    readJsonBody,
    requireSameOrigin,
    sendJson,
    supabaseRequest
};
