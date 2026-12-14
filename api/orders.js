const {
    getSupabaseUrl,
    readJsonBody,
    requireSameOrigin,
    sendJson,
    supabaseRequest
} = require('../server/supabase-rest');
const { approximatePieces } = require('../candy-piece-counts');

function normalizedPhone(value) {
    let phone = String(value || '').replace(/[^\d+]/g, '');
    if (phone.startsWith('+213')) {
        phone = `0${phone.slice(4)}`;
    } else if (phone.startsWith('00213')) {
        phone = `0${phone.slice(5)}`;
    }
    return phone;
}

function validateOrder(body) {
    if (!body || typeof body !== 'object' || Array.isArray(body)) {
        return null;
    }

    const customer = body.customer;
    const items = body.items;
    const phone = normalizedPhone(customer && customer.phone);
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.idempotencyKey || '')
        || !customer || typeof customer !== 'object'
        || typeof customer.name !== 'string' || customer.name.trim().length < 2 || customer.name.trim().length > 100
        || !/^0[567][0-9]{8}$/.test(phone)
        || !/^(0[1-9]|[1-5][0-9])$/.test(String(customer.wilayaCode || ''))
        || typeof customer.commune !== 'string' || customer.commune.trim().length < 2 || customer.commune.trim().length > 100
        || typeof customer.address !== 'string' || customer.address.trim().length < 5 || customer.address.trim().length > 250
        || !['domicile', 'stopdesk', 'tipaza_university'].includes(body.deliveryMode)
        || (body.deliveryMode === 'tipaza_university' && String(customer.wilayaCode) !== '42')
        || !Array.isArray(items) || items.length < 1 || items.length > 8) {
        return null;
    }

    const parsedItems = [];
    for (const item of items) {
        if (!item || typeof item !== 'object'
            || typeof item.productId !== 'string' || !/^[a-z0-9-]{1,60}$/.test(item.productId)
            || !Number.isInteger(item.grams) || item.grams < 50 || item.grams > 100000 || item.grams % 50 !== 0) {
            return null;
        }
        parsedItems.push({ productId: item.productId, grams: item.grams });
    }

    return {
        idempotencyKey: body.idempotencyKey,
        customer: {
            name: customer.name.trim(),
            phone,
            wilayaCode: String(customer.wilayaCode),
            commune: customer.commune.trim(),
            address: customer.address.trim()
        },
        deliveryMode: body.deliveryMode,
        items: parsedItems
    };
}

async function updateNotificationStatus(orderId, status) {
    const result = await supabaseRequest(
        `/rest/v1/orders?id=eq.${encodeURIComponent(orderId)}`,
        {
            method: 'PATCH',
            serviceRole: true,
            prefer: 'return=minimal',
            body: {
                telegram_notification_status: status.toUpperCase(),
                ...(status === 'sent' ? { telegram_notified_at: new Date().toISOString() } : {})
            }
        }
    );
    if (!result.response.ok) {
        throw new Error('Could not update order notification status');
    }
}

function telegramMessage(order) {
    const lines = [
        `New Sour Bag DZ order: ${order.orderNumber}`,
        `Customer: ${order.customerName}`,
        `Phone: ${order.customerPhone}`,
        `Wilaya: ${order.wilayaCode} - ${order.wilayaNameEn || order.wilayaName}`,
        `Commune: ${order.commune}`,
        `Address: ${order.deliveryAddress}`,
        `Delivery: ${order.deliveryMode === 'tipaza_university' ? 'Tipaza University (Free)' : order.deliveryMode === 'stopdesk' ? 'Stopdesk' : 'Home delivery'}`,
        'Products:'
    ];
    let totalPieces = 0;
    let completePieceEstimate = true;

    for (const item of order.items) {
        const pieces = approximatePieces(item.productId, Number(item.grams));
        if (pieces === null) {
            completePieceEstimate = false;
        } else {
            totalPieces += pieces;
        }
        lines.push(`- ${item.nameEn || item.productName} (${item.grams}g, ${pieces === null ? 'piece estimate unavailable' : `~${pieces} pcs`})`);
    }

    lines.push(
        `Approx. total pieces: ${completePieceEstimate ? `~${totalPieces} pcs` : 'unavailable for some items'}`,
        `Items total: ${order.subtotal} DZD`,
        `Delivery fee: ${order.shippingCost ?? order.deliveryFee} DZD`,
        `COD to collect: ${order.grandTotal ?? order.total} DZD`
    );
    return lines.join('\n');
}

async function notifyTelegram(order) {
    const token = process.env.TELEGRAM_BOT_TOKEN;
    const chatId = process.env.TELEGRAM_CHAT_ID;
    if (!token || !chatId) {
        await updateNotificationStatus(order.id, 'NOT_CONFIGURED');
        return 'not_configured';
    }

    const response = await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ chat_id: chatId, text: telegramMessage(order) }),
        signal: AbortSignal.timeout(6000)
    });
    const result = await response.json();
    if (!response.ok || !result.ok) {
        await updateNotificationStatus(order.id, 'FAILED');
        return 'failed';
    }

    await updateNotificationStatus(order.id, 'SENT');
    return 'sent';
}

module.exports = async function handler(req, res) {
    if (req.method !== 'POST') {
        res.setHeader('Allow', 'POST');
        return sendJson(res, 405, { error: 'Method not allowed' });
    }
    if (!requireSameOrigin(req, res)) {
        return;
    }
    if (Number(req.headers['content-length'] || 0) > 16000) {
        return sendJson(res, 413, { error: 'Order request is too large' });
    }

    let orderInput;
    try {
        orderInput = validateOrder(readJsonBody(req));
    } catch {
        return sendJson(res, 400, { error: 'Invalid JSON request body' });
    }
    if (!orderInput) {
        return sendJson(res, 400, { error: 'Please check the customer, delivery, and product details' });
    }

    try {
        getSupabaseUrl();
        const result = await supabaseRequest('/rest/v1/rpc/create_cod_order', {
            method: 'POST',
            serviceRole: true,
            body: {
                p_idempotency_key: orderInput.idempotencyKey,
                p_customer_name: orderInput.customer.name,
                p_customer_phone: orderInput.customer.phone,
                p_wilaya_code: orderInput.customer.wilayaCode,
                p_commune: orderInput.customer.commune,
                p_delivery_address: orderInput.customer.address,
                p_delivery_mode: orderInput.deliveryMode,
                p_items: orderInput.items
            }
        });

        if (!result.response.ok || !result.data || typeof result.data !== 'object') {
            const invalid = result.data && result.data.code === '22023';
            return sendJson(res, invalid ? 400 : 502, {
                error: invalid ? 'Order details could not be validated' : 'The order could not be saved. Please try again.'
            });
        }

        let notificationStatus = (result.data.notificationStatus || 'PENDING').toLowerCase();
        if (notificationStatus !== 'sent') {
            try {
                notificationStatus = await notifyTelegram(result.data);
            } catch (error) {
                console.error('Order notification failed:', error.message);
                try {
                    await updateNotificationStatus(result.data.id, 'FAILED');
                } catch (statusError) {
                    console.error('Could not record notification failure:', statusError.message);
                }
                notificationStatus = 'failed';
            }
        }

        return sendJson(res, 201, {
            order: result.data,
            notification: { status: notificationStatus }
        });
    } catch (error) {
        console.error('Order creation failed:', error.message);
        const missingConfig = error.message.includes('not configured');
        return sendJson(res, missingConfig ? 503 : 502, {
            error: missingConfig
                ? 'Order service is not configured yet. Please contact the shop.'
                : 'The order could not be saved. Please try again.'
        });
    }
};

module.exports.validateOrder = validateOrder;
module.exports.telegramMessage = telegramMessage;
