const {
    authenticateAdmin,
    readJsonBody,
    requireSameOrigin,
    sendJson,
    supabaseRequest
} = require('../../server/supabase-rest');
const { ORDER_STATUSES } = require('../../server/admin-orders');

function validateStatusUpdate(body) {
    return Boolean(body && typeof body === 'object'
        && /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.orderId || '')
        && ORDER_STATUSES.includes(body.status)
        && (body.codPaid === undefined || typeof body.codPaid === 'boolean'));
}

function validateDeleteBody(body) {
    return Boolean(body && typeof body === 'object'
        && /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.orderId || ''));
}

module.exports = async function handler(req, res) {
    if (!['PATCH', 'DELETE'].includes(req.method)) {
        res.setHeader('Allow', 'PATCH, DELETE');
        return sendJson(res, 405, { error: 'Method not allowed' });
    }
    if (!requireSameOrigin(req, res)) {
        return;
    }

    try {
        const admin = await authenticateAdmin(req);
        if (admin.error) {
            return sendJson(res, admin.status, { error: admin.error });
        }

        const body = readJsonBody(req);
        if (req.method === 'DELETE') {
            if (!validateDeleteBody(body)) {
                return sendJson(res, 400, { error: 'A valid order ID is required' });
            }
            const result = await supabaseRequest('/rest/v1/rpc/admin_delete_order', {
                method: 'POST',
                serviceRole: true,
                body: {
                    p_order_id: body.orderId,
                    p_changed_by: admin.user.id
                }
            });
            if (!result.response.ok) {
                const notFound = result.data && result.data.code === 'P0002';
                const invalid = result.data && result.data.code === '22023';
                return sendJson(res, notFound ? 404 : invalid ? 400 : 502, {
                    error: notFound ? 'Order not found' : invalid ? 'Only delivered, cancelled, or returned orders can be deleted' : 'Could not delete order'
                });
            }
            return sendJson(res, 200, { success: true });
        }

        const statusOnly = body && Object.keys(body).every(key =>
            ['orderId', 'status', 'codPaid'].includes(key)
        );
        if (statusOnly) {
            if (!validateStatusUpdate(body)) {
                return sendJson(res, 400, { error: 'Please check the order status and payment information' });
            }
            const result = await supabaseRequest('/rest/v1/rpc/admin_set_order_status', {
                method: 'POST',
                serviceRole: true,
                body: {
                    p_order_id: body.orderId,
                    p_status: body.status,
                    p_cod_paid: body.codPaid === true,
                    p_changed_by: admin.user.id
                }
            });
            if (!result.response.ok) {
                const notFound = result.data && result.data.code === 'P0002';
                return sendJson(res, notFound ? 404 : 502, {
                    error: notFound ? 'Order not found' : 'Could not update order status'
                });
            }
            return sendJson(res, 200, { success: true });
        }

        if (!body || typeof body !== 'object' || Array.isArray(body)
            || !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.orderId || '')
            || !ORDER_STATUSES.includes(body.status)
            || !/^(0[1-9]|[1-5][0-9])$/.test(String(body.wilayaCode || ''))
            || typeof body.commune !== 'string' || body.commune.trim().length < 2 || body.commune.trim().length > 100
            || typeof body.address !== 'string' || body.address.trim().length < 5 || body.address.trim().length > 250
            || !['domicile', 'stopdesk', 'tipaza_university'].includes(body.deliveryMode)
            || (body.deliveryMode === 'tipaza_university' && String(body.wilayaCode) !== '42')
            || typeof body.internalNotes !== 'string' || body.internalNotes.length > 5000
            || typeof body.codPaid !== 'boolean') {
            return sendJson(res, 400, { error: 'Please check the status, payment, and delivery information' });
        }

        const result = await supabaseRequest('/rest/v1/rpc/admin_update_order', {
            method: 'POST',
            serviceRole: true,
            body: {
                p_order_id: body.orderId,
                p_status: body.status,
                p_wilaya_code: String(body.wilayaCode),
                p_commune: body.commune.trim(),
                p_delivery_address: body.address.trim(),
                p_delivery_mode: body.deliveryMode,
                p_internal_notes: body.internalNotes,
                p_cod_paid: body.codPaid,
                p_changed_by: admin.user.id
            }
        });

        if (!result.response.ok) {
            const notFound = result.data && result.data.code === 'P0002';
            const invalid = result.data && result.data.code === '22023';
            return sendJson(res, notFound ? 404 : invalid ? 400 : 502, {
                error: notFound ? 'Order not found' : invalid ? 'Order update is invalid' : 'Could not save order changes'
            });
        }

        return sendJson(res, 200, { success: true });
    } catch (error) {
        if (error.message === 'Request body must be JSON' || error instanceof SyntaxError) {
            return sendJson(res, 400, { error: 'Invalid JSON request body' });
        }
        console.error('Admin order update failed:', error.message);
        return sendJson(res, 502, { error: 'Could not save order changes' });
    }
};

module.exports.validateStatusUpdate = validateStatusUpdate;
module.exports.validateDeleteBody = validateDeleteBody;
